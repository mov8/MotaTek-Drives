import 'package:drives/models/models.dart';
import 'package:drives/screens/invitations.dart';
import 'package:flutter/material.dart' hide Route;
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('swiping an invitation right accepts it, and its icon says so',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final List<EventInvitation> invitations = [
      EventInvitation(id: 'a', driveId: 'd1', name: 'Fens loop'),
      EventInvitation(id: 'b', driveId: 'd2', name: 'Wash run'),
    ];
    await tester.pumpWidget(MaterialApp(
        home: InvitationsScreen(load: ({int state = 0}) async => invitations)));
    await tester.pumpAndSettle();
    expect(find.text('undecided'), findsNWidgets(2));

    await tester.drag(find.text('Wash run'), const Offset(500, 0));
    await tester.pumpAndSettle();

    expect(find.text('accepted'), findsOneWidget);
    expect(find.text('undecided'), findsOneWidget);
    expect(find.text('Wash run'), findsOneWidget); // not dismissed

    // and a second one, in turn
    await tester.drag(find.text('Fens loop'), const Offset(500, 0));
    await tester.pumpAndSettle();
    expect(find.text('accepted'), findsNWidgets(2));
  });

  testWidgets('a quick swipe, or one on an opened tile, accepts too',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final List<EventInvitation> invitations = [
      EventInvitation(id: 'a', driveId: 'd1', name: 'Fens loop'),
      EventInvitation(id: 'b', driveId: 'd2', name: 'Wash run'),
    ];
    await tester.pumpWidget(MaterialApp(
        home: InvitationsScreen(load: ({int state = 0}) async => invitations)));
    await tester.pumpAndSettle();

    await tester.fling(find.text('Wash run'), const Offset(500, 0), 1500);
    await tester.pumpAndSettle();
    expect(find.text('accepted'), findsOneWidget);

    await tester.tap(find.text('Fens loop'));
    await tester.pumpAndSettle();
    await tester.fling(find.text('Fens loop'), const Offset(500, 0), 1500);
    await tester.pumpAndSettle();
    expect(find.text('accepted'), findsNWidgets(2));
  });
}
