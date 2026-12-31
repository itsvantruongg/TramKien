import 'dart:async';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/models.dart';
import '../services/hau_api_service.dart';
import '../services/global_api_queue.dart';
import '../services/database_service.dart';
import '../services/notification_service.dart';
import '../services/background_sync_service.dart';
import './schedule_provider.dart';
import './grade_provider.dart';
import './finance_provider.dart';
import './curriculum_provider.dart';
import '../services/local_notification_service.dart';
import '../services/widget_data_sync_service.dart';
import '../services/widget/widget_snapshot_generator.dart';
import '../services/widget/widget_snapshot_storage.dart';

/// Keys for persistent login storage
const _kMssv = 'saved_mssv';
const _kPw = 'saved_pw';
const _kRemember = 'remember_login';

enum AuthState { unknown, loggedOut, loggedIn }

enum LoadState { idle, loading, success, error }

class AppProvider extends ChangeNotifier with WidgetsBindingObserver {
  // ── Composition: Include 3 sub-providers ────────────────────
  late ScheduleProvider scheduleProvider;
  late GradeProvider gradeProvider;
  late FinanceProvider financeProvider;
  late CurriculumProvider curriculumProvider;

  // ── State ────────────────────────────────
  AuthState _authState = AuthState.unknown;
  String _currentMssv = '';
  String _authError = '';
  Student? _student;
  bool _isSyncing = false;
  bool _notifEnabled = false;
  int _curriculumMandatoryCredits = 144; // default fallback
  int _unreadNotifCount = 0;
  List<AppNotif> _notifications = []; // Reactive notification list
  DateTime?
      _lastSyncTime; // Theo dõi lần sync cuối để tránh sync quá thường xuyên
  // Bug 1: Cờ báo hiệu cho UI rằng lần gọi syncAll() này bị skip (đang sync)
  bool _lastSyncSkipped = false;
  // Lỗi của lần đồng bộ gần nhất (null = ổn). _syncErrorSeq tăng mỗi lần có lỗi
  // để UI chỉ hiện SnackBar một lần cho mỗi lần đồng bộ lỗi.
  String? _lastSyncError;
  int _syncErrorSeq = 0;

  // ── Completer theo dõi thời điểm auth check nhanh hoàn tất ────────
  Completer<void> _quickAuthCompleter = Completer<void>();
  Future<void> get quickAuthReady => _quickAuthCompleter.future;

  // ── Completer theo dõi thời điểm toàn bộ init hoàn tất ─────────
  Completer<void> _authCompleter = Completer<void>();
  Future<void> get authReady => _authCompleter.future;

  // ── Completer theo dõi thời điểm SQLite cache nạp xong 100% ────
  Completer<void> _cacheLoadedCompleter = Completer<void>();
  Future<void> get cacheLoaded => _cacheLoadedCompleter.future;

  String _appVersion = DatabaseService.currentAppVersion;
  bool _isCacheLoaded = false;
  bool _isSyncingHistory = false;

  // ── Getters ─────────────────────────────
  AuthState get authState => _authState;
  bool get isLoggedIn => _authState == AuthState.loggedIn;
  String get currentMssv => _currentMssv;
  String get authError => _authError;
  Student? get student => _student;
  @visibleForTesting
  set student(Student? s) => _student = s;
  String get appVersion => _appVersion;
  @visibleForTesting
  set appVersion(String v) => _appVersion = v;
  @visibleForTesting
  set isSyncingForTest(bool v) {
    _isSyncing = v;
    notifyListeners();
  }
  @visibleForTesting
  set hocPhiLoadingForTest(bool v) {
    financeProvider.hocPhiLoadingForTest = v;
    notifyListeners();
  }
  @visibleForTesting
  set lichHocLoadingForTest(bool v) {
    scheduleProvider.lichHocLoadingForTest = v;
    notifyListeners();
  }
  bool get isSyncing => _isSyncing;
  bool get isSyncingHistory => _isSyncingHistory;
  bool get notifEnabled => _notifEnabled;
  bool get isCacheLoaded => _isCacheLoaded;
  @visibleForTesting
  set isCacheLoaded(bool v) {
    _isCacheLoaded = v;
    notifyListeners();
  }
  int get curriculumTotalCredits => _curriculumMandatoryCredits;
  int get unreadNotifCount => _unreadNotifCount;
  List<AppNotif> get notifications => _notifications;
  // Bug 1: UI dùng getter này sau khi syncAll() return để hiển thị SnackBar đúng
  bool get lastSyncSkipped => _lastSyncSkipped;
  String? get lastSyncError => _lastSyncError;
  int get syncErrorSeq => _syncErrorSeq;
  /// Server báo sai mật khẩu đã lưu → hiện cảnh báo đỏ cho tới khi đăng nhập lại.
  bool get credentialsRejected => HauApiService.credentialsRejected;

  /// Lấy lỗi đã gom trong lần đồng bộ vừa xong, đổi thành câu thông báo cho người dùng.
  void _collectSyncErrors() {
    final errors = HauApiService.takeSyncErrors();
    if (errors.isEmpty) {
      _lastSyncError = null;
      return;
    }
    final kinds = errors.values.map((e) => e.error).toSet();
    String? detailOf(HauSyncError k) =>
        errors.values.firstWhere((e) => e.error == k).detail;

    if (kinds.contains(HauSyncError.wrongCredentials)) {
      final msg = detailOf(HauSyncError.wrongCredentials);
      _lastSyncError = 'Không thể đồng bộ: ${msg ?? 'sai mật khẩu'}. '
          'Vui lòng đăng xuất và đăng nhập lại.';
    } else if (kinds.contains(HauSyncError.authFailed)) {
      _lastSyncError = 'Không thể đăng nhập vào hệ thống của trường. '
          'Đang hiển thị dữ liệu đã lưu.';
    } else if (kinds.length == 1 && kinds.first == HauSyncError.network) {
      _lastSyncError = 'Không có kết nối mạng. Đang hiển thị dữ liệu đã lưu.';
    } else {
      _lastSyncError = 'Không thể đồng bộ ${errors.keys.join(', ')}. '
          'Đang hiển thị dữ liệu đã lưu.';
    }
    _syncErrorSeq++;
    debugPrint('⚠️ [Sync] $errors → "$_lastSyncError"');
  }

