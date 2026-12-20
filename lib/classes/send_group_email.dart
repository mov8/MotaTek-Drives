import 'package:flutter/material.dart';
import '/classes/send_email_dialog.dart';
import '/helpers/email_helpers.dart';
import '/models/models.dart';
import '/models/email_item.dart';
import '/services/email_service.dart';

/// In an open group's tile, for whoever writes the emails: choose a group
/// email and send it to the group's members. Nothing shows until there's a
/// group email to choose.
class SendGroupEmail extends StatefulWidget {
  final Group group;
  final Future<List<EmailItem>?> Function() load;
  const SendGroupEmail({super.key, required this.group, this.load = _load});

  static Future<List<EmailItem>?> _load() => getEmails(EmailKind.group);

  @override
  State<SendGroupEmail> createState() => _SendGroupEmailState();
}

class _SendGroupEmailState extends State<SendGroupEmail> {
  List<EmailItem> _emails = [];
  EmailItem? _chosen;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    widget.load().then((emails) {
      if (mounted && emails != null) setState(() => _emails = emails);
    });
  }

  Future<void> _send() async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    // it goes to the members as the server has them
    if (widget.group.edited) {
      messenger.showSnackBar(const SnackBar(
          content: Text('Save the changes to the group first')));
      return;
    }
    final int count = widget.group.groupMembers().length;
    final bool sure = await confirmSend(context, _chosen!, EmailKind.group,
        '${widget.group.name} ($count ${count == 1 ? 'member' : 'members'})');
    if (!sure || !mounted) return;
    setState(() => _sending = true);
    final String reply =
        await sendEmail(_chosen!.id, groupId: widget.group.id);
    messenger.showSnackBar(SnackBar(content: Text(reply)));
    if (mounted) setState(() => _sending = false);
  }

  @override
  Widget build(BuildContext context) {
    if (_emails.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
      child: Row(children: [
        Expanded(
          child: DropdownButton<EmailItem>(
            isExpanded: true,
            hint: const Text('Group email to send'),
            value: _chosen,
            items: [
              for (EmailItem email in _emails)
                DropdownMenuItem(
                  value: email,
                  child: Text(previewSubject(email.subject, EmailKind.group),
                      overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (email) => setState(() => _chosen = email),
          ),
        ),
        const SizedBox(width: 8),
        FilledButton.icon(
          onPressed: _chosen == null || _sending ? null : _send,
          icon: const Icon(Icons.send_outlined),
          label: const Text('Send'),
        ),
      ]),
    );
  }
}
