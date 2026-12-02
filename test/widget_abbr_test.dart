import 'package:flutter_test/flutter_test.dart';
import 'package:Tram_Kien/services/widget/widget_hash_utils.dart';

/// Tên viết tắt toàn bộ cho widget 3 ngày / Tháng khi ngày có > 2 môn.
void main() {
  String abbr(String subject) => WidgetHashUtils.generateWidgetAbbr(
        subjectName: subject,
        shortName: WidgetHashUtils.generateShortName(subjectName: subject),
      );

  test('tên ngắn chưa được viết tắt vẫn ra chữ cái đầu', () {
    expect(abbr('Hệ điều hành'), 'HĐH');
  });

  test('tên dài dùng tên tắt sẵn có', () {
    expect(abbr('Mạng máy tính'), 'MMT');
  });

  test('giữ số ở cuối tên', () {
    expect(abbr('Đồ họa máy tính 3'), 'ĐHMT 3');
  });

  test('tên một từ giữ nguyên', () {
    expect(abbr('Python'), 'Python');
  });
}