  // ── Constructor ─────────────────────────
  AppProvider() {
    scheduleProvider = ScheduleProvider();
    gradeProvider = GradeProvider();
    financeProvider = FinanceProvider();
    curriculumProvider = CurriculumProvider();

    // Lắng nghe thay đổi từ sub-providers
    scheduleProvider.addListener(_onSubProviderChanged);
    gradeProvider.addListener(_onSubProviderChanged);
    financeProvider.addListener(_onSubProviderChanged);
    curriculumProvider.addListener(_onSubProviderChanged);

    // Đăng ký lắng nghe trạng thái vòng đời của ứng dụng
    WidgetsBinding.instance.addObserver(this);

    // Chạy init() SAU KHI UI đã dựng xong frame đầu tiên
    WidgetsBinding.instance.addPostFrameCallback((_) {
      init();
    });

    unawaited(_initAppVersion());
  }

  Future<void> _initAppVersion() async {
    try {
      _appVersion = await AppInfoService.getAppVersion();
      notifyListeners();
    } catch (_) {}
  }

  void _onSubProviderChanged() {
    notifyListeners();
  }

  // ── Methods ─────────────────────────────

  /// Kiểm tra Auth nhanh chỉ từ SharedPreferences để quyết định Route tức thì
  Future<void> quickAuthCheck() async {
    if (_quickAuthCompleter.isCompleted) {
      _quickAuthCompleter = Completer<void>();
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      final remember = prefs.getBool(_kRemember);
      if (remember == true) {
        final mssv = prefs.getString(_kMssv) ?? '';
        final pw = prefs.getString(_kPw) ?? '';
        if (mssv.isNotEmpty && pw.isNotEmpty) {
          _currentMssv = mssv;
          _authState = AuthState.loggedIn;
          notifyListeners();
          if (!_quickAuthCompleter.isCompleted) _quickAuthCompleter.complete();
          return;
        }
      }

      final isLoggedIn = HauApiService.isLoggedIn;
      if (isLoggedIn) {
        _authState = AuthState.loggedIn;
      } else {
        _authState = AuthState.loggedOut;
        if (remember == false) {
          await WidgetDataSyncService.clearAllWidgetData(prefs: prefs);
        }
      }
    } catch (e) {
      _authError = 'Lỗi khởi tạo: $e';
      _authState = AuthState.loggedOut;
      try {
        final prefs = await SharedPreferences.getInstance();
        final remember = prefs.getBool(_kRemember);
        if (remember == false) {
          await WidgetDataSyncService.clearAllWidgetData(prefs: prefs);
        }
      } catch (_) {}
    }

    if (!_quickAuthCompleter.isCompleted) _quickAuthCompleter.complete();
    if (_authState != AuthState.loggedIn) {
      if (!_cacheLoadedCompleter.isCompleted) _cacheLoadedCompleter.complete();
    }
    notifyListeners();
  }

  /// Khởi tạo dữ liệu nặng (load DB cache, sync nền, font) SAU KHI đã route
  Future<void> init() async {
    if (_authCompleter.isCompleted) {
      _authCompleter = Completer<void>();
    }

    // 1. Chạy auth check nhanh trước để route tức thì
    await quickAuthCheck();

    try {
      // 2. Chạy các tác vụ nạp dữ liệu nặng nếu đã đăng nhập
      if (_authState == AuthState.loggedIn && _currentMssv.isNotEmpty) {
        await DatabaseService.setMssv(_currentMssv);
        NotificationService.setMssv(_currentMssv);
        await NotificationService.ensureNotifStartTime(_currentMssv);
        gradeProvider.setMssv(_currentMssv);
        scheduleProvider.setMssv(_currentMssv);

        _notifEnabled =
            await LocalNotificationService.isNotificationEnabled(_currentMssv);

        // Load cache SQLite hiển thị lên UI (dùng skeleton loader nếu chưa xong)
        await _loadFromCache();
        _isCacheLoaded = true;
        if (!_cacheLoadedCompleter.isCompleted) _cacheLoadedCompleter.complete();
        notifyListeners();

        final prefs = await SharedPreferences.getInstance();
        final pw = prefs.getString(_kPw) ?? '';

        final isBgSyncOn = prefs.getBool('bg_alarm_sync_enabled_$_currentMssv') ?? false;
        if (isBgSyncOn) {
          unawaited(BackgroundSyncService.schedulePeriodicSync(force: true));
        }

        // Auto-migration cho Background Sync: Nếu cập nhật từ bản cũ lên, SharedPreferences có pw nhưng Secure Storage rỗng
        if (_currentMssv != 'admin' && pw.isNotEmpty) {
          try {
            final bgCreds = await BgCredentials.load();
            if (bgCreds == null) {
              await BgCredentials.save(_currentMssv, pw);
              debugPrint('🔑 [Auto-Migration] Đã di trú credentials sang Secure Storage cho Background Sync');
            }
          } catch (e) {
            debugPrint('⚠️ [Auto-Migration] Lỗi: $e');
          }
        }

        // Sync ngầm ở background không chặn UI
        unawaited(_asyncBackgroundLoginAndSync(_currentMssv, pw, prefs));
      } else {
        if (!_cacheLoadedCompleter.isCompleted) _cacheLoadedCompleter.complete();
      }
    } catch (e) {
      debugPrint('⚠️ Lỗi init dữ liệu nặng: $e');
    } finally {
      if (!_cacheLoadedCompleter.isCompleted) _cacheLoadedCompleter.complete();
      if (!_authCompleter.isCompleted) _authCompleter.complete();
      notifyListeners();
    }
  }

