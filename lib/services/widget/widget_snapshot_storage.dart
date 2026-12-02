import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:home_widget/home_widget.dart';
import 'package:path_provider/path_provider.dart';
import '../../models/widget_schedule_snapshot.dart';
import '../database_service.dart';

/// Quản lý đọc, ghi và xóa file bản chụp JSON lịch học (SPEC-DYNAMIC-SQLITE-WIDGET-SYSTEM-01)
class WidgetSnapshotStorage {
  static const String snapshotFileName = 'widget_schedule_snapshot.json';
  static const String keySnapshotData = 'widget_schedule_snapshot';

  /// Mã sinh viên của tài khoản đang đăng nhập; widget chỉ hiện snapshot có owner trùng khoá này
  static const String keyActiveOwner = 'widget_active_owner';
  /// Mặc định là group gốc; trên iOS được thay bằng group thật sau khi ký lại
  /// (SideStore đổi tên group, ví dụ group.com.tramkien.hau.<TEAMID>).
  static String appGroupId = 'group.vn.edu.hau.tramkien';
  static const MethodChannel _widgetChannel =
      MethodChannel('com.tramkien.hau/widget');

  /// Lấy tên App Group thật từ native (đọc embedded.mobileprovision). Gọi một lần lúc khởi động.
  static Future<void> resolveAppGroupId() async {
    if (kIsWeb || !Platform.isIOS) return;
    try {
      final id = await _widgetChannel
          .invokeMethod<String>('getAppGroupId')
          .timeout(const Duration(seconds: 3));
      if (id != null && id.isNotEmpty) appGroupId = id;
    } catch (e) {
      debugPrint('⚠️ [WidgetSnapshotStorage] Cannot resolve App Group id: $e');
    }
  }

  static bool get _isMobile => !kIsWeb && (Platform.isIOS || Platform.isAndroid);

  /// Ghi tài khoản đang dùng (đăng nhập) hoặc xoá đi (truyền rỗng/null khi đăng xuất)
  static Future<void> setActiveOwner(String? mssv) async {
    if (!_isMobile) return;
    try {
      await HomeWidget.saveWidgetData<String?>(
        keyActiveOwner,
        (mssv == null || mssv.isEmpty) ? null : mssv,
        appGroupId: appGroupId,
      );
    } catch (e) {
      debugPrint('⚠️ [WidgetSnapshotStorage] Cannot set active owner: $e');
    }
  }

  static Future<String?> readActiveOwner() async {
    if (!_isMobile) return null;
    try {
      return await HomeWidget.getWidgetData<String>(keyActiveOwner, appGroupId: appGroupId);
    } catch (_) {
      return null;
    }
  }

  /// Hàng đợi tuần tự đảm bảo các lần ghi không bị tranh chấp tài nguyên (mutex)
  static Future<void> _sequentialLock = Future.value();

  /// Thư mục cơ sở tùy chỉnh dùng cho testing / mock
  final Directory? customBaseDir;

  const WidgetSnapshotStorage({this.customBaseDir});

  /// Lấy thư mục lưu trữ chia sẻ chuẩn của nền tảng:
  /// - Android: context.filesDir (qua getApplicationSupportDirectory)
  /// - iOS: App Group container (group.vn.edu.hau.tramkien)
  Future<Directory> resolveSharedDirectory() async {
    if (customBaseDir != null) {
      if (!await customBaseDir!.exists()) {
        await customBaseDir!.create(recursive: true);
      }
      return customBaseDir!;
    }

    // Trên iOS: Ưu tiên App Group container để WidgetKit có thể đọc trực tiếp
    if (!kIsWeb && Platform.isIOS) {
      try {
        final appGroupPath = await _widgetChannel
            .invokeMethod<String>('getAppGroupDirectory')
            .timeout(const Duration(seconds: 3));
        if (appGroupPath != null && appGroupPath.isNotEmpty) {
          final dir = Directory(appGroupPath);
          if (!await dir.exists()) {
            await dir.create(recursive: true);
          }
          return dir;
        }
      } catch (e) {
        debugPrint('⚠️ [WidgetSnapshotStorage] Cannot get App Group directory: $e');
      }
    }

    // Android hoặc fallback iOS
    try {
      final dir = await getApplicationSupportDirectory();
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      return dir;
    } catch (_) {
      try {
        final docsDir = await getApplicationDocumentsDirectory();
        return docsDir;
      } catch (_) {
        final tempDir = Directory('${Directory.systemTemp.path}${Platform.pathSeparator}tramkien_widget');
        if (!await tempDir.exists()) {
          await tempDir.create(recursive: true);
        }
        return tempDir;
      }
    }
  }

