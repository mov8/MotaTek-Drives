// A group drive's list of cars: only the leader has the track boxes.

import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:drives/models/other_models.dart';
import 'package:drives/services/group_drive_service.dart';
import 'package:drives/tiles/follower_tile.dart';

void main() {
  tearDown(() => GroupDriveService().leading = false);

  Future<Follower> show(WidgetTester tester, {required bool leading}) async {
    GroupDriveService().leading = leading;
    final Follower follower = Follower(
        forename: 'Mo',
        surname: 'Member',
        email: 'mo@example.com',
        iconColour: 3,
        position: [0, 0]);
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: FollowerTile(
                index: 0,
                follower: follower,
                onIconClick: (_) async {},
                onLongPress: (_) {},
                distance: 0,
                currentPosition: const Point(0, 0)))));
    return follower;
  }

  testWidgets('the leader chooses who is tracked', (tester) async {
    final Follower follower = await show(tester, leading: true);
    await tester.tap(find.byType(Checkbox));
    await tester.pump();

    expect(follower.track, false);
  });

  testWidgets('a member has no track box', (tester) async {
    await show(tester, leading: false);

    expect(find.byType(Checkbox), findsNothing);
    expect(find.text('track'), findsNothing);
    expect(find.text('Mo Member'), findsOneWidget);
  });
}
