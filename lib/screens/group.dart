import 'package:flutter/foundation.dart';
import '/constants.dart';
import 'package:flutter/material.dart';
import '/models/other_models.dart';
import '/tiles/tiles.dart';
import '/services/services.dart';
import '/classes/classes.dart';
import 'package:uuid/uuid.dart';
import '/helpers/log.dart' as developer;
import '/theme.dart';

class GroupForm extends StatefulWidget {
  const GroupForm({super.key, setup});
  @override
  State<GroupForm> createState() => _GroupFormState();
}

class _GroupFormState extends State<GroupForm> {
  late Future<bool> _dataLoaded;
  List<Group> groups = [];
  GroupActions _groupActions = GroupActions.none;

  String groupName = 'Driving Group';
  bool edited = false;

  bool _changed = false;
  // The open group's id. Every change redraws all the tiles, so each is told
  // whether it's the open one - told only that one was, they all opened, each
  // with a box to add a member
  String _openId = '';
  bool get _expanded => _openId.isNotEmpty;
  final List<Group> _dismissed = [];
  final List<Group> _unInvite = [];

  @override
  void initState() {
    super.initState();
    _dataLoaded = dataFromWeb();
  }

  @override
  void dispose() {
    super.dispose();
  }

  Future<bool> dataFromWeb() async {
    groups = await getManagedGroups();
    return true;
  }

  void expansionChanged(String groupId, bool expanded) {
    setState(() {
      _openId = expanded ? groupId : '';
      _groupActions = GroupActions.none;
    });
  }