  Future<void> _asyncBackgroundLoginAndSync(
      String mssv, String pw, SharedPreferences prefs) async {
    try {
      final error = await HauApiService.login(mssv, pw);
      if (error == null) {
        // [B2 Reconcile] Kiểm tra trực tiếp fetched_app_version trong các bản ghi SQLite
        const currentVer = DatabaseService.currentAppVersion;
        final bool needsDbReconcile =
            await ScheduleDb.needsReconcile(currentVer);
        final lastReconciledVer =
            prefs.getString('last_reconciled_app_version');
        final bool needsReconcile =
            needsDbReconcile || (lastReconciledVer != currentVer);
        if (needsReconcile) {
          debugPrint(
              '🔄 [Reconcile] Phát hiện bản ghi DB có fetched_app_version != $currentVer (hoặc NULL) → Ép sync full & diff-delete');
        }
        await syncAll(forceRefresh: needsReconcile, isReconcile: needsReconcile);
        await ScheduleDb.stampAllRecordsWithAppVersion(currentVer);
        await prefs.setString('last_reconciled_app_version', currentVer);

        // Chỉ đăng ký background sync nếu người dùng đã bật tính năng này
        final isBgSyncOn = prefs.getBool('bg_alarm_sync_enabled_$_currentMssv') ?? false;
        if (isBgSyncOn) {
          await BackgroundSyncService.schedulePeriodicSync();
        } else {
          await BackgroundSyncService.cancelAndroidAlarms();
        }
      } else {
        // Đăng nhập tự động lúc mở app thất bại → báo như một lần đồng bộ lỗi
        HauApiService.resetSyncErrors();
        HauApiService.recordSyncError(
            'Đăng nhập',
            HauApiService.lastLoginError ?? HauSyncError.authFailed,
            HauApiService.lastLoginMessage);
        _collectSyncErrors();
        notifyListeners();
      }
    } catch (e) {
      debugPrint('⚠️ Lỗi background login & sync: $e');
    }
  }

  Future<bool> login(String mssv, String password,
      {bool remember = false}) async {
    _authError = '';
    notifyListeners();

    try {
      final error = await HauApiService.login(mssv, password);

      if (error == null) {
        _currentMssv = mssv;
        await DatabaseService.setMssv(mssv);
        // Widget chỉ hiện lịch của tài khoản vừa đăng nhập
        await WidgetSnapshotStorage.setActiveOwner(mssv);
        NotificationService.setMssv(mssv);
        await NotificationService.ensureNotifStartTime(mssv);
        gradeProvider.setMssv(mssv);
        scheduleProvider.setMssv(mssv);

        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool(_kRemember, remember);
        if (remember) {
          await prefs.setString(_kMssv, mssv);
          await prefs.setString(_kPw, password); // Autofill UI only
        } else {
          await prefs.remove(_kMssv);
          await prefs.remove(_kPw);
        }

        // Bug 4: Lưu BG credentials riêng vào Secure Storage nếu user bật toggle
        // login() hiện chưa có param bgSync — lưu cùng khi remember=true tạm thời
        // TODO: thêm param bgSync khi login_screen được cập nhật
        if (remember && mssv != 'admin') {
          await BgCredentials.save(mssv, password);
        }

        // Vào app NGAY, sync chạy nền
        // Load notification state
        _notifEnabled =
            await LocalNotificationService.isNotificationEnabled(mssv);
        // Bật sẵn cờ _isSyncing = true để Dashboard mở ra hiển thị Skeleton Shimmer ngay từ Frame 0
        _isSyncing = true;
        _authState = AuthState.loggedIn;
        notifyListeners();

        // Admin: seed + load cache NGAY (data là local, không cần chờ)
        if (mssv == 'admin') {
          await HauApiService.seedAdminMockData();
          await NotificationService.seedMockData(); // Bổ sung seeding thông báo
          await _loadFromCache();
          await refreshNotifications(); // Ép buộc load thông báo vào state ngay lập tức
          try {
            await WidgetDataSyncService.loadAndSyncFromDb();
            await WidgetDataSyncService.triggerNativeWidgetUpdate();
          } catch (e) {
            debugPrint('⚠️ Error auto-updating widget for admin: $e');
          }
          _isSyncing = false;
          notifyListeners();
        }

        // Sync nền — không await
        // Bug 3: Kiểm tra lần đầu đăng nhập để chạy full history sync
        final syncPrefs = await SharedPreferences.getInstance();
        final fullSyncKey = 'has_done_initial_full_sync_$mssv';
        final hasFullSync = syncPrefs.getBool(fullSyncKey) ?? false;

        if (!hasFullSync && mssv != 'admin') {
          // Lần đầu: chạy Full History trong cùng 1 chu trình syncAll() duy nhất (không chạy trùng lịch học)
          debugPrint('📚 [Bug3] Lần đầu đăng nhập — kích hoạt full history sync');
          syncAll(isInitialFullSync: true, fromLogin: true).then((_) async {
            syncPrefs.setBool(fullSyncKey, true);
            debugPrint('📚 [Bug3] Full history sync hoàn tất, đánh dấu done');
            try {
              await WidgetDataSyncService.loadAndSyncFromDb();
              await WidgetDataSyncService.triggerNativeWidgetUpdate();
            } catch (e) {
              debugPrint('⚠️ Error auto-updating widget on login: $e');
            }
            notifyListeners();
          });
        } else if (mssv != 'admin') {
          syncAll(fromLogin: true).then((_) async {
            try {
              await WidgetDataSyncService.loadAndSyncFromDb();
              await WidgetDataSyncService.triggerNativeWidgetUpdate();
            } catch (e) {
              debugPrint('⚠️ Error auto-updating widget on login: $e');
            }
            notifyListeners();
          });
        }
        // Chỉ đăng ký background sync nếu người dùng đã bật tính năng này
        final isBgSyncOn = syncPrefs.getBool('bg_alarm_sync_enabled_$mssv') ?? false;
        if (isBgSyncOn) {
          BackgroundSyncService.schedulePeriodicSync();
        } else {
          BackgroundSyncService.cancelAndroidAlarms();
        }
        return true;
      } else {
        _authState = AuthState.loggedOut;
        _authError = error;
        notifyListeners();
        return false;
      }
    } catch (e) {
      _authState = AuthState.loggedOut;
      _authError = 'Lỗi đăng nhập: $e';
      notifyListeners();
      return false;
    }
  }

