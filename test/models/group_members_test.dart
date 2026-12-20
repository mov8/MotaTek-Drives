import 'package:flutter_test/flutter_test.dart';
import 'package:drives/models/other_models.dart';

void main() {
  GroupMember member(String forename, String surname) =>
      GroupMember(forename: forename, surname: surname);

  test('a group lists its members in the order of their names', () {
    Group group = Group(
        id: 'g',
        name: 'MG Club',
        members: [member('zoe', 'Adams'), member('Bob', 'Brown')]);
    group.addMember(member('Alan', 'Zed'));
    expect(group.groupMembers().map((m) => m.forename),
        ['Alan', 'Bob', 'zoe']);
    group.setGroupMembers([member('Mo', 'X'), member('Jo', 'Y')]);
    expect(group.groupMembers().map((m) => m.forename), ['Jo', 'Mo']);
  });
}
