import 'package:drives/classes/classes.dart';
import 'package:drives/models/models.dart';
import 'package:drives/tiles/group_drive_invitation_tile.dart';
import 'package:flutter/material.dart' hide Route;
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('opened, an invitation shows the trip and can be joined',
      (tester) async {
    int joined = 0;
    List<int> answers = [];
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
                child: GroupDriveInvitationTile(
      eventInvitation: EventInvitation(driveId: 'd', name: 'Fens loop'),
      fetchTrip: (_) async => MyTripItem(
          title: 'Fens loop', subTitle: 'Quiet lanes', body: 'Out and back.')
        ..routes = [Route(waypoints: [])],
      onJoin: () => joined++,
      onDownload: () {},
      onRespond: answers.add,
    )))));
    expect(find.text('Join drive'), findsNothing);

    await tester.tap(find.text('Fens loop'));
    await tester.pumpAndSettle();

    expect(find.text('Quiet lanes'), findsOneWidget);
    expect(find.text('Out and back.'), findsOneWidget);
    await tester.ensureVisible(find.text('Join drive'));
    await tester.tap(find.text('Join drive'));
    await tester.tap(find.text('Decline'));
    expect(joined, 1);
    expect(answers, [1]);
  });
}