  Future<void> logout() async {
    try {
      final mssvToDelete = _currentMssv;
      HauApiService.logout();

      // Xóa dữ liệu widget TRƯỚC TIÊN để bước sau có lỗi cũng không để lại lịch của tài khoản này
      await WidgetDataSyncService.clearAllWidgetData();

      // Xóa toàn bộ file DB của user này
      await DatabaseService.deleteCurrentUserDb();

      // Xóa saved credentials
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_kMssv);
      await prefs.remove(_kPw);
      await prefs.setBool(_kRemember, false);
      await prefs.remove('notif_start_time_$mssvToDelete');
      await prefs.remove('has_done_initial_full_sync_$mssvToDelete');
      await prefs.remove('has_done_history_schedule_$mssvToDelete');
      await prefs.remove(ScheduleProvider.historyPendingKey(mssvToDelete));

      // Xóa thông báo đã lên lịch & hủy background sync
      await LocalNotificationService.setNotificationEnabled(
          mssvToDelete, false);
      await BackgroundSyncService.cancelAll();
      // Bug 4: Luôn xóa BG credentials khi đăng xuất
      await BgCredentials.clear();

      // Xóa data thông báo
      await NotificationService.clearAll();
      _unreadNotifCount = 0;
      _notifications = [];

      _authState = AuthState.loggedOut;
      _currentMssv = '';
      NotificationService.setMssv('');
      _student = null;
      _authError = '';

      // Reset sub-providers (xóa sạch data trong bộ nhớ)
      scheduleProvider.clearData();
      gradeProvider.clearData();
      financeProvider.clearData();
      curriculumProvider.clearData();

      _isCacheLoaded = false;
      _isSyncingHistory = false;
      _cacheLoadedCompleter = Completer<void>();
    } catch (e) {
      _authError = 'Lỗi đăng xuất: $e';
    }
    notifyListeners();
  }

  void setNotifEnabled(bool val) {
    _notifEnabled = val;
    notifyListeners();
  }

  Future<void> syncAll({
    bool forceRefresh = false,
    bool isInitialFullSync = false,
    bool fromLogin = false,
    bool isReconcile = false,
  }) async {
    final acquired = await SyncMutex.acquireLock(_currentMssv);
    if ((_isSyncing && !fromLogin) || BackgroundSyncService.isSyncing || !acquired) {
      debugPrint(
          '⚙️ [AppProvider] Sync bị hoãn do sync/BG sync đang chạy (Mutex active)');
      // Bug 1: set flag để UI biết lần gọi này bị skip (không phải đang sync)
      _lastSyncSkipped = true;
      // Release lock nếu vừa acquire được (trường hợp _isSyncing/isSyncing == true)
      if (acquired) await SyncMutex.releaseLock(_currentMssv);
      notifyListeners();
      return;
    }
    _lastSyncSkipped = false; // Reset: lần này sync thật sự chạy
    _isSyncing = true;
    HauApiService.resetSyncErrors();

    try {
      final hasNet = await _checkNetwork();
      if (!hasNet) {
        debugPrint('📴 Offline - chỉ load từ cache');
        await _loadFromCache();
        HauApiService.recordSyncError('Mạng', HauSyncError.network);
        _collectSyncErrors();
        return;
      }

      // Pre-flight Check: Tái xác thực phiên đăng nhập trước khi bắn 5 luồng API
      // Phiên vừa dùng được (<15 phút) thì bỏ qua; nếu lỡ hết hạn, authedGet tự đăng nhập lại.
      if (_currentMssv != 'admin' &&
          !fromLogin &&
          HauApiService.sessionRecentlyOk()) {
        debugPrint('🔐 [SyncAll] Pre-flight: phiên vừa dùng được → bỏ qua đăng nhập lại');
      } else if (_currentMssv != 'admin' && !fromLogin) {
        debugPrint('🔐 [SyncAll] Pre-flight: Đảm bảo Session Cookie hợp lệ...');
        final reauthOk = await HauApiService.reauthenticateIfNeeded();
        if (!reauthOk && !HauApiService.isLoggedIn) {
          debugPrint('⚠️ [SyncAll] Không thể lấy session mới -> Giữ nguyên dữ liệu cũ trong cache');
          await _loadFromCache();
          HauApiService.recordSyncError(
              'Đăng nhập',
              HauApiService.lastLoginError ?? HauSyncError.authFailed,
              HauApiService.lastLoginMessage);
          _collectSyncErrors();
          return;
        }
      }

      // Snapshot trước sync để detect thay đổi
      final prevDiemCount = gradeProvider.diem.length;
      final prevLichHocCount = scheduleProvider.lichHoc.length;
      final prevLichThiCount = scheduleProvider.lichThi.length;
      final prevDaDong = financeProvider.tongHocPhiDaDong;

      await Future.wait([
        _syncStudent(),
        scheduleProvider.syncLichHoc(forceRefresh: forceRefresh),
        scheduleProvider.syncLichThi(forceRefresh: forceRefresh),
        gradeProvider.syncDiem(forceRefresh: forceRefresh),
        financeProvider.syncHocPhi(forceRefresh: forceRefresh),
      ]);
      _collectSyncErrors();

      // Lên lịch thông báo sau khi sync xong HK hiện tại
      await LocalNotificationService.scheduleClasses(
          _currentMssv, scheduleProvider.lichHoc, scheduleProvider.lichThi);

      // Phát hiện thay đổi và tạo thông báo (bỏ qua nếu là lần reconcile cập nhật version mới)
      if (!isReconcile) {
        await _detectAndNotify(
          prevDiemCount: prevDiemCount,
          prevLichHocCount: prevLichHocCount,
          prevLichThiCount: prevLichThiCount,
          prevDaDong: prevDaDong,
        );
      }

      // Sinh thẻ thông báo lịch học/thi (cho cả quá khứ/catch-up và tương lai)
      await LocalNotificationService.generateScheduleCards(
          _currentMssv, scheduleProvider.lichHoc, scheduleProvider.lichThi);

      // Cập nhật dữ liệu widget tức thì sau khi sync kỳ hiện tại
      try {
        await WidgetDataSyncService.loadAndSyncFromDb();
        await WidgetDataSyncService.triggerNativeWidgetUpdate();
      } catch (e) {
        debugPrint('⚠️ Error updating widget after syncAll: $e');
      }

      // ── TẦNG 1 HOÀN TẤT (Data kỳ này về máy): LẬP TỨC set _isSyncing = false & giải phóng Mutex ──
      _isSyncing = false;
      await SyncMutex.releaseLock(_currentMssv);
      _lastSyncTime = DateTime.now(); // Cập nhật thời điểm sync xong
      await refreshUnreadCount();
      notifyListeners(); // Gỡ bỏ ngay lập tức lớp phủ xám mờ trên Dashboard

      // ── TẦNG 2 CHẠY NGẦM BACKGROUND: Đồng bộ CTĐT (TTL 24h) & lịch cũ ──
      unawaited(() async {
        try {
          await curriculumProvider.syncCurriculum(
            forceRefresh: forceRefresh,
            priority: RequestPriority.low,
          );
          if (curriculumProvider.mandatoryCredits > 0) {
            await setCurriculumMandatoryCredits(
                curriculumProvider.mandatoryCredits);
          }
        } catch (e) {
          debugPrint('⚠️ Error background sync curriculum: $e');
        }
      }());

      final syncPrefs = await SharedPreferences.getInstance();
      final historyKey = 'has_done_history_schedule_$_currentMssv';
      final hasDoneHistory = syncPrefs.getBool(historyKey) ?? false;

      if ((isInitialFullSync || !hasDoneHistory) && _currentMssv != 'admin') {
        _isSyncingHistory = true;
        notifyListeners();
        unawaited(() async {
          try {
            debugPrint('📚 [ScheduleHistory] Bắt đầu fetch lịch cũ các năm trước ở background...');
            final lichHocOk = await scheduleProvider.syncLichHocFullHistory();
            final lichThiOk = await scheduleProvider.syncLichThiFullHistory();
            // Chỉ đánh dấu done khi quét đủ — nếu phiên hỏng/lỗi mạng thì lần sync sau quét lại
            if (lichHocOk && lichThiOk) {
              await syncPrefs.setBool(historyKey, true);
              debugPrint('📚 [ScheduleHistory] Hoàn tất fetch lịch cũ các năm trước.');
            } else {
              debugPrint('⚠️ [ScheduleHistory] Chưa quét đủ (lichHoc=$lichHocOk, lichThi=$lichThiOk) → không đánh dấu done, sẽ quét lại lần sau');
            }
          } catch (e) {
            debugPrint('⚠️ Error sync history: $e');
          } finally {
            _isSyncingHistory = false;
            notifyListeners();
          }
        }());
      }
    } catch (e) {
      debugPrint('⚠️ syncAll error: $e');
      HauApiService.recordSyncError('dữ liệu', HauSyncError.server, '$e');
      _collectSyncErrors();
    } finally {
      if (_isSyncing) {
        _isSyncing = false;
        await SyncMutex.releaseLock(_currentMssv);
        _lastSyncTime = DateTime.now(); // Cập nhật thời điểm sync xong
        await refreshUnreadCount();
        notifyListeners(); // Đảm bảo icon quay sẽ dừng
      }
    }
  }

  /// Tải lại danh sách thông báo và số unread vào state, kích hoạt rebuild UI.
  Future<void> refreshNotifications() async {
    final list = await NotificationService.getAll();
    final count = list.where((n) => !n.isRead).length;
    _notifications = list;
    _unreadNotifCount = count;
    _notifications = await NotificationService.getAll();
    _unreadNotifCount = _notifications.where((n) => !n.isRead).length;
    notifyListeners();
  }

  Future<void> markNotifAsRead(String id) async {
    await NotificationService.markRead(id);
    final idx = _notifications.indexWhere((n) => n.id == id);
    if (idx != -1) {
      _notifications[idx].isRead = true;
      _unreadNotifCount = _notifications.where((n) => !n.isRead).length;
      notifyListeners();
    }
  }

  Future<void> removeNotif(String id) async {
    await NotificationService.removeOne(id);
    _notifications.removeWhere((n) => n.id == id);
    _unreadNotifCount = _notifications.where((n) => !n.isRead).length;
    notifyListeners();
  }

  Future<void> clearAllNotifs() async {
    await NotificationService.clearAll();
    _notifications.clear();
    _unreadNotifCount = 0;
    notifyListeners();
  }

  Future<void> refreshUnreadCount() async {
    await refreshNotifications();
  }

  Future<void> _detectAndNotify({
    required int prevDiemCount,
    required int prevLichHocCount,
    required int prevLichThiCount,
    required double prevDaDong,
  }) async {
    final now = DateTime.now();
    final newDiemCount = gradeProvider.diem.length;
    final newLichHocCount = scheduleProvider.lichHoc.length;
    final newLichThiCount = scheduleProvider.lichThi.length;
    final newDaDong = financeProvider.tongHocPhiDaDong;

    // Đọc danh sách đã xóa 1 lần duy nhất để tối ưu hiệu năng
    final dismissed = await NotificationService.getDismissedIds();
    final allNotifs = await NotificationService.getAll();

    // 1. THÔNG BÁO ĐIỂM
    // Chỉ thông báo khi:
    //   - prevDiemCount > 0: đã có data trong bộ nhớ trước khi sync (không phải lần đầu tiên)
    //   - newDiemCount > prevDiemCount: thực sự có thêm môn học mới
    // Lưu ý: prevDiemCount == 0 xảy ra khi cache chưa load HOẶC lần đăng nhập đầu tiên.
    // Không thông báo trong trường hợp này để tránh "44 môn mới" giả tạo khi vào app lần đầu.
    if (prevDiemCount > 0 && newDiemCount > prevDiemCount) {
      final diff = newDiemCount - prevDiemCount;
      final notifId = 'grade_to_$newDiemCount'; // ID ổn định dựa trên số lượng
      if (!dismissed.contains(notifId) &&
          !allNotifs.any((n) => n.id == notifId)) {
        const title = 'Có điểm mới';
        final body = 'Vừa có $diff môn học có điểm mới trên hệ thống tín chỉ.';
        await NotificationService.add(AppNotif(
          id: notifId,
          title: title,
          body: body,
          targetTab: 2,
          ts: now,
        ));
        await LocalNotificationService.showImmediate(
            id: 1001, title: title, body: body);
      }
    }

    // 2. THÔNG BÁO LỊCH HỌC
    if (prevLichHocCount > 0 && newLichHocCount > prevLichHocCount) {
      final notifId = 'lich_to_$newLichHocCount';
      if (!dismissed.contains(notifId) &&
          !allNotifs.any((n) => n.id == notifId)) {
        const title = 'Lịch học được cập nhật';
        final body =
            'Có ${newLichHocCount - prevLichHocCount} buổi học mới trong lịch';
        await NotificationService.add(AppNotif(
          id: notifId,
          title: title,
          body: body,
          targetTab: 1,
          ts: now,
        ));
        await LocalNotificationService.showImmediate(
            id: 1002, title: title, body: body);
      }
    }

    // 3. THÔNG BÁO LỊCH THI
    if (prevLichThiCount > 0 && newLichThiCount > prevLichThiCount) {
      final notifId = 'thi_to_$newLichThiCount';
      if (!dismissed.contains(notifId) &&
          !allNotifs.any((n) => n.id == notifId)) {
        const title = 'Có lịch thi mới';
        final body =
            '${newLichThiCount - prevLichThiCount} lịch thi vừa được thêm vào';
        await NotificationService.add(AppNotif(
          id: notifId,
          title: title,
          body: body,
          targetTab: 1,
          ts: now,
        ));
        await LocalNotificationService.showImmediate(
            id: 1003, title: title, body: body);
      }
    }

    // 4. THÔNG BÁO HỌC PHÍ
    if (prevDaDong > 0 && newDaDong > prevDaDong) {
      final notifId = 'finance_to_${newDaDong.toInt()}';
      if (!dismissed.contains(notifId) &&
          !allNotifs.any((n) => n.id == notifId)) {
        const title = 'Thanh toán được ghi nhận';
        const body = 'Học phí đã được cập nhật';
        await NotificationService.add(AppNotif(
          id: notifId,
          title: title,
          body: body,
          targetTab: 3,
          ts: now,
        ));
        await LocalNotificationService.showImmediate(
            id: 1004, title: title, body: body);
      }
    }
  }

  // Các phương thức sinh thẻ thông báo lịch học/thi cũ đã được chuyển sang LocalNotificationService.generateScheduleCards

  Future<void> _loadFromCache() async {
    try {
      if (_currentMssv.isNotEmpty) {
        _student = await DatabaseService.getStudent(_currentMssv);
        if (_student != null) _currentMssv = _student!.mssv;
      }
      await scheduleProvider.refreshFromCache();
      await gradeProvider.refreshFromCache();
      await financeProvider.refreshFromCache();
      await curriculumProvider.refreshFromCache();
      // Load curriculum credits
      final prefs = await SharedPreferences.getInstance();
      _curriculumMandatoryCredits =
          prefs.getInt('curriculum_mandatory_tc') ?? 144;

      // Sinh thẻ thông báo lịch học/thi (cho cả quá khứ/catch-up và tương lai) ngầm ở background
      unawaited(LocalNotificationService.generateScheduleCards(
          _currentMssv, scheduleProvider.lichHoc, scheduleProvider.lichThi));

      // Load danh sách thông báo vào state (reactive)
      await refreshNotifications();

      // Tự động kiểm tra bản chụp snapshot, nếu chưa có hoặc rỗng thì lập tức sinh lại
      try {
        const snapshotStorage = WidgetSnapshotStorage();
        if (_currentMssv.isNotEmpty) {
          await WidgetSnapshotStorage.setActiveOwner(_currentMssv);
        }
        final existing = await snapshotStorage.readSnapshot(enforceNotStale: true);
        // Tạo lại khi chưa có, rỗng, hoặc thuộc tài khoản khác (kể cả snapshot cũ chưa có owner)
        if (existing == null ||
            existing.sessions.isEmpty ||
            existing.owner != _currentMssv) {
          final snapshot = WidgetSnapshotGenerator.generateSnapshot(
            lichHocList: scheduleProvider.lichHoc,
            lichThiList: scheduleProvider.lichThi,
          );
          await snapshotStorage.saveSnapshot(snapshot);
          await WidgetDataSyncService.triggerNativeWidgetUpdate();
        }
      } catch (e) {
        debugPrint('⚠️ [AppProvider] Lỗi snapshot check: $e');
      }
    } catch (e) {
      debugPrint('Lỗi tải cache: $e');
    }
  }

  Future<void> _syncStudent() async {
    try {
      final student = await HauApiService.fetchThongTinSinhVien();
      if (student != null) {
        _student = student;
        _currentMssv = student.mssv;
        await DatabaseService.setMssv(_currentMssv);
        NotificationService.setMssv(_currentMssv);
        gradeProvider.setMssv(_currentMssv);
        scheduleProvider.setMssv(_currentMssv);
        await DatabaseService.saveStudent(student);
      }
    } catch (e) {
      debugPrint('Lỗi sync student: $e');
    }
  }

  // Schedule
  LoadState get lichHocState =>
      scheduleProvider.lichHocLoading ? LoadState.loading : LoadState.idle;
  LoadState get lichThiState =>
      scheduleProvider.lichThiLoading ? LoadState.loading : LoadState.idle;
  int get currentHocKy => scheduleProvider.currentHocKy;
  int get currentNamHoc => scheduleProvider.currentNamHoc;
  int get currentDotHoc => scheduleProvider.currentDotHoc;
  int get currentCN => scheduleProvider.currentCN;
  String get namHocLabel => scheduleProvider.namHocLabel;
  List<LichHoc> get lichHoc => scheduleProvider.lichHoc;
  List<LichThi> get lichThi => scheduleProvider.lichThi;

  // Grade
  LoadState get diemState =>
      gradeProvider.diemLoading ? LoadState.loading : LoadState.idle;
  double get gpa => gradeProvider.gpa;
  double get gpaHe4 => gradeProvider.gpaHe4;
  int get totalCredits => gradeProvider.totalCredits;
  Map<String, double> get gpaByKy => gradeProvider.gpaByKy;
  Map<String, List<DiemMonHoc>> get diemByKy => gradeProvider.diemByKy;
  Map<String, double> get gpaByKyHe4 => gradeProvider.gpaByKyHe4;
  List<DiemMonHoc> get diem => gradeProvider.diem;
  List<DiemMonHoc> get diemOverview => gradeProvider.diemOverview;
  DiemSummary? get diemSummary => gradeProvider.diemSummary;
  Map<String, DiemSummary> get semesterSummaries =>
      gradeProvider.semesterSummaries;

  // Finance
  LoadState get hocPhiState =>
      financeProvider.hocPhiLoading ? LoadState.loading : LoadState.idle;
  List<Map<String, Object?>> get paymentReceipts =>
      financeProvider.paymentReceipts;
  List<Map<String, Object?>> get feeDetails => financeProvider.feeDetails;
  List<Map<String, Object?>> get feeSummaries => financeProvider.feeSummaries;
  double get tongHocPhiPhaiDong => financeProvider.tongHocPhiPhaiDong;
  double get tongHocPhiDaDong => financeProvider.tongHocPhiDaDong;
  double get tongHocPhiConLai => financeProvider.tongHocPhiConLai;
  double get progressHocPhi => financeProvider.progressHocPhi;

  // All-time totals
  double get tongHocPhiAllTerms => financeProvider.tongHocPhiAllTerms;
  String? get tongThieuHocPhi => financeProvider.tongThieuHocPhi;
  double get tongHocPhiAllPhaiDong => financeProvider.tongHocPhiPhaiDong;
  double get tongHocPhiAllDaDong => financeProvider.tongHocPhiDaDong;
  double get tongHocPhiAllConLai => financeProvider.tongHocPhiConLai;
  double get hocPhiAllDaDong => tongHocPhiAllDaDong;
  List<Map<String, Object?>> get hocPhiHocKy => feeSummaries;
  double get progressHocPhiAll => tongHocPhiAllPhaiDong > 0
      ? (tongHocPhiAllDaDong / tongHocPhiAllPhaiDong).clamp(0.0, 1.0)
      : 0.0;

  // ── Backward Compatibility Methods ──────────────────────────

  List<LichHoc> getLichHocHomNay() => scheduleProvider.getLichHocHomNay();
  List<LichHoc> getLichHocNgayMai() => scheduleProvider.getLichHocNgayMai();
  List<LichThi> getUpcomingExams({int daysAhead = 7}) =>
      scheduleProvider.getUpcomingExams(daysAhead: daysAhead);
  List<LichHoc> getLichHocForDate(DateTime date) =>
      scheduleProvider.getLichHocForDate(date);
  List<LichThi> getLichThiForDate(DateTime date) =>
      scheduleProvider.getLichThiForDate(date);

  Future<bool> voteAndRefreshDiem(
    String tenMonHoc,
    int mucDo,
    dynamic diemId, {
    String nhanXet = '',
    String? maMonHoc,
  }) =>
      gradeProvider.voteAndRefreshDiem(
        tenMonHoc,
        mucDo,
        diemId,
        nhanXet: nhanXet,
        maMonHoc: maMonHoc,
      );

  /// Chỉ đồng bộ điểm (dùng cho RefreshIndicator trang Điểm)
  Future<void> syncGrades({bool forceRefresh = true}) async {
    final acquired = await SyncMutex.acquireLock(_currentMssv);
    if (_isSyncing || BackgroundSyncService.isSyncing || !acquired) {
      debugPrint('⚙️ [AppProvider] syncGrades bị hoãn do sync khác đang chạy.');
      _lastSyncSkipped = true;
      if (acquired) await SyncMutex.releaseLock(_currentMssv);
      notifyListeners();
      return;
    }
    _lastSyncSkipped = false;
    _isSyncing = true;
    HauApiService.resetSyncErrors();
    try {
      final prevDiemCount = gradeProvider.diem.length;
      await gradeProvider.syncDiem(forceRefresh: forceRefresh);
      await _detectAndNotify(
        prevDiemCount: prevDiemCount,
        prevLichHocCount: scheduleProvider.lichHoc.length,
        prevLichThiCount: scheduleProvider.lichThi.length,
        prevDaDong: financeProvider.tongHocPhiDaDong,
      );
      _collectSyncErrors();
      await refreshUnreadCount();
      notifyListeners();
    } finally {
      _isSyncing = false;
      await SyncMutex.releaseLock(_currentMssv);
    }
  }

  /// Chỉ đồng bộ lịch học + lịch thi (dùng cho RefreshIndicator trang Lịch)
  Future<void> syncSchedule({bool forceRefresh = true}) async {
    final acquired = await SyncMutex.acquireLock(_currentMssv);
    if (_isSyncing || BackgroundSyncService.isSyncing || !acquired) {
      debugPrint('⚙️ [AppProvider] syncSchedule bị hoãn do sync khác đang chạy.');
      _lastSyncSkipped = true;
      if (acquired) await SyncMutex.releaseLock(_currentMssv);
      notifyListeners();
      return;
    }
    _lastSyncSkipped = false;
    _isSyncing = true;
    HauApiService.resetSyncErrors();
    try {
      final prevLichHocCount = scheduleProvider.lichHoc.length;
      final prevLichThiCount = scheduleProvider.lichThi.length;

      await Future.wait([
        scheduleProvider.syncLichHoc(forceRefresh: forceRefresh),
        scheduleProvider.syncLichThi(forceRefresh: forceRefresh),
      ]);

      if (_notifEnabled) {
        await LocalNotificationService.scheduleClasses(
            _currentMssv, scheduleProvider.lichHoc, scheduleProvider.lichThi);
      } else {
        await LocalNotificationService.cancelAll();
      }

      await _detectAndNotify(
        prevDiemCount: gradeProvider.diem.length,
        prevLichHocCount: prevLichHocCount,
        prevLichThiCount: prevLichThiCount,
        prevDaDong: financeProvider.tongHocPhiDaDong,
      );
      _collectSyncErrors();
      await refreshUnreadCount();
      notifyListeners();
    } finally {
      _isSyncing = false;
      await SyncMutex.releaseLock(_currentMssv);
    }
  }

  /// Chỉ đồng bộ học phí (dùng cho RefreshIndicator trang Tài chính)
  Future<void> syncFinance({bool forceRefresh = true}) async {
    final acquired = await SyncMutex.acquireLock(_currentMssv);
    if (_isSyncing || BackgroundSyncService.isSyncing || !acquired) {
      debugPrint('⚙️ [AppProvider] syncFinance bị hoãn do sync khác đang chạy.');
      _lastSyncSkipped = true;
      if (acquired) await SyncMutex.releaseLock(_currentMssv);
      notifyListeners();
      return;
    }
    _lastSyncSkipped = false;
    _isSyncing = true;
    HauApiService.resetSyncErrors();
    try {
      final prevDaDong = financeProvider.tongHocPhiDaDong;
      await financeProvider.syncHocPhi(forceRefresh: forceRefresh);
      await _detectAndNotify(
        prevDiemCount: gradeProvider.diem.length,
        prevLichHocCount: scheduleProvider.lichHoc.length,
        prevLichThiCount: scheduleProvider.lichThi.length,
        prevDaDong: prevDaDong,
      );
      _collectSyncErrors();
      await refreshUnreadCount();
      notifyListeners();
    } finally {
      _isSyncing = false;
      await SyncMutex.releaseLock(_currentMssv);
    }
  }

  Future<void> changeHocKy(int hocKy) => scheduleProvider.changeHocKy(hocKy);
  Future<void> changeNamHoc(int year) => scheduleProvider.changeNamHoc(year);
  Future<void> changeDotHoc(int dot) => scheduleProvider.changeDotHoc(dot);
  Future<void> changeCN(int cn) => scheduleProvider.changeCN(cn);

  /// Lưu tổng tín chỉ bắt buộc từ chương trình đào tạo
  Future<void> setCurriculumMandatoryCredits(int tc) async {
    if (tc <= 0) return;
    _curriculumMandatoryCredits = tc;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('curriculum_mandatory_tc', tc);
    notifyListeners();
  }

  // ── Cleanup ──────────────────────────────
  @override
  void dispose() {
    WidgetsBinding.instance
        .removeObserver(this); // Hủy đăng ký lifecycle observer
    scheduleProvider.dispose();
    gradeProvider.dispose();
    financeProvider.dispose();
    curriculumProvider.dispose();
    super.dispose();
  }

  /// Lắng nghe trạng thái vòng đời của ứng dụng.
  /// Khi user mở lại app từ nền (resumed), reload lại cache để:
  ///   1. Đồng bộ SharedPreferences (vì getAll/getDismissedIds đã gọi prefs.reload()).
  ///   2. Nạp lại dữ liệu SQLite mới nhất vào RAM của các Provider,
  ///      giúp prevCount trong syncAll() luôn khớp thực tế — tránh thông báo trùng lặp.
  @override
  Future<void> didChangeAppLifecycleState(AppLifecycleState state) async {
    if (state == AppLifecycleState.detached) {
      try {
        final prefs = await SharedPreferences.getInstance();
        final remember = prefs.getBool(_kRemember) ?? false;
        if (!remember) {
          await WidgetDataSyncService.clearAllWidgetData();
        }
      } catch (_) {}
    } else if (state == AppLifecycleState.resumed) {
      debugPrint('[⚡ Resume] App mở lại — đang làm mới cache từ SQLite...');
      try {
        if (_currentMssv.isNotEmpty) {
          await _loadFromCache();
          // Lưu ý: _loadFromCache() đã gọi generateScheduleCards() bên trong,
          // nên thẻ thông báo lịch học/thi luôn được bù và cập nhật dù mạng chập chờn.

          // Sync API lại nếu đã hơn 30 phút kể từ lần sync cuối
          // (tránh sync liên tục khi user chỉ switch app nhanh)
          final now = DateTime.now();
          final shouldSync = _lastSyncTime == null ||
              now.difference(_lastSyncTime!) > const Duration(minutes: 30);

          if (shouldSync && !_isSyncing) {
            debugPrint('[⚡ Resume] Đã lâu hơn 30 phút — tiến hành sync API...');
            // Chạy nền, không await để không block UI
            syncAll(forceRefresh: true).then((_) {
              debugPrint('[⚡ Resume] Sync hoàn tất sau khi resume');
            });
          } else {
            debugPrint('[⚡ Resume] Sync gần đây (< 30 phút), bỏ qua fetch API');
          }
        }
      } catch (e) {
        debugPrint('⚠️ Lỗi làm mới cache khi resume: $e');
      }
    }
  }

  // ── Network check ─────────────────────────
  Future<bool> _checkNetwork() async {
    try {
      final r = await http
          .head(Uri.parse(HauApiService.base))
          .timeout(const Duration(seconds: 5));
      return r.statusCode < 500;
    } catch (_) {
      return false;
    }
  }
}