  /// Lấy đường dẫn file bản chụp lịch
  Future<File> getSnapshotFile({String? customPath}) async {
    if (customPath != null && customPath.isNotEmpty) {
      return File(customPath);
    }
    final dir = await resolveSharedDirectory();
    final separator = Platform.pathSeparator;
    return File('${dir.path}$separator$snapshotFileName');
  }

  /// Ghi bản chụp lịch ra file JSON tuần tự và an toàn tuyệt đối (Atomic Write)
  Future<File> saveSnapshot(
    WidgetScheduleSnapshot snapshot, {
    String? customPath,
  }) async {
    final prevLock = _sequentialLock;
    final completer = Completer<void>();
    _sequentialLock = completer.future;

    try {
      await prevLock;
      return await _saveSnapshotInternal(snapshot, customPath: customPath);
    } finally {
      completer.complete();
    }
  }

  Future<File> _saveSnapshotInternal(
    WidgetScheduleSnapshot snapshot, {
    String? customPath,
  }) async {
    final file = await getSnapshotFile(customPath: customPath);

    // Gắn chủ sở hữu; chỉ ghi khi đúng tài khoản đang đăng nhập
    // (chặn lượt đồng bộ nền của tài khoản cũ ghi đè sau khi đã đổi tài khoản)
    if (_isMobile && customPath == null) {
      final owner = snapshot.owner ?? DatabaseService.currentMssv;
      final active = await readActiveOwner();
      if (owner.isEmpty || owner != active) {
        debugPrint('⏭️ [WidgetSnapshotStorage] Skip saving snapshot: owner "$owner" != active "$active"');
        return file;
      }
      snapshot = snapshot.withOwner(owner);
    }
    final jsonStr = snapshot.toJsonString();

    // Đồng bộ trực tiếp chuỗi JSON snapshot vào UserDefaults(suiteName: appGroupId) thông qua home_widget
    if (!kIsWeb && (Platform.isIOS || Platform.isAndroid)) {
      try {
        await HomeWidget.saveWidgetData<String>(
          keySnapshotData,
          jsonStr,
          appGroupId: appGroupId,
        );
        debugPrint('💾 [WidgetSnapshotStorage] Saved snapshot to HomeWidget UserDefaults');
      } catch (e) {
        debugPrint('⚠️ [WidgetSnapshotStorage] Failed to save to HomeWidget: $e');
      }
    }

    // Tạo thư mục cha nếu chưa có
    final parentDir = file.parent;
    if (!await parentDir.exists()) {
      await parentDir.create(recursive: true);
    }

    // Ghi an toàn qua file tạm duy nhất theo microsecond để không bị xung đột
    final tempFile = File('${file.path}.${DateTime.now().microsecondsSinceEpoch}.tmp');
    try {
      await tempFile.writeAsString(jsonStr, flush: true);
      if (!kIsWeb && Platform.isWindows) {
        if (await file.exists()) {
          await file.delete();
        }
      }
      await tempFile.rename(file.path);
    } catch (e) {
      // Fallback ghi thẳng nếu rename bị hạn chế bởi hệ điều hành
      try {
        await file.writeAsString(jsonStr, flush: true);
      } catch (_) {}
      if (await tempFile.exists()) {
        try {
          await tempFile.delete();
        } catch (_) {}
      }
    }

    debugPrint('💾 [WidgetSnapshotStorage] Saved snapshot with ${snapshot.sessions.length} sessions to ${file.path}');
    return file;
  }

