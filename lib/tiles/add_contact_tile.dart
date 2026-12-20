import 'package:flutter/material.dart';
import '/constants.dart';
import '/helpers/edit_helpers.dart';
import '/theme.dart';

/// Adding a contact, by the whole of their email address. (Addresses were
/// suggested as it was typed, which showed anyone other users' addresses.)
class AddContactTile extends StatefulWidget {
  final Function(bool)? onCancel;
  final Function(String)? onAddMember;
  const AddContactTile({super.key, this.onCancel, this.onAddMember});
  @override
  State<AddContactTile> createState() => _AddContactTileState();
}

class _AddContactTileState extends State<AddContactTile> {
  final TextEditingController _email = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  bool get _complete => emailRegex.hasMatch(_email.text.trim());

  void _add() {
    if (_complete) widget.onAddMember?.call(_email.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Email address of Drives user to add',
                style: TextStyle(fontSize: 20)),
            const SizedBox(height: 12),
            TextField(
              controller: _email,
              autofocus: true,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              inputFormatters: [LowerCaseTextFormatter()],
              textInputAction: TextInputAction.done,
              style: formTextStyle,
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _add(),
              decoration: formDecoration(
                'Email address',
                suffixIcon: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (_complete)
                    IconButton(
                      tooltip: 'Add',
                      icon: const Icon(Icons.check_circle_outline, size: 30),
                      onPressed: _add,
                    ),
                  IconButton(
                    tooltip: 'Cancel',
                    icon: const Icon(Icons.cancel_outlined, size: 30),
                    onPressed: () => widget.onCancel?.call(true),
                  ),
                ]),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
