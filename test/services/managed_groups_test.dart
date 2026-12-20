// Saving a group replaces its members with the ones sent, by user id - so a
// group loaded and saved again has to send back the ids it came with.

import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:drives/services/web_helper.dart';

void main() {
  test('the members already in a group are still in it when it is saved',
      () async {
    // as /v1/group/managed answers: registered members have their user id,
    // someone invited who hasn't registered has none
    final String reply = jsonEncode([
      {
        'id': 'group1',
        'name': 'Boston Classics',
        'user_id': 'owner1',
        'members': [
          {
            'id': 'user1',
            'forename': 'Mo',
            'surname': 'Member',
            'phone': '',
            'email': 'mo@example.com'
          },
          {
            'id': '',
            'forename': 'Nia',
            'surname': 'New',
            'phone': 'Invited 30/11/26',
            'email': 'new@example.com'
          },
        ]
      }
    ]);

    final groups = await http.runWithClient(getManagedGroups,
        () => MockClient((_) async => http.Response(reply, 200)));

    final List sent = groups.single.toMap()['members'];
    expect(sent.map((member) => member['user_id']), ['user1', '']);
  });
}