  /// The one button at the top: a new group - or, with a group open, a new
  /// member of it. None while one's being typed in.
  List<Widget> _addButton() => [
        if (_groupActions == GroupActions.none)
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: FilledButton.tonalIcon(
              onPressed: _expanded ? addMember : addGroup,
              icon: Icon(_expanded ? Icons.person_add : Icons.group_add),
              label: Text(_expanded ? 'Add member' : 'New group'),
            ),
          ),
      ];

  @override
  Widget build(BuildContext context) {
    if (kIsWeb) {
      return ScreensAppBarBottom(
        heading: 'Groups I manage',
        prompt: 'Swipe left to remove ${_expanded ? 'member' : 'group'}',
        updateHeading: 'You have edited details.',
        update: _changed,
        showAction: _changed,
        actionButtons: _addButton(),
        textColor: DrivesColours.current.ink,
        updateMethod: (update) => upLoad(update: update),
        content: FutureBuilder<bool>(
          future: _dataLoaded,
          builder: (BuildContext context, snapshot) {
            if (snapshot.hasError) {
              developer.log(
                  'Error GroupForm().build() Snapshot has error: ${snapshot.error}',
                  name: 'error');
              return const SizedBox(
                width: double.infinity,
                height: double.infinity,
                child: Align(
                  alignment: Alignment.center,
                  child: Text(
                    'No data not found for "Groups I manage"',
                    style: TextStyle(fontSize: 22, color: Colors.white),
                  ),
                ),
              );
            } else if (snapshot.hasData) {
              return portraitView(context: context);
            } else {
              return const SizedBox(
                width: double.infinity,
                height: double.infinity,
                child: Align(
                  alignment: Alignment.center,
                  child: CircularProgressIndicator(),
                ),
              );
            }
          },
        ),
      );
    } else {
      return Scaffold(
        backgroundColor: Colors.blue,
        appBar: ScreensAppBar(
          heading: 'Drives group management',
          prompt: 'Swipe left to remove ${_expanded ? 'member' : 'group'}',
          updateHeading: 'You have edited details.',
          updateSubHeading: 'Save or Ignore changes',
          update: _changed,
          showAction: _changed,
          actionButtons: _addButton(),
          updateMethod: (update) => upLoad(update: update),
        ),
        body: FutureBuilder<bool>(
          future: _dataLoaded,
          builder: (BuildContext context, snapshot) {
            if (snapshot.hasError) {
              debugPrint('Snapshot has error: ${snapshot.error}');
            } else if (snapshot.hasData) {
              return portraitView(context: context);
            } else {
              return const SizedBox(
                width: double.infinity,
                height: double.infinity,
                child: Align(
                  alignment: Alignment.center,
                  child: CircularProgressIndicator(),
                ),
              );
            }
            throw ('Error - FutureBuilder group.dart');
          },
        ),
      );
    }
  }

  Widget portraitView({required BuildContext context}) {
    return SingleChildScrollView(
      child: Column(
        children: [
          for (int idx = 0; idx < groups.length; idx++) ...[
            Dismissible(
              key: UniqueKey(), // UniqueKey is essential for dismissible
              direction: DismissDirection.endToStart,
              onDismissed: (direction) {
                if (direction == DismissDirection.endToStart) {
                  _dismissed.add(Group(id: groups[idx].id, name: ''));
                  _changed = true;
                  setState(() => groups.removeAt(idx));
                }
              },
              child: GroupTile(
                group: groups[idx],
                controller: GroupTileController(),
                actions: groups[idx].id == _openId
                    ? _groupActions
                    : GroupActions.none,
                index: 0,
                onRename: editGroup,
                onEdit: (idx, update) {
                  if (update) {
                    _groupActions = GroupActions.none;
                    updateGroups(
                        groups: [groups[idx]], action: GroupAction.update);
                    groups[idx].edited = false;

                    _changed = true;
                  } else {
                    groups[idx].edited = true;
                    _changed = true;
                  }
                  setState(() => _groupActions = GroupActions.none);
                },
                onExpand: (_, value, __) =>
                    expansionChanged(groups[idx].id, value),
                onDelete: (email) {
                  if (email.isNotEmpty) {
                    _unInvite.add(Group(id: groups[idx].id, name: email));
                    setState(() => _changed = true);
                  } else {
                    // a new group that was cancelled
                    setState(() {
                      groups.removeLast();
                      _openId = '';
                      _groupActions = GroupActions.none;
                    });
                  }
                },
                onCancel: (_) =>
                    setState(() => _groupActions = GroupActions.none),
                onAdd: (value) => setState(() => _changed = true),
                expanded: groups[idx].id == _openId,
              ),
            ),
          ],
          SizedBox(height: 30),
        ],
      ),
    );
  }

  void addGroup() {
    setState(
      () {
        _openId = Uuid().v7().toString().replaceAll('-', '');
        groups.add(Group(id: _openId, name: ''));
        _groupActions = GroupActions.addGroup;
      },
    );
  }

  void editGroup() {
    setState(() => _groupActions = GroupActions.editName);
  }

  void addMember() {
    setState(() => _groupActions = GroupActions.addMember);
  }

  bool hasChanged() {
    bool changed = false;
    if (_dismissed.isNotEmpty || _unInvite.isNotEmpty || _changed) {
      return true;
    }
    for (int i = 0; i < groups.length; i++) {
      if (groups[i].edited || groups[i].userId.isEmpty) {
        changed = true;
        break;
      }
    }
    _changed = changed;
    return changed;
  }

  Future<void> upLoad({bool update = false}) async {
    ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    if (update) {
      if (_dismissed.isNotEmpty) {
        updateGroups(groups: _dismissed, action: GroupAction.delete);
      }
      if (_changed) {
        // those added since the group was last saved are emailed and
        // messaged an invitation by the API
        List<GroupMember> invited = [
          for (Group group in groups)
            ...group.groupMembers().where((member) => member.toInvite)
        ];
        Map<String, dynamic> saved =
            await updateGroups(groups: groups, action: GroupAction.update);
        if (invited.isNotEmpty && saved['msg'] == 'OK') {
          for (GroupMember member in invited) {
            member.toInvite = false;
          }
          messenger.showSnackBar(SnackBar(
              content: Text(invited.length == 1
                  ? 'Invitation sent to ${invited.first.forename} '
                      '${invited.first.surname}'.trim()
                  : 'Invitations sent to ${invited.length} people')));
        }
      }
      if (_unInvite.isNotEmpty) {
        updateGroups(groups: _unInvite, action: GroupAction.uninvite);
      }
    }
    if (mounted) setState(() => _changed = false);
  }
}
