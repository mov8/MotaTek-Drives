// "Groups I manage": adding a member and a group are buttons on the page, not
// just entries in the top menu.

import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:drives/classes/classes.dart';
import 'package:drives/screens/group.dart';

void main() {
  Map<String, dynamic> group(String id, String name) =>
      {'id': id, 'name': name, 'user_id': 'owner1', 'members': []};

  Future<void> show(WidgetTester tester) async {
    final String reply = jsonEncode(
        [group('group1', 'Boston Classics'), group('group2', 'MG Club')]);
    await http.runWithClient(() async {
      await tester.pumpWidget(const MaterialApp(home: GroupForm()));
      await tester.pumpAndSettle();
    }, () => MockClient((_) async => http.Response(reply, 200)));
  }

  testWidgets('an opened group has an Add member button', (tester) async {
    await show(tester);
    expect(find.text('Add member'), findsNothing);

    await tester.tap(find.text('Boston Classics'));
    await tester.pumpAndSettle();
    // only the group that was opened is open
    expect(find.text('Add member'), findsOneWidget);

    await tester.tap(find.text('Add member'));
    await tester.pumpAndSettle();
    expect(find.byType(InviteMember), findsOneWidget);
    expect(find.text('Add member'), findsNothing);
  });

  testWidgets('a new group can be named, then given members', (tester) async {
    await show(tester);
    await tester.tap(find.text('New group'));
    await tester.pumpAndSettle();
    // one at a time
    expect(find.text('New group'), findsNothing);

    await tester.enterText(find.byType(TextFormField), 'Sunday Drivers');
    await tester.pump();
    await tester.tap(find.byTooltip('Keep this name'));
    await tester.pumpAndSettle();

    expect(find.text('Sunday Drivers'), findsOneWidget);
    expect(find.text('Add member'), findsOneWidget);
    expect(find.byIcon(Icons.check), findsOneWidget); // save
  });
}
