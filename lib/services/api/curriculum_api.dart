import 'package:flutter/foundation.dart';
import 'package:html/dom.dart' as dom;
import '../hau_api_service.dart';
import '../global_api_queue.dart';
import '../mock_data.dart';

typedef CurriculumResult = ({
  List<Map<String, String>> items,
  bool success,
  String? error,
});

class CurriculumApi {
  /// Tải Chương trình đào tạo chính từ `/SinhVien/ChuyenNganhChinh`.
  /// Dùng 2D grid (hỗ trợ cả `th`/`td`, `rowspan`, `colspan`) để không bị lệch cột.
  static Future<CurriculumResult> fetchChuyenNganhChinh({
    RequestPriority priority = RequestPriority.low,
  }) async {
    if (HauApiService.currentMssv == 'admin' && MockData.isEnabled) {
      return (
        items: MockData.getChuyenNganhChinh(),
        success: true,
        error: null,
      );
    }

    try {
      final res = await HauApiService.authedGet(
        Uri.parse('${HauApiService.base}/SinhVien/ChuyenNganhChinh'),
        area: 'Chương trình đào tạo',
        priority: priority,
      );
      if (!res.ok) {
        return (
          items: const <Map<String, String>>[],
          success: false,
          error: res.detail ??
              res.error?.name ??
              'Không thể tải chương trình đào tạo',
        );
      }

      final doc = HauApiService.parseHtml(res.response!.body) as dom.Document;
      final table = _findCurriculumTable(doc);
      if (table == null) {
        return (
          items: const <Map<String, String>>[],
          success: false,
          error: 'Không tìm thấy bảng chương trình đào tạo trên trang',
        );
      }

      final allRows = table.querySelectorAll('tr');
      if (allRows.length < 2) {
        return (
          items: const <Map<String, String>>[],
          success: true,
          error: null,
        );
      }

      // Xác định vị trí dòng header và các dòng dữ liệu
      final tbodyRows = table.querySelectorAll('tbody tr');
      final headerRow = table.querySelector('thead tr') ?? allRows.first;
      final headers = headerRow
          .querySelectorAll('th, td')
          .map((e) => e.text.trim().toLowerCase())
          .toList();

      final dataRows = tbodyRows.isNotEmpty
          ? tbodyRows.where((r) => r != headerRow).toList()
          : allRows.skip(1).toList();

      if (dataRows.isEmpty) {
        return (
          items: const <Map<String, String>>[],
          success: true,
          error: null,
        );
      }

      final grid = _parseElementGrid(dataRows);
      final colMap = _resolveColumns(headers);
      final result = <Map<String, String>>[];

      String lastKhoi = '';
      String lastKy = '';

      for (final row in grid) {
        if (row.length < 6) continue;

        String cellText(int idx) =>
            (idx >= 0 && idx < row.length) ? (row[idx]?.text.trim() ?? '') : '';

        bool cellHasContent(int idx) {
          if (idx < 0 || idx >= row.length) return false;
          final el = row[idx];
          if (el == null) return false;
          if (el.text.trim().isNotEmpty) return true;
          // Hỗ trợ checkbox / icon (<i>, <input>, <img>, <svg>, <span>)
          return el.children.isNotEmpty;
        }

        final khoi = cellText(colMap.khoi);
        final ky = cellText(colMap.ky);
        if (khoi.isNotEmpty) lastKhoi = khoi;
        if (ky.isNotEmpty) lastKy = ky;

        final ma = cellText(colMap.ma);
        final ten = cellText(colMap.ten);
        if (ma.isEmpty && ten.isEmpty) continue;
        // Bỏ qua dòng tổng kết nếu có
        final lowerTen = ten.toLowerCase();
        final lowerMa = ma.toLowerCase();
        if (lowerMa == 'mã học phần' ||
            lowerMa == 'mã môn' ||
            lowerTen.startsWith('tổng cộng') ||
            lowerTen.startsWith('tổng số')) {
          continue;
        }

        result.add({
          'khoi': lastKhoi,
          'ky': lastKy,
          'ma': ma,
          'ten': ten,
          'elearning': cellHasContent(colMap.elearning) ? '1' : '0',
          'tu_chon': cellHasContent(colMap.tuChon) ? '1' : '0',
          'tin_chi': cellText(colMap.tinChi),
          'tong_tiet': cellText(colMap.tongTiet),
        });
      }

      return (items: result, success: true, error: null);
    } catch (e) {
      debugPrint('⚠️ [CurriculumApi] fetchChuyenNganhChinh error: $e');
      return (
        items: const <Map<String, String>>[],
        success: false,
        error: e.toString(),
      );
    }
  }

