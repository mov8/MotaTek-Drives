import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '/models/other_models.dart';
import '/theme.dart';

/// A conversation, laid out much as WhatsApp and Signal lay theirs out: the
/// messages, newest last, with the box to write the next one always ready
/// underneath. It fills the height it's given.
class MessageThread extends StatelessWidget {
  /// Oldest first
  final List<Message> messages;

  /// Who it's with - a person's name, or the group's
  final String name;
  final bool isGroup;

  /// What's being written - held by the page, so it survives a reload
  final TextEditingController controller;
  final bool sending;
  final VoidCallback onSend;

  /// A new conversation: there's nothing to read, so the keyboard comes up
  final bool autofocus;

  /// A short conversation starts at the top, as on the web, where a tall
  /// window left a large gap above it. Otherwise it sits just above the box,
  /// as on a phone. Either way a long one shows the newest message.
  final bool fromTop;

  const MessageThread(
      {super.key,
      required this.messages,
      required this.name,
      required this.controller,
      required this.onSend,
      this.isGroup = false,
      this.sending = false,
      this.autofocus = false,
      this.fromTop = kIsWeb});

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Expanded(
        child: LayoutBuilder(
          builder: (context, space) => Align(
            alignment: Alignment.topCenter,
            // reverse: it starts at, and stays at, the newest message
            child: ListView.builder(
              reverse: true,
              shrinkWrap: fromTop, // only as tall as what's in it
              padding: const EdgeInsets.symmetric(vertical: tileGap / 2),
              itemCount: messages.length,
              itemBuilder: (context, index) => _bubble(
                  messages[messages.length - 1 - index],
                  (space.maxWidth - 2 * tileGap) * _bubbleShare),
            ),
          ),
        ),
      ),
      _composer(),
    ]);
  }

  /// How much of the width a message takes - the space left beside it shows
  /// whether it was received (on the left) or sent (on the right)
  static const double _bubbleShare = 0.85;

  Widget _bubble(Message message, double width) {
    bool mine = message.sent;
    Color ink = mine ? Colors.white : Colors.black;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: SizedBox(
        // (its margin's included)
        width: width + 2 * tileGap,
        child: Card(
          color: mine ? Colors.blue.shade800 : Colors.white,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (isGroup && !mine)
                  Text(message.sender,
                      style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: DrivesColours.current.ink)),
                // all of it - a long one used to be cut to its first line
                Text(message.message,
                    style: TextStyle(fontSize: 18, color: ink)),
                const SizedBox(height: 2),
                Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                  Text(message.dated,
                      style: TextStyle(
                          fontSize: 12, color: ink.withValues(alpha: 0.75))),
                  // To one person: one tick sent, two read
                  if (mine && !isGroup) ...[
                    const SizedBox(width: 4),
                    Icon(message.read ? Icons.done_all : Icons.done,
                        size: 16, color: ink.withValues(alpha: 0.75)),
                  ],
                ]),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _composer() {
    Widget box = TextField(
      controller: controller,
      autofocus: autofocus,
      minLines: 1,
      maxLines: 5,
      keyboardType: TextInputType.multiline,
      textCapitalization: TextCapitalization.sentences,
      textInputAction: TextInputAction.newline,
      style: formTextStyle,
      decoration: formDecoration('Message to $name'),
    );
    // On a computer Enter sends, and Shift+Enter starts a new line
    if (kIsWeb) {
      box = CallbackShortcuts(
        bindings: {const SingleActivator(LogicalKeyboardKey.enter): onSend},
        child: box,
      );
    }
    return Card(
      margin: const EdgeInsets.fromLTRB(tileGap, tileGap / 2, tileGap, tileGap),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 10, 4, 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(child: box),
          const SizedBox(width: 4),
          sending
              ? const Padding(
                  padding: EdgeInsets.all(14),
                  child: SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(strokeWidth: 3)),
                )
              : IconButton(
                  tooltip: 'Send',
                  iconSize: 32,
                  color: DrivesColours.current.brand,
                  icon: const Icon(Icons.send),
                  onPressed: onSend,
                ),
        ]),
      ),
    );
  }
}
