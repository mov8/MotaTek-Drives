import 'package:flutter_test/flutter_test.dart';
import 'package:drives/models/models.dart';
import 'package:drives/services/planner_service.dart';

void main() {
  tearDown(() => Setup().fromJson(map: {
        'likeHistoric': 0,
        'likeChurches': 0,
        'avoidFerries': false,
      }));

  test('the sliders are saved with the settings and sent to Auto-route', () {
    Setup().fromJson(map: {'likeHistoric': 2, 'likeChurches': -1});
    expect(Setup().toJson()['likeHistoric'], 2);
    final Map likes = PlannerService().preferences['likes'];
    expect(likes['historic'], 2);
    expect(likes['churches'], -1);
    expect(likes['views'], 0);
  });

  test('away from a suggestion the router avoids what the settings say', () {
    Setup().avoidFerries = true;
    expect(PlannerService().routeAvoids['avoid_ferries'], true);
    expect(PlannerService().routeAvoids['avoid_motorways'], false);
  });
}