  /// Đọc bản chụp lịch từ file JSON hoặc HomeWidget UserDefaults
  /// Xử lý đầy đủ các trường hợp:
  /// - File chưa tồn tại -> trả về null
  /// - File hỏng (syntax error, version != 1) -> log warning, trả về null, tuyệt đối không crash
  /// - File quá cũ (> maxAge) -> trả về null nếu enforceNotStale = true
  Future<WidgetScheduleSnapshot?> readSnapshot({
    String? customPath,
    Duration maxAge = const Duration(days: 180),
    bool enforceNotStale = false,
    DateTime? now,
  }) async {
    // 1. Ưu tiên đọc từ HomeWidget UserDefaults trước
    if (customPath == null && !kIsWeb && (Platform.isIOS || Platform.isAndroid)) {
      try {
        final jsonStr = await HomeWidget.getWidgetData<String>(
          keySnapshotData,
          appGroupId: appGroupId,
        );
        if (jsonStr != null && jsonStr.trim().isNotEmpty) {
          final snapshot = WidgetScheduleSnapshot.fromJsonString(jsonStr);
          if (snapshot.isValid) {
            if (!enforceNotStale || !snapshot.isStale(maxAge: maxAge, now: now)) {
              return snapshot;
            }
          }
        }
      } catch (e) {
        debugPrint('⚠️ [WidgetSnapshotStorage] Error reading from HomeWidget: $e');
      }
    }

    // 2. Fallback đọc từ file vật lý
    try {
      final file = await getSnapshotFile(customPath: customPath);
      if (!await file.exists()) {
        debugPrint('ℹ️ [WidgetSnapshotStorage] Snapshot file does not exist at ${file.path}');
        return null;
      }

      final jsonStr = await file.readAsString();
      if (jsonStr.trim().isEmpty) {
        debugPrint('⚠️ [WidgetSnapshotStorage] Snapshot file is empty');
        return null;
      }

      final snapshot = WidgetScheduleSnapshot.fromJsonString(jsonStr);

      if (!snapshot.isValid) {
        debugPrint('⚠️ [WidgetSnapshotStorage] Invalid snapshot version: ${snapshot.version}');
        return null;
      }

      if (enforceNotStale && snapshot.isStale(maxAge: maxAge, now: now)) {
        debugPrint('⚠️ [WidgetSnapshotStorage] Snapshot is stale (generatedAt: ${snapshot.generatedAt})');
        return null;
      }

      return snapshot;
    } catch (e, stack) {
      debugPrint('⚠️ [WidgetSnapshotStorage] Error reading snapshot: $e\n$stack');
      return null;
    }
  }

  /// Xóa sạch file bản chụp lịch khi người dùng đăng xuất hoặc chuyển đổi tài khoản
  Future<bool> deleteSnapshot({String? customPath}) async {
    bool deleted = false;
    try {
      if (!kIsWeb && (Platform.isIOS || Platform.isAndroid)) {
        await HomeWidget.saveWidgetData<String?>(
          keySnapshotData,
          null,
          appGroupId: appGroupId,
        );
        deleted = true;
      }
    } catch (e) {
      debugPrint('⚠️ [WidgetSnapshotStorage] Error clearing HomeWidget data: $e');
    }

    try {
      final file = await getSnapshotFile(customPath: customPath);
      if (await file.exists()) {
        await file.delete();
        debugPrint('🗑️ [WidgetSnapshotStorage] Deleted snapshot file: ${file.path}');
        deleted = true;
      }
    } catch (e) {
      debugPrint('⚠️ [WidgetSnapshotStorage] Error deleting snapshot: $e');
    }
    return deleted;
  }

  /// Kiểm tra xem file bản chụp có đang tồn tại hay không
  Future<bool> hasSnapshot({String? customPath}) async {
    if (customPath == null && !kIsWeb && (Platform.isIOS || Platform.isAndroid)) {
      try {
        final jsonStr = await HomeWidget.getWidgetData<String>(
          keySnapshotData,
          appGroupId: appGroupId,
        );
        if (jsonStr != null && jsonStr.trim().isNotEmpty) {
          return true;
        }
      } catch (_) {}
    }
    final file = await getSnapshotFile(customPath: customPath);
    return file.exists();
  }
}