  static dom.Element? _findCurriculumTable(dom.Document doc) {
    final tables = doc.querySelectorAll('table');
    if (tables.isEmpty) return null;

    // Ưu tiên bảng có chữ ký đặc trưng của Chương trình đào tạo (chỉ đọc phần đầu để nhẹ CPU)
    for (final t in tables) {
      final headText = t.querySelector('thead')?.text.toLowerCase() ??
          t.querySelectorAll('tr').take(3).map((r) => r.text).join(' ').toLowerCase();
      final hasSubject = headText.contains('tên học phần') ||
          headText.contains('tên môn') ||
          headText.contains('mã học phần') ||
          headText.contains('mã môn');
      final hasCredit = headText.contains('tín chỉ') || headText.contains('số tc');
      if (hasSubject && hasCredit) return t;
    }

    return doc.querySelector('table.table') ??
        doc.querySelector('.table-bordered') ??
        tables.first;
  }

  /// Trải phẳng bảng HTML hỗ trợ cả `<th>`, `<td>`, `rowspan` và `colspan`,
  /// giữ nguyên `dom.Element` để kiểm tra được icon/checkbox.
  static List<List<dom.Element?>> _parseElementGrid(List<dom.Element> trs) {
    final grid = <List<dom.Element?>>[];
    final occupied = <String>{};

    for (int r = 0; r < trs.length; r++) {
      final cells = trs[r].querySelectorAll('th, td');
      if (cells.isEmpty) continue;

      int c = 0;
      for (final cell in cells) {
        while (occupied.contains('$r,$c')) {
          c++;
        }
        final rs = int.tryParse(cell.attributes['rowspan'] ?? '1') ?? 1;
        final cs = int.tryParse(cell.attributes['colspan'] ?? '1') ?? 1;

        for (int dr = 0; dr < rs; dr++) {
          final targetRow = r + dr;
          for (int dc = 0; dc < cs; dc++) {
            final targetCol = c + dc;
            occupied.add('$targetRow,$targetCol');
            while (grid.length <= targetRow) {
              grid.add(<dom.Element?>[]);
            }
            while (grid[targetRow].length <= targetCol) {
              grid[targetRow].add(null);
            }
            grid[targetRow][targetCol] = cell;
          }
        }
        c += cs;
      }
    }
    return grid;
  }

  static ({
    int khoi,
    int ky,
    int ma,
    int ten,
    int elearning,
    int tuChon,
    int tinChi,
    int tongTiet,
  }) _resolveColumns(List<String> headers) {
    int findCol(List<String> patterns, int fallback) {
      for (int i = 0; i < headers.length; i++) {
        final h = headers[i];
        if (patterns.any((p) => h.contains(p))) return i;
      }
      return fallback;
    }

    // Mặc định theo bảng 10 cột chuẩn của HAU:
    // [0]Khối [1]Kỳ [2]Mã [3]Tên [4]EL [5]TC [6]SoTC [7]TongTiet [8]ChiTiet [9]TaiLieu
    return (
      khoi: findCol(['khối'], 0),
      ky: findCol(['kỳ', 'học kỳ'], 1),
      ma: findCol(['mã học phần', 'mã môn', 'ký hiệu'], 2),
      ten: findCol(['tên học phần', 'tên môn'], 3),
      elearning: findCol(['e-learning', 'elearning', 'el'], 4),
      tuChon: findCol(['tự chọn'], 5),
      tinChi: findCol(['số tc', 'tín chỉ', 'số tín chỉ'], 6),
      tongTiet: findCol(['tổng tiết', 'số tiết'], 7),
    );
  }
}

