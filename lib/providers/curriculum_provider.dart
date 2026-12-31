import 'package:flutter/foundation.dart';
import '../services/api/curriculum_api.dart';
import '../services/database_service.dart';
import '../services/db/curriculum_db.dart';
import '../services/global_api_queue.dart';

class CurriculumProvider extends ChangeNotifier {
  static const Duration _ttlCurriculum = Duration(hours: 24);

  List<Map<String, String>> _courses = [];
  Map<String, Map<String, List<Map<String, String>>>> _groupedCourses = {};
  int _totalCredits = 0;
  int _mandatoryCredits = 0;
  bool _loading = false;
  String? _error;

  List<Map<String, String>> get courses => _courses;
  Map<String, Map<String, List<Map<String, String>>>> get groupedCourses =>
      _groupedCourses;
  int get totalCredits => _totalCredits;
  int get mandatoryCredits => _mandatoryCredits;
  bool get loading => _loading;
  String? get error => _error;

  void _rebuildDerivedCache() {
    final grouped = <String, Map<String, List<Map<String, String>>>>{};
    int total = 0;
    int mandatory = 0;

    for (final r in _courses) {
      final k = r['khoi'] ?? '';
      final ky = r['ky'] ?? '';
      grouped.putIfAbsent(k, () => {}).putIfAbsent(ky, () => []).add(r);

      final tc = double.tryParse(r['tin_chi'] ?? '')?.round() ?? 0;
      total += tc;
      if (r['tu_chon'] != '1') {
        mandatory += tc;
      }
    }

    _groupedCourses = grouped;
    _totalCredits = total;
    _mandatoryCredits = mandatory;
  }

  void clearData() {
    _courses = [];
    _groupedCourses = {};
    _totalCredits = 0;
    _mandatoryCredits = 0;
    _loading = false;
    _error = null;
    notifyListeners();
  }

  Future<void> refreshFromCache() async {
    try {
      _courses = await CurriculumDb.getCourses();
      _rebuildDerivedCache();
      notifyListeners();
    } catch (e) {
      debugPrint('⚠️ [CurriculumProvider] Lỗi đọc cache: $e');
    }
  }

  Future<void> syncCurriculum({
    bool forceRefresh = false,
    RequestPriority priority = RequestPriority.low,
  }) async {
    if (_loading) {
      debugPrint(
          '⚙️ [CurriculumProvider] Chương trình đào tạo đang đồng bộ, bỏ qua.');
      return;
    }

    _loading = true;
    _error = null;
    notifyListeners();

    try {
      final isCached = !forceRefresh &&
          !(await DatabaseService.isStale(
              CurriculumDb.cacheKey, _ttlCurriculum));
      if (isCached) {
        await refreshFromCache();
        if (_courses.isNotEmpty) return;
      }

      final result =
          await CurriculumApi.fetchChuyenNganhChinh(priority: priority);
      if (result.success) {
        if (result.items.isNotEmpty) {
          await CurriculumDb.saveCourses(result.items);
          _courses = await CurriculumDb.getCourses();
        } else {
          _courses = [];
        }
        _rebuildDerivedCache();
        _error = null;
      } else {
        if (_courses.isEmpty) {
          await refreshFromCache();
        }
        _error = result.error ?? 'Không tải được chương trình đào tạo';
      }
    } catch (e) {
      if (_courses.isEmpty) {
        await refreshFromCache();
      }
      _error = e.toString();
    } finally {
      _loading = false;
      notifyListeners();
    }
  }
}
