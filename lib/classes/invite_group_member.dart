import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '/models/other_models.dart';
import '/constants.dart';
import '/services/services.dart';
import '/helpers/edit_helpers.dart';
import '/theme.dart';
import '/helpers/log.dart' as developer;

/// InviteMember invites someone to a group. A group's members are Drives
/// users, so there are 2 options:
///   The invitee is already registered
///     InviteMember adds them to the Group, to be sent to the API when the
///     group is saved - the API then emails them an invitation to the group
///     and leaves them a message in Drives as a record of it
///   The invitee has no account yet
///     InviteMember emails them an invitation to register and join the group

class InviteMember extends StatefulWidget {
  final Function(GroupMember?)? onInvite;
  final Function(bool)? onCancel;
  final Function(bool)? onAddMemer;
  final Group group;
  final bool addMember;
  const InviteMember(
      {super.key,
      required this.group,
      this.onInvite,
      this.onCancel,
      this.onAddMemer,
      this.addMember = false});
  @override
  State<InviteMember> createState() => _InviteMemberState();
}

class _InviteMemberState extends State<InviteMember> {
  final TextEditingController _email = TextEditingController();
  final TextEditingController _forename = TextEditingController();
  final TextEditingController _surname = TextEditingController();
  GroupMember newMember = GroupMember(forename: '', surname: '');
  bool _isNew = false; // no account: their name, then an emailed invitation
  bool _busy = false;

  @override
  void dispose() {
    _email.dispose();
    _forename.dispose();
    _surname.dispose();
    super.dispose();
  }

  bool get _ready =>
      !_busy &&
      emailRegex.hasMatch(_email.text.trim()) &&
      (!_isNew ||
          (_forename.text.trim().isNotEmpty &&
              _surname.text.trim().isNotEmpty));

  /// The tick: a Drives user is added to the group. Anyone else is asked
  /// their name, and the tick then emails them an invitation.
  Future<void> invite() async {
    if (!_ready) return;
    String email = _email.text.trim();
    setState(() => _busy = true);
    // (taken now - adding them rebuilds the tile, and this widget with it)
    ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    void say(String message) =>
        messenger.showSnackBar(SnackBar(content: Text(message)));
    String problem = '';
    if (_isNew) {
      newMember
        ..email = email
        ..forename = _forename.text.trim()
        ..surname = _surname.text.trim();
      if (await sendInvitation()) {
        say('Invitation emailed to $email - save the group to keep it.');
        widget.onInvite?.call(newMember);
      } else {
        problem = "The invitation couldn't be sent - please try again.";
      }
    } else {
      var known = await checkEmail(email: email);
      if (known == null) {
        problem = "Drives can't be reached - check your connection.";
      } else if (known.registered) {
        GroupMember member = await getUserByEmail(email);
        if (member.userId.isEmpty) {
          problem = "Couldn't fetch their details - please try again.";
        } else {
          say('${member.forename} ${member.surname} will be invited by email '
              'and message when you save the group.'.trim());
          widget.onInvite?.call(member);
        }
      } else {
        _isNew = true;
      }
    }
    if (problem.isNotEmpty) say(problem);
    if (mounted) setState(() => _busy = false);
  }

  void cancelInvite() => widget.onCancel?.call(true);

  Widget _buttons() => Row(mainAxisSize: MainAxisSize.min, children: [
        if (_ready)
          IconButton(
            tooltip: 'Invite',
            icon: const Icon(Icons.check_circle_outline, size: 30),
            onPressed: invite,
          ),
        IconButton(
          tooltip: 'Cancel',
          icon: const Icon(Icons.cancel_outlined,
              size: 30, color: Colors.redAccent),
          onPressed: cancelInvite,
        ),
      ]);

  Widget _name(TextEditingController controller, String label,
          {required bool last}) =>
      TextField(
        controller: controller,
        autofocus: !last,
        keyboardType: TextInputType.name,
        textCapitalization: TextCapitalization.words,
        textInputAction: last ? TextInputAction.done : TextInputAction.next,
        style: formTextStyle,
        onChanged: (_) => setState(() {}),
        onSubmitted: (_) => last ? invite() : null,
        decoration: formDecoration(label),
      );

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Email address of person to invite',
                style: TextStyle(fontSize: 18)),
            const SizedBox(height: 12),
            TextField(
              controller: _email,
              autofocus: true,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              inputFormatters: [LowerCaseTextFormatter()],
              textInputAction: TextInputAction.done,
              style: formTextStyle,
              // another address: look it up afresh
              onChanged: (_) => setState(() => _isNew = false),
              onSubmitted: (_) => invite(),
              decoration:
                  formDecoration('Email address', suffixIcon: _buttons()),
            ),
            if (_isNew) ...[
              const SizedBox(height: 12),
              const Text(
                  "They aren't a Drives user yet. Add their name and tap the "
                  'tick to email them an invitation.',
                  style: TextStyle(fontSize: 16)),
              const SizedBox(height: 12),
              _name(_forename, 'Forename', last: false),
              const SizedBox(height: 12),
              _name(_surname, 'Surname', last: true),
            ],
          ],
        ),
      ),
    );
  }

  Future<bool> sendInvitation() async {
    bool sent = false;
    newMember.phone =
        'Invited ${DateFormat("dd/MM/yy").format(DateTime.now())}';
    Map<String, dynamic> inviteeData = {
      "group_id": widget.group.id,
      "group_name": widget.group.name,
      "forename": newMember.forename,
      "surname": newMember.surname,
      "email": newMember.email,
      "phone": newMember.phone,
    };
    try {
      sent = await putIntroduced(inviteeData);
    } catch (e) {
      developer.log('sendInvitation(): ${e.toString()}', name: 'error');
    }
    return sent;
  }
}
