// Leaving the route while following a trip. The aim is to follow the trip,
// not just to reach its end: the driver is brought back to the route as soon
// as possible, joining it heading onward rather than back the way they came,
// and the rest of the trip is kept as it was.
//
// The routes here run due east, and south, near Staines. At this latitude
// 0.0144 of longitude, or 0.009 of latitude, is about 1 km.

import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:drives/classes/classes.dart';
import 'package:drives/constants.dart';
import 'package:drives/models/other_models.dart';

import '../helpers/fake_router.dart';

const double lat = 51.4;

/// About 1 km east, and north
const double kmE = 0.0144;
const double kmN = 0.009;

/// A point [east] km east and [north] km north of the start
Point at(double east, [double north = 0]) =>
    Point(-0.6 + east * kmE, lat + north * kmN);

List<double> xy(Point p) => [p.x.toDouble(), p.y.toDouble()];

Maneuver turn(Point point, String road, {String type = 'turn'}) => Maneuver(
    roadFrom: road,
    roadTo: road,
    exit: 0,
    bearingBefore: 0,
    bearingAfter: 0,
    point: point,
    modifier: 'left',
    type: type,
    distance: 100);

/// A trip along [corners], with a point on the line every half km (as given),
/// a maneuver on each, and a waypoint at each of [stops]
CurrentTripItem following(List<Point> corners, List<Point> stops) {
  CurrentTripItem.reset();
  CurrentTripItem trip = CurrentTripItem();
  trip.tripState = TripState.following;
  trip.routes = [
    Route(
        lines: [for (Point p in corners) xy(p)],
        waypoints: [for (Point p in stops) Waypoint(point: p)])
  ];
  trip.maneuvers = [
    for (int i = 0; i < corners.length; i++)
      turn(corners[i], 'Road $i',
          type: i == 0
              ? 'depart'
              : i == corners.length - 1
                  ? 'arrive'
                  : 'turn')
  ];
  return trip;
}

/// 8 km due east, with a stop half way
CurrentTripItem eastwards() =>
    following([for (int i = 0; i <= 16; i++) at(i / 2)], [at(0), at(4), at(8)]);

/// 4 km east, then 4 km south
CurrentTripItem eastThenSouth() => following([
      for (int i = 0; i <= 8; i++) at(i / 2),
      for (int i = 1; i <= 8; i++) at(4, -i / 2),
    ], [
      at(0),
      at(4, -4)
    ]);

void main() {
  late FakeRouter router;
  setUp(() => router = FakeRouter()..install());

  /// Where the router was asked to rejoin the route
  Point rejoinedAt() =>
      Point(router.requests.single[1][0], router.requests.single[1][1]);

  double east(Point p) => (p.x - at(0).x) / kmE;
  double north(Point p) => (p.y - lat) / kmN;

  group('rejoining the route', () {
    test('rejoins soon and further on, not at the finish', () async {
      CurrentTripItem trip = eastwards();
      // left the route 1 km along, now 1.2 km north of it, 1.5 km along
      await trip.changeRoute(
          position: at(1.5, 1.2), routeIndex: 0, pointIndex: 2);

      expect(router.requests, hasLength(1));
      expect(east(rejoinedAt()), inInclusiveRange(1.6, 2.7));
      expect(north(rejoinedAt()), closeTo(0, 0.01));
      // routed on to a point just beyond, so it's joined facing onward
      List<double> beyond = router.requests.single[2];
      expect(beyond[0], greaterThan(rejoinedAt().x));
    });

    test('keeps the rest of the trip as it was, and every waypoint', () async {
      CurrentTripItem trip = eastwards();
      await trip.changeRoute(
          position: at(1.5, 1.2), routeIndex: 0, pointIndex: 2);

      // from 3.5 km on, the very points the trip had
      expect(trip.routes.last.lines.sublist(trip.routes.last.lines.length - 10),
          [for (int i = 7; i <= 16; i++) xy(at(i / 2))]);
      // what had been driven is still there
      expect(trip.routes.first.lines.take(3),
          [for (int i = 0; i <= 2; i++) xy(at(i / 2))]);
      expect([for (Route r in trip.routes) ...r.waypoints.map((w) => w.point)],
          [at(0), at(4), at(8)]);
    });

    test('the directions go back, then to the trip\'s own turns', () async {
      CurrentTripItem trip = eastwards();
      await trip.changeRoute(
          position: at(1.5, 1.2), routeIndex: 0, pointIndex: 2);

      List<String> roads = [for (Maneuver m in trip.maneuvers) m.roadFrom];
      // the turns already passed, then the way back from the router
      expect(roads.take(4), ['Road 0', 'Road 1', 'Road 2', 'Road 1']);
      expect(roads.sublist(roads.length - 9),
          [for (int i = 8; i <= 16; i++) 'Road $i']);
      // the way back's first turn is the one coming up
      expect(trip.maneuvers[3].roadFrom, 'Road 1');
      // only the trip's end says arrive - the way back doesn't
      expect(trip.maneuvers.where((m) => m.type == 'arrive'), hasLength(1));
    });

    test('missing a turn, heads for the next road rather than back', () async {
      CurrentTripItem trip = eastThenSouth();
      // carried straight on 1.2 km past the corner
      await trip.changeRoute(position: at(5.2), routeIndex: 0, pointIndex: 8);

      expect(east(rejoinedAt()), closeTo(4, 0.01));
      expect(north(rejoinedAt()), inInclusiveRange(-2.0, -0.2));
    });

    test('never goes back to road already driven', () async {
      CurrentTripItem trip = eastwards();
      // 6 km along, but now nearest to a part driven long ago
      await trip.changeRoute(
          position: at(2, 1.1), routeIndex: 0, pointIndex: 12);

      expect(east(rejoinedAt()), greaterThanOrEqualTo(6));
    });

    test('of two parts as near as each other, takes the one due first',
        () async {
      // out east, 100 m south, and back west - passing the driver twice
      CurrentTripItem trip = following([
        for (int i = 0; i <= 8; i++) at(i / 2),
        for (int i = 8; i >= 0; i--) at(i / 2, -0.1),
      ], [
        at(0),
        at(0, -0.1)
      ]);
      await trip.changeRoute(
          position: at(1.5, 1.2), routeIndex: 0, pointIndex: 2);

      expect(north(rejoinedAt()), closeTo(0, 0.01));
    });

    test('with no signal the trip is left alone', () async {
      CurrentTripItem trip = eastwards();
      router.statusCode = 500;
      List<Route> routes = trip.routes;
      int maneuvers = trip.maneuvers.length;

      await trip.changeRoute(
          position: at(1.5, 1.2), routeIndex: 0, pointIndex: 2);

      expect(trip.routes, same(routes));
      expect(trip.routes.single.waypoints, hasLength(3));
      expect(trip.maneuvers, hasLength(maneuvers));
    });
  });
}
