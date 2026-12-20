import 'package:drives/services/planner_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Map pub(String name, double along) =>
      {'name': name, 'kind': 'pub', 'along': along};

  test('a pub taken out and another put in is ticked off again', () {
    List checks = [
      {'wanted': 'A pub about halfway', 'got': 'The Bell, about 60 min in', 'ok': true},
      {'wanted': 'Historic sites', 'got': 'Belvoir Castle', 'ok': true},
    ];
    PlannerService.checksWithout(checks, pub('The Bell', 0.5));
    expect(checks[0]['ok'], false);
    expect(checks[0]['got'], 'none now - you took The Bell out');
    PlannerService.checksWith(checks, pub('The Crown', 0.5), 120);
    expect(checks[0]['ok'], true);
    expect(checks[0]['got'], 'The Crown, about 60 min in');
    expect(checks[1]['got'], 'Belvoir Castle');
  });

  test('taking one of several places out leaves the others ticked', () {
    List checks = [
      {'wanted': 'Pubs', 'got': 'The Bell, The Crown', 'ok': true},
    ];
    PlannerService.checksWithout(checks, pub('The Bell', 0.5));
    expect(checks[0], {'wanted': 'Pubs', 'got': 'The Crown', 'ok': true});
  });

  test('a pub added where none was found is ticked off', () {
    List checks = [
      {'wanted': 'A pub on the way', 'got': 'none on this route', 'ok': false},
    ];
    PlannerService.checksWith(checks, pub('The Crown', 0.25), 80);
    expect(checks[0]['got'], 'The Crown, about 20 min in');
    expect(checks[0]['ok'], true);
  });
}
