import 'package:flutter/material.dart';
import '/classes/classes.dart' show CurrentTripItem;
import '/constants.dart';
import '/services/services.dart';
import '/theme.dart';

/// The group's ready-made messages as a drop-down, beside the button that
/// talks to everyone (GroupControls): one tap each, and big enough to hit when driving.
class GroupMessageMenu extends StatelessWidget {
  const GroupMessageMenu({super.key});

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      tooltip: 'Send a message to the group',
      position: PopupMenuPosition.under,
      constraints: const BoxConstraints(minWidth: 280),
      // ('' is Write a message)
      onSelected: (message) => message.isEmpty
          ? writeGroupMessage(context)
          : GroupDriveService().sendMessage(message),
      itemBuilder: (context) => [
        for (final String message in contactChoices)
          PopupMenuItem<String>(
            value: message,
            height: 64, // easy to hit while driving
            child: Text(message,
                style:
                    const TextStyle(fontSize: 20, fontWeight: FontWeight.w500)),
          ),
        const PopupMenuDivider(),
        const PopupMenuItem<String>(
          value: '',
          height: 64,
          child: Row(children: [
            Icon(Icons.edit),
            SizedBox(width: 12),
            Text('Write a message',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w500)),
          ]),
        ),
      ],
      // as big as the talk button beside it
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: ShapeDecoration(
          shape: StadiumBorder(
              side: BorderSide(
                  color: Theme.of(context).colorScheme.primary, width: 2)),
        ),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(Icons.chat_bubble_outline, color: DrivesColours.current.ink),
          const SizedBox(width: 8),
          Flexible(
            child: Text('Message',
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    color: DrivesColours.current.ink,
                    fontSize: 18,
                    fontWeight: FontWeight.bold)),
          ),
          Icon(Icons.arrow_drop_down, color: DrivesColours.current.ink),
        ]),
      ),
    );
  }
}

/// A message of their own to the group, with a way out if opened by mistake.
/// Moving (over 5 mph) typing is only safe for a passenger, so it asks first.
Future<void> writeGroupMessage(BuildContext context) async {
  if (CurrentTripItem().tripValues.speed > 5) {
    final bool? passenger = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Are you a passenger?'),
        content: const Text(
            "Please don't type while driving. Use the ready-made messages, "
            'or wait until you have stopped.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text("I'm a passenger")),
        ],
      ),
    );
    if (passenger != true) return;
  }
  if (!context.mounted) return;
  String text = '';
  final String? message = await showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Message to the group'),
      content: SizedBox(
        width: 420,
        child: TextField(
          autofocus: true,
          minLines: 1,
          maxLines: 4,
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.send,
          onChanged: (value) => text = value,
          onSubmitted: (value) => Navigator.pop(context, value),
          decoration: const InputDecoration(border: OutlineInputBorder()),
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel')),
        FilledButton(
            onPressed: () => Navigator.pop(context, text),
            child: const Text('Send')),
      ],
    ),
  );
  if (message != null) GroupDriveService().sendMessage(message);
}
