/// Leaving the route while following a trip. The aim is to follow the trip,
/// not just to reach its end: findRejoin() picks where to get back onto it,
/// and CurrentTripItem.changeRoute() asks the router for the way there only -
/// from that point on the trip is as it was.
library;

import 'dart:math';

import '/classes/route.dart' as mt;
import '/models/other_models.dart';

const double _metresPerDegree = 111320;

/// From [a] to [b] in metres east and north - near enough over a few km
(double, double) _offset(Point a, Point b) => (
      (b.x - a.x) * _metresPerDegree * cos(a.y * pi / 180),
      (b.y - a.y) * _metresPerDegree,
    );

double _metres(Point a, Point b) {
  var (double east, double north) = _offset(a, b);
  return sqrt(east * east + north * north);
}

Point _point(List<double> xy) => Point(xy[0], xy[1]);

/// How far [position] is from the stretch of line from [a] to [b]. (To the
/// line's points alone, a straight road with few of them looked far away)
double metresToStretch(Point position, List<double> a, List<double> b) {
  var (double ax, double ay) = _offset(position, _point(a));
  var (double bx, double by) = _offset(position, _point(b));
  double dx = bx - ax, dy = by - ay;
  double length = dx * dx + dy * dy;
  double t =
      length == 0 ? 0 : (-(ax * dx + ay * dy) / length).clamp(0, 1).toDouble();
  double x = ax + t * dx, y = ay + t * dy;
  return sqrt(x * x + y * y);
}

/// A place on the route: [point], between points [segment] and segment + 1
/// of the line of routes[route]
class RoutePlace {
  final int route;
  final int segment;
  final Point point;
  const RoutePlace(this.route, this.segment, this.point);
}

/// Where to rejoin the route ([join]), and a point a little further on
/// ([onward]) - routed through both, the driver joins facing the right way
class Rejoin {
  final RoutePlace join;
  final RoutePlace onward;
  const Rejoin(this.join, this.onward);
}

/// How far apart the places considered are, and how far on [Rejoin.onward] is
const double _spacing = 50;
const double _onwardBy = 150;

/// Where to bring a driver at [position] back to the route, which they left
/// at point [leftPoint] of routes[leftRoute] - null if there's none of it
/// left.
///
/// It's the nearest place still to be driven that is reached heading onward:
/// the way to it from the driver runs with the route there, not against it,
/// so they aren't sent back the way they came. Only if there's no such place
/// is it simply the nearest. Where the route comes by twice about as near,
/// it's the part due first, so no more of the trip is missed than need be.
Rejoin? findRejoin(
    {required List<mt.Route> routes,
    required Point position,
    int leftRoute = 0,
    int leftPoint = 0}) {
  List<RoutePlace> places = [];
  List<double> along = []; // metres from where the route was left
  List<double> away = []; // metres from the driver
  List<bool> headingOn = [];
  double driven = 0;
  for (int r = leftRoute; r < routes.length; r++) {
    List<List<double>> lines = routes[r].lines;
    for (int j = r == leftRoute ? leftPoint : 0; j < lines.length - 1; j++) {
      Point a = _point(lines[j]), b = _point(lines[j + 1]);
      double length = _metres(a, b);
      if (length == 0) continue;
      var (double roadEast, double roadNorth) = _offset(a, b);
      int steps = max(1, (length / _spacing).ceil());
      for (int s = 1; s <= steps; s++) {
        Point p = s == steps
            ? b
            : Point(
                a.x + (b.x - a.x) * s / steps, a.y + (b.y - a.y) * s / steps);
        var (double east, double north) = _offset(position, p);
        double distance = sqrt(east * east + north * north);
        places.add(RoutePlace(r, j, p));
        along.add(driven + length * s / steps);
        away.add(distance);
        // within about 75 degrees of the way the road goes there
        headingOn.add(
            east * roadEast + north * roadNorth > 0.25 * distance * length);
      }
      driven += length;
    }
  }
  if (places.isEmpty) return null;

  List<int> choices = [
    for (int i = 0; i < places.length; i++)
      if (headingOn[i]) i
  ];
  if (choices.isEmpty) choices = [for (int i = 0; i < places.length; i++) i];
  double nearest = choices.map((i) => away[i]).reduce(min);
  double asGood = nearest + max(250, nearest * 0.2);
  int join = choices.firstWhere((i) => away[i] <= asGood);

  int onward = join;
  while (
      onward < places.length - 1 && along[onward] - along[join] < _onwardBy) {
    onward++;
  }
  return Rejoin(places[join], places[onward]);
}

/// The position of each route's point [point] counting along them all
int flatIndex(List<mt.Route> routes, int route, int point) {
  for (int r = 0; r < route && r < routes.length; r++) {
    point += routes[r].lines.length;
  }
  return point;
}

/// Where each of [points] - which are in the order they're driven, as
/// maneuvers and waypoints are - comes on the routes' lines, counting along
/// them all (flatIndex()). Each is looked for from the one before, so a
/// route that crosses itself is taken in order.
List<int> placesAlong(List<mt.Route> routes, List<Point> points) {
  List<Point> line = [
    for (mt.Route route in routes)
      for (List<double> xy in route.lines) _point(xy)
  ];
  List<int> found = [];
  int from = 0;
  for (Point point in points) {
    int best = from;
    double bestMetres = double.infinity;
    for (int i = from; i < line.length; i++) {
      double metres = _metres(point, line[i]);
      if (metres < bestMetres) {
        best = i;
        bestMetres = metres;
      } else if (bestMetres <= 50) {
        break; // it's here - not wherever the route next comes by
      }
    }
    found.add(best);
    from = best;
  }
  return found;
}

/// The first maneuver after point [point] of routes[route] - the one coming
/// up for a driver there
int maneuverAhead(
    {required List<mt.Route> routes,
    required List<Maneuver> maneuvers,
    required int route,
    required int point}) {
  List<int> places = placesAlong(routes, [for (var m in maneuvers) m.point]);
  int here = flatIndex(routes, route, point);
  int ahead = places.indexWhere((place) => place > here);
  return ahead < 0 ? max(0, maneuvers.length - 1) : ahead;
}
