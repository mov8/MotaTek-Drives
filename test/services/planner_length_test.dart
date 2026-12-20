import 'package:flutter_test/flutter_test.dart';
import 'package:drives/services/services.dart';

void main() {
  final PlannerService planner = PlannerService();

  setUp(() {
    planner
      ..hours = PlannerService.usualHours
      ..miles = ''
      ..lengthTyped = false
      ..startPlace = null
      ..finishPlace = null;
  });

  test('untouched, three hours only fills a gap', () {
    expect(planner.lengthToSend, {'usual_minutes': 180});
  });

  test('a length typed is sent as chosen, hours or miles not both', () {
    planner.typeHours('2.5');
    expect(planner.lengthToSend, {
      'length': {'minutes': 150}
    });
    planner.typeMiles('60');
    expect(planner.hours, '');
    expect(planner.lengthToSend, {
      'length': {'miles': 60}
    });
    planner.typeMiles('');
    expect(planner.lengthToSend, {'usual_minutes': 180});
    planner.typeHours('');
    expect(planner.lengthToSend, isEmpty); // the server asks
  });

  test('a drive that ends somewhere else has no length', () {
    planner.finishPlace = {'id': 'osm:2', 'name': 'York'};
    expect(planner.roundTripAhead, isFalse);
    expect(planner.lengthToSend, isEmpty);
    planner.startPlace = {'id': 'osm:2', 'name': 'York'};
    expect(planner.roundTripAhead, isTrue);
  });
}
