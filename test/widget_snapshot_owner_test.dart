import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:Tram_Kien/models/widget_schedule_snapshot.dart';

/// Dữ liệu widget gắn theo từng tài khoản: snapshot mang mã sinh viên chủ sở hữu.
void main() {
  group('WidgetScheduleSnapshot.owner', () {
    test('owner được ghi và đọc lại qua JSON', () {
      const snap = WidgetScheduleSnapshot(generatedAt: 1, sessions: [], owner: 'TEST_SV_A');
      final back = WidgetScheduleSnapshot.fromJsonString(snap.toJsonString());
      expect(back.owner, 'TEST_SV_A');
    });

    test('snapshot cũ không có owner thì owner = null (bị coi là không thuộc ai)', () {
      final back = WidgetScheduleSnapshot.fromJsonString('{"version":1,"generatedAt":1,"sessions":[]}');
      expect(back.owner, isNull);
      expect(back.toJson().containsKey('owner'), isFalse);
    });

    test('owner rỗng được chuẩn hoá thành null', () {
      final back = WidgetScheduleSnapshot.fromJsonString('{"version":1,"generatedAt":1,"sessions":[],"owner":""}');
      expect(back.owner, isNull);
    });

    test('withOwner giữ nguyên dữ liệu, chỉ đổi chủ sở hữu', () {
      const snap = WidgetScheduleSnapshot(generatedAt: 5, sessions: [], tz: 'Asia/Ho_Chi_Minh');
      final owned = snap.withOwner('TEST_SV_B');
      expect(owned.owner, 'TEST_SV_B');
      expect(owned.generatedAt, 5);
      expect(owned.tz, 'Asia/Ho_Chi_Minh');
    });
  });

  group('Native widget chỉ hiện snapshot của tài khoản đang dùng', () {
    test('iOS: readSnapshotFromAppGroup kiểm tra widget_active_owner', () {
      for (final path in ['ios/ScheduleWidgetExtension/ScheduleWidgetKit.swift', 'ios/Runner/ScheduleWidgetKit.swift']) {
        final src = File(path).readAsStringSync();
        expect(src.contains('"widget_active_owner"'), isTrue, reason: path);
        expect('ownedByActive(payload)'.allMatches(src).length, 2, reason: path);
      }
    });

    test('Android: cả 4 widget đọc snapshot đều gọi WidgetIds.ownerMatches', () {
      const dir = 'android/app/src/main/kotlin/com/tramkien/hau';
      for (final f in [
        'SingleDay2x2ScheduleWidgetProvider.kt',
        'MonthToday4x2ScheduleWidgetProvider.kt',
        'ThreeDaysScheduleWidgetProvider.kt',
        'WeeklyScheduleWidgetProvider.kt',
      ]) {
        final src = File('$dir/$f').readAsStringSync();
        expect(src.contains('WidgetIds.ownerMatches(context,'), isTrue, reason: f);
      }
    });
  });
}
