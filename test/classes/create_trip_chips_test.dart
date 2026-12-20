// The Explore page's ActionChips: which show for the trip as it is.

import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:drives/classes/classes.dart';
import 'package:drives/constants.dart';
import 'package:drives/models/models.dart';

void main() {
  setUp(CurrentTripItem.reset);

  test('beyond the start and end of a round trip: one chip moves both', () {
    CurrentTripItem trip = CurrentTripItem()
      ..tripState = TripState.editing
      ..waypointState = WaypointState.extendBoth
      ..routes = [
        Route(waypoints: [
          for (int i = 0; i < 3; i++) Waypoint(point: Point(i * 0.01, 51.4))
        ])
      ];

    expect(resolveChip(TripChip.waypoint, trip), [TripChip.extendBoth]);
  });

  test('a saved trip can be cleared from the map', () {
    expect(chipsForPhase[PlanPhase.loaded], contains(TripChip.clear));
  });

  test('a loaded trip offers Steps - if it has any (testing, 2026-12-02)', () {
    CurrentTripItem trip = CurrentTripItem()..tripState = TripState.loaded;
    expect(CreateTripChips().shownChips(), isNot(contains(TripChip.steps)),
        reason: "a tracked trip hasn't any");

    trip.maneuvers = [
      Maneuver(
          roadFrom: 'High Street',
          roadTo: 'Mill Lane',
          bearingBefore: 0,
          bearingAfter: 90,
          exit: 0,
          point: const Point(0, 0),
          modifier: 'right',
          type: 'turn',
          distance: 100)
    ];

    expect(CreateTripChips().shownChips(), contains(TripChip.steps));
  });

  test("a trip's mileage is the router's, or measured along its line", () {
    // a hundredth of a degree of latitude is about 0.7 miles
    MyTripItem trip = MyTripItem(title: 't', subTitle: '')
      ..routes = [
        Route(lines: [
          [0.0, 51.0],
          [0.0, 51.1]
        ])
      ];
    expect(trip.miles, closeTo(6.9, 0.1), reason: 'e.g. a tracked trip');

    trip.distance = 12.5;
    expect(trip.miles, 12.5);
  });

  test("the chip doing both ends says so: 'Extend start and end'", () {
    expect(TripChip.extendBoth.label, 'Extend start and end');
  });

  test('tracking ended before driving anywhere leaves nothing to keep', () {
    CurrentTripItem trip = CurrentTripItem()
      ..tripState = TripState.stoppedTracking
      ..routes = [
        Route(waypoints: [
          Waypoint(point: Point(0.0, 51.4))
        ], lines: [
          [0.0, 51.4]
        ])
      ];
    expect(nothingTracked(trip), isTrue);
  });

  test('a drive that was tracked is kept', () {
    CurrentTripItem trip = CurrentTripItem()
      ..tripState = TripState.stoppedTracking
      ..routes = [
        Route(waypoints: [
          Waypoint(point: Point(0.0, 51.4)),
          Waypoint(point: Point(0.05, 51.4)),
        ], lines: [
          [0.0, 51.4],
          [0.05, 51.4]
        ])
      ];
    expect(nothingTracked(trip), isFalse);
  });

  // On the web a letter does what clicking a chip does
  test("each chip's key is a letter of its name", () {
    for (TripChip chip in TripChip.values) {
      expect(chip.shortcut, hasLength(1), reason: chip.label);
      expect(chip.label.toLowerCase(), contains(chip.shortcut));
    }
  });

  test('no two chips shown together share a key', () {
    for (TripState state in TripState.values) {
      for (WaypointState waypointState in WaypointState.values) {
        for (HighliteActions highlight in HighliteActions.values) {
          for (int waypoints in [0, 1, 3]) {
            for (bool other in [false, true]) {
              CurrentTripItem.reset();
              CurrentTripItem trip = CurrentTripItem()
                ..tripState = state
                ..waypointState = waypointState
                ..highliteActions = highlight
                ..isGoodRoad = other
                ..aiSuggestion = other
                ..groupDriveId = 'drive'
                ..routes = [
                  Route(waypoints: [
                    for (int i = 0; i < waypoints; i++)
                      Waypoint(point: Point(i * 0.01, 51.4))
                  ])
                ];
              List<TripChip> shown = [
                for (TripChip listed in chipsForPhase[phaseOf(trip)] ?? [])
                  ...resolveChip(listed, trip)
              ];
              expect(
                  {for (TripChip c in shown) c.shortcut}.length, shown.length,
                  reason: '$shown');
            }
          }
        }
      }
    }
  });
}
