import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:sqflite/sqflite.dart';
import '../database_service.dart';

class CurriculumDb {
  static const String cacheKey = 'curriculum_chinh';

  static Future<void> saveCourses(List<Map<String, String>> list) async {
    final hash = md5
        .convert(utf8.encode(jsonEncode(list)))
        .toString()
        .substring(0, 16);

    final d = await DatabaseService.db;
    final meta = await DatabaseService.getCacheMeta(cacheKey);
    if (meta != null && meta.dataHash == hash) {
      final count = Sqflite.firstIntValue(
            await d.rawQuery('SELECT COUNT(*) FROM curriculum_courses'),
          ) ??
          0;
      if (count > 0) {
        // Dữ liệu không đổi → chỉ gia hạn timestamp cache, tránh ghi lại toàn bộ bảng
        await DatabaseService.updateCacheMeta(cacheKey, hash);
        return;
      }
    }

    await d.transaction((txn) async {
      await txn.delete('curriculum_courses');
      for (final raw in list) {
        final ma = raw['ma']?.trim() ?? '';
        final ten = raw['ten']?.trim() ?? '';
        if (ma.isEmpty && ten.isEmpty) continue;

        final ky = raw['ky']?.trim() ?? '';
        final tinChiRaw = raw['tin_chi']?.trim() ?? '';
        final tongTietRaw = raw['tong_tiet']?.trim() ?? '';
        final code = ma.isNotEmpty
            ? ma
            : 'NO_CODE_${md5.convert(utf8.encode('$ten|$ky')).toString().substring(0, 10)}';

        await txn.insert(
          'curriculum_courses',
          {
            'course_code': code,
            'course_name': ten,
            'credits':
                double.tryParse(tinChiRaw)?.round() ?? int.tryParse(tinChiRaw),
            'knowledge_block': raw['khoi']?.trim() ?? '',
            'semester_index': int.tryParse(ky),
            'subject_id': ky, // Giữ nguyên chuỗi kỳ gốc nếu không phải số nguyên
            'total_periods': double.tryParse(tongTietRaw)?.round() ??
                int.tryParse(tongTietRaw),
            'is_elective': raw['tu_chon'] == '1' ? 1 : 0,
            'status': raw['elearning'] == '1' ? 'elearning' : 'planned',
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });

    await DatabaseService.updateCacheMeta(cacheKey, hash);
  }

  static Future<List<Map<String, String>>> getCourses() async {
    final d = await DatabaseService.db;
    final rows = await d.query('curriculum_courses', orderBy: 'id ASC');
    return rows.map((r) {
      final code = r['course_code']?.toString() ?? '';
      final ma = code.startsWith('NO_CODE_') ? '' : code;
      final kyRaw = r['subject_id']?.toString() ?? '';
      final ky = kyRaw.isNotEmpty
          ? kyRaw
          : (r['semester_index']?.toString() ?? '');
      final credits = r['credits']?.toString() ?? '';
      final periods = r['total_periods']?.toString() ?? '';
      return {
        'khoi': r['knowledge_block']?.toString() ?? '',
        'ky': ky,
        'ma': ma,
        'ten': r['course_name']?.toString() ?? '',
        'elearning': r['status']?.toString() == 'elearning' ? '1' : '0',
        'tu_chon': (r['is_elective'] as int? ?? 0) == 1 ? '1' : '0',
        'tin_chi': credits,
        'tong_tiet': periods,
      };
    }).toList();
  }
}
