import 'package:dosenest/utils/schedule_planner.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('schedule planner', () {
    test('fixed times are normalized, deduplicated and sorted', () {
      expect(
        normalizeTimes(<String>['22:00', '10:00', '10:00', 'bad']),
        <String>['10:00', '22:00'],
      );
    });

    test('interval expands from the first dose time around midnight', () {
      expect(
        expandInterval('10:00', 8),
        <String>['02:00', '10:00', '18:00'],
      );
      expect(
        expandInterval('22:00', 4),
        <String>['02:00', '06:00', '10:00', '14:00', '18:00', '22:00'],
      );
    });

    test('invalid interval input is ignored', () {
      expect(expandInterval('10:00', 0), isEmpty);
      expect(expandInterval('25:00', 4), isEmpty);
    });
  });
}
