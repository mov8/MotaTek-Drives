// Great road start and end, marking a stretch of a route being edited

import 'dart:math';

import 'package:drives/classes/classes.dart';
import 'package:drives/constants.dart';
import 'package:drives/helpers/geojson_helpers.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(CurrentTripItem.reset);

  // east along a road, a degree of latitude apart being about 111km
  List<List<double>> road() => [
        for (int i = 0; i <= 10; i++) [i * 0.01, 51.0]
      ];

  test('the stretch between two places on a line, either way round', () {
    for (var (from, to) in [(0.025, 0.065), (0.065, 0.025)]) {
      List<List<double>> stretch =
          stretchOfLine(road(), Point(from, 51.0001), Point(to, 50.9999));
      expect(stretch.first[0], closeTo(0.025, 0.0001));
      expect(stretch.last[0], closeTo(0.065, 0.0001));
      expect(stretch, hasLength(6));
    }
  });

  test('out and back along one road: the passes closest together', () {
    List<List<double>> line = [...road(), ...road().reversed.skip(1)];
    List<List<double>> stretch =
        stretchOfLine(line, const Point(0.02, 51.0), const Point(0.04, 51.0));
    expect(stretch, hasLength(lessThan(5)));
    expect(stretch.last[0], closeTo(0.04, 0.0001));
  });

  test('the start and end in the same place is nothing', () {
    expect(
        stretchOfLine(road(), const Point(0.02, 51.0), const Point(0.02, 51.0)),
        isEmpty);
  });

  test('editing: Great road start only over the route, then Great road end', () {
    CurrentTripItem trip = CurrentTripItem()..tripState = TripState.editing;
    expect(resolveChip(TripChip.addGreatRoad, trip), isEmpty);
    trip.overRoute = true;
    expect(
        resolveChip(TripChip.addGreatRoad, trip), [TripChip.greatRoadStart]);
    trip.greatRoadFrom = const Point(0.02, 51.0);
    expect(
        resolveChip(TripChip.addGreatRoad, trip), [TripChip.greatRoadFinish]);
    trip.overRoute = false;
    expect(resolveChip(TripChip.addGreatRoad, trip), isEmpty);
  });

  test('creating: Great road mode is offered from the first waypoint on', () {
    CurrentTripItem trip = CurrentTripItem()..tripState = TripState.manual;
    expect(CreateTripChips().shownChips(), contains(TripChip.addGreatRoad));
    trip.isGoodRoad = true;
    expect(CreateTripChips().shownChips(), contains(TripChip.greatRoadEnd));
    expect(CreateTripChips().shownChips(),
        isNot(contains(TripChip.addGreatRoad)));
  });
}
