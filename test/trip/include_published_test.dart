// Including what others have published (Explore, a tap on its shield): a
// point of interest is only listed with the trip, a great road is routed
// along, and goes with its waypoints.

import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:drives/classes/classes.dart';
import 'package:drives/constants.dart';
import 'package:drives/helpers/geojson_helpers.dart';
import 'package:drives/models/other_models.dart' show Follower;

import '../helpers/fake_router.dart';

// A route west to east along one line of latitude
const Point west = Point(-0.60, 51.40);
const Point middle = Point(-0.50, 51.40);
const Point east = Point(-0.40, 51.40);

/// A great road just north of the route, from [from] to [to] degrees east
List<List<double>> road(double from, double to) => [
      for (int i = 0; i <= 12; i++) [from + (to - from) * i / 12, 51.41]
    ];

List<Point> waypointsOf(CurrentTripItem trip) =>
    [for (Waypoint w in trip.routes.last.waypoints) w.point];

Future<String?> include(CurrentTripItem trip, List<List<double>> line) =>
    trip.includePublished(
        place: {'kind': 'road', 'name': 'The Pass', 'description': 'Twisty'},
        at: const Point(0, 0),
        line: line);

void main() {
  late CurrentTripItem trip;

  setUp(() {
    CurrentTripItem.reset();
    trip = CurrentTripItem();
    trip.tripState = TripState.manual;
    FakeRouter().install();
  });

  test('a point of interest is listed without changing the route', () async {
    await trip.addWaypoint(point: west);
    await trip.addWaypoint(point: east);

    await trip.includePublished(
        place: {'kind': 'point', 'name': 'The view', 'type': 1},
        at: const Point(-0.5, 51.45),
        line: []);

    expect(waypointsOf(trip), [west, east]);
    expect(trip.pointsOfInterest.last.name, 'The view');
  });

  test('creating, a road goes on the end, joined at its nearest end', () async {
    await trip.addWaypoint(point: west);
    await trip.addWaypoint(point: middle);

    // given far end first
    expect(await include(trip, road(-0.30, -0.45)), isNull);

    // only its two ends
    final List<Waypoint> waypoints = trip.routes.last.waypoints;
    expect(waypoints.length, 4);
    expect(waypoints[2].point, const Point(-0.45, 51.41));
    expect(waypoints[2].isGoodRoad, isFalse); // the way there
    expect(waypoints[3].isGoodRoad, isTrue);
    expect(waypoints[3].point.x, closeTo(-0.30, 1e-9));
    expect(trip.goodRoads.length, 1);
    expect(trip.pointsOfInterest.where((p) => p.type == 13).single.name,
        'The Pass');
  });

  test('editing, a road goes between the anchor waypoints beside it', () async {
    for (Point point in [west, middle, east]) {
      await trip.addWaypoint(point: point);
    }
    trip.tripState = TripState.editing;

    await include(trip, road(-0.52, -0.58));

    final List<Point> points = waypointsOf(trip);
    expect(points.length, 5);
    expect(points.first, west);
    expect(points.sublist(3), [middle, east]);
    // westmost end first, the way the route is going
    expect(points[1].x, closeTo(-0.58, 1e-9));
  });

  test('a waypoint put inside a great road stays part of it', () async {
    for (Point point in [west, middle, east]) {
      await trip.addWaypoint(point: point);
    }
    trip.tripState = TripState.editing;
    await include(trip, road(-0.58, -0.52));

    // as Insert waypoint does, between the road's two
    trip.waypointState = WaypointState.insert;
    trip.routes.last.waypoints[1].selected = true;
    await trip.addWaypoint(point: const Point(-0.55, 51.41));

    expect(trip.routes.last.waypoints[2].isGoodRoad, isTrue);
    expect(trip.goodRoads.length, 1);
    expect(trip.goodRoads.single.waypoints.length, 3);
  });

  for (final (String which, int index) in [('first', 1), ('last', 2)]) {
    test("removing a road's $which waypoint ends the road and its description",
        () async {
      for (Point point in [west, middle, east]) {
        await trip.addWaypoint(point: point);
      }
      trip.tripState = TripState.editing;
      await include(trip, road(-0.58, -0.52));

      await trip.removeWaypoint(index: index);

      expect(waypointsOf(trip).length, 4);
      expect(trip.routes.last.waypoints.any((w) => w.isGoodRoad), isFalse);
      expect(trip.goodRoads, isEmpty);
      expect(trip.pointsOfInterest.where((p) => p.type == 13), isEmpty);

      await trip.undo();
      expect(waypointsOf(trip).length, 5);
      expect(trip.pointsOfInterest.where((p) => p.type == 13).length, 1);
    });
  }

  test('clearing the trip leaves the group drive and its cars', () async {
    trip.groupDriveId = 'abc';
    trip.followers = [Follower(position: [-0.5, 51.4])];

    trip.clearAll();

    expect(trip.groupDriveId, '');
    expect(trip.followers, isEmpty);
  });

  test('a great road published twice has one shield, none if the trip has it',
      () {
    Map<String, dynamic> shield(String uri, double x) => {
          'geometry': {
            'type': 'MultiPoint',
            'coordinates': [
              [x, 51.4]
            ]
          },
          'properties': {'uri': uri, 'name': 'The Pass'},
        };
    List<Map<String, dynamic>> drawn({Set<String> shown = const {}}) =>
        shieldsForView([shield('road:1', -0.5), shield('road:2', -0.45)],
            south: 51, west: -1, north: 52, east: 0, shown: shown);

    expect(drawn().length, 1);
    expect(drawn(shown: {'the pass'}), isEmpty);
  });
}
