// The panel at the top while a trip is followed: noticing the driver has left
// the route, offering the way back, and noticing they're on it again. The
// trip runs due east, with points on its line a long way apart, as on a
// straight road. 0.0144 of longitude, or 0.009 of latitude, is about 1 km.

import 'dart:math';

import 'package:flutter/material.dart' hide Route;
import 'package:flutter_test/flutter_test.dart';
import 'package:drives/classes/classes.dart';
import 'package:drives/constants.dart';
import 'package:drives/models/other_models.dart';
import 'package:drives/tiles/directions_tile.dart';

const double lat = 51.4;

Point at(double east, [double north = 0]) =>
    Point(-0.6 + east * 0.0144, lat + north * 0.009);

Maneuver turn(Point point, String type) => Maneuver(
    roadFrom: 'High Street',
    roadTo: 'High Street',
    exit: 0,
    bearingBefore: 90,
    bearingAfter: 90,
    point: point,
    modifier: 'straight',
    type: type,
    distance: 500);

void main() {
  late CurrentTripItem trip;
  late DirectionTileController controller;
  List<(int, int)> asked = [];

  setUp(() {
    DirectionTile.silent = true;
    asked = [];
    CurrentTripItem.reset();
    trip = CurrentTripItem();
    trip.tripState = TripState.following;
    trip.routes = [
      Route(lines: [
        for (int i = 0; i <= 8; i++) [at(i * 1.0).x as double, lat]
      ])
    ];
    trip.maneuvers = [
      turn(at(0), 'depart'),
      for (int i = 1; i < 16; i++) turn(at(i / 2), 'new name'),
      turn(at(8), 'arrive'),
    ];
    controller = DirectionTileController();
  });

  Future<void> show(WidgetTester tester) => tester.pumpWidget(MaterialApp(
      home: Scaffold(
          body: DirectionTile(
              controller: controller,
              onTap: (route, point) => asked.add((route, point))))));

  /// Drives in a straight line, a fix every 100 m
  Future<void> drive(WidgetTester tester, double fromEast, double fromNorth,
      double toEast, double toNorth) async {
    double length =
        sqrt(pow(toEast - fromEast, 2) + pow(toNorth - fromNorth, 2));
    int steps = (length * 10).round();
    for (int s = 0; s <= steps; s++) {
      trip.tripValues.position = at(fromEast + (toEast - fromEast) * s / steps,
          fromNorth + (toNorth - fromNorth) * s / steps);
      controller.updatePosition();
      await tester.pump();
    }
  }

  final Finder left = find.textContaining('you have left the route');
  final Finder offer = find.text('tap here to re-route');

  testWidgets('on a long straight road, nothing says the route has been left',
      (tester) async {
    await show(tester);
    await drive(tester, 0, 0, 3.5, 0);

    expect(left, findsNothing);
    expect(offer, findsNothing);
  });

  testWidgets('over 1 km away, the way back is offered', (tester) async {
    await show(tester);
    await drive(tester, 0, 0, 2.5, 0);
    await drive(tester, 2.5, 0.1, 2.5, 0.6);
    expect(left, findsOneWidget);

    await drive(tester, 2.5, 0.7, 2.5, 1.3);
    expect(offer, findsOneWidget);

    await tester.tap(offer);
    await tester.pump();
    // left on the stretch between the 2 km and 3 km points
    expect(asked, [(0, 2)]);
  });

  testWidgets('back on the route, the warning goes', (tester) async {
    await show(tester);
    await drive(tester, 0, 0, 2.5, 0);
    await drive(tester, 2.5, 0.1, 2.5, 1.3);
    // back down, further along
    await drive(tester, 3.5, 1.2, 3.5, 0);
    await drive(tester, 3.6, 0, 4.2, 0);

    expect(left, findsNothing);
    expect(offer, findsNothing);
  });

  testWidgets('turning round to where it was left clears it too',
      (tester) async {
    await show(tester);
    await drive(tester, 0, 0, 2.5, 0);
    await drive(tester, 2.5, 0.1, 2.5, 0.5);
    await drive(tester, 2.5, 0.4, 2.5, 0);
    await drive(tester, 2.6, 0, 3.0, 0);

    expect(left, findsNothing);
  });
}
