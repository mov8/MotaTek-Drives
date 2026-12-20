import 'package:flutter/material.dart';
import '/models/other_models.dart';
import '/services/services.dart';
import '/classes/classes.dart';
import '/tiles/tiles.dart';

class MessagesSummaryForm extends StatefulWidget {
  final List<MailItem> mailItems;
  final Function(int) onTap;
  final Function() onNewContact;
  bool addContact = false;
  // Web: the conversation showing to the right of the SideDrawer
  final int selected;
  MessagesSummaryForm(
      {super.key,
      required this.mailItems,
      required this.onTap,
      required this.onNewContact,
      this.addContact = false,
      this.selected = -1});
  @override
  State<MessagesSummaryForm> createState() => _MessagesSummaryFormState();
}

class _MessagesSummaryFormState extends State<MessagesSummaryForm> {
  @override
  Widget build(BuildContext context) {
    return Column(children: [
      if (widget.addContact) ...[
        AddContactTile(
          onAddMember: (email) => newContact(add: true, email: email),
          onCancel: (_) => newContact(add: false, email: ''),
        )
      ],
      for (int index = 0; index < widget.mailItems.length; index++) ...[
        InkWell(
          onTap: () => widget.onTap(index),
          child: Card(
            color: index == widget.selected ? Colors.blue.shade100 : null,
            child: ListTile(
              key: Key('$index'),
              leading: Badge.count(
                backgroundColor: const Color.fromRGBO(158, 14, 4, 1),
                textColor: Colors.white,
                isLabelVisible: widget.mailItems[index].unreadMessages > 0,
                count: widget.mailItems[index].unreadMessages,
                child: Icon(
                    widget.mailItems[index].isGroup
                        ? Icons.group
                        : Icons.messenger_outlined,
                    size: 30),
              ),

              title: Text(
                '${widget.mailItems[index].name} ',
                style:
                    const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Column(
                children: [
                  if (widget.mailItems[index].sent == 0 &&
                      widget.mailItems[index].received == 0)
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: Text('Tap to write a message',
                          style: TextStyle(fontSize: 16)),
                    )
                  else
                    Row(
                      children: [
                        Expanded(
                          flex: 1,
                          child: Text(
                            'messages received: ${widget.mailItems[index].received}  - sent: ${widget.mailItems[index].sent}',
                            style: const TextStyle(fontSize: 14),
                          ),
                        )
                      ],
                    ),
                  if (widget.mailItems[index].unreadMessages > 0)
                    Row(
                      children: [
                        Expanded(
                          flex: 1,
                          child: Text(
                            'unread messages: ${widget.mailItems[index].unreadMessages}',
                            style: const TextStyle(fontSize: 18),
                          ),
                        ),
                      ],
                    ),
                ],
              ),

              ///title: Text(_mailItems[index].name))),
            ),
          ),
        ),
      ],
    ]);
  }

  /// A contact added goes straight to the conversation, ready to write
  Future<void> newContact({required bool add, required String email}) async {
    if (!add) {
      widget.onNewContact();
      return;
    }
    email = email.trim().toLowerCase();
    int index = widget.mailItems.indexWhere(
        (item) => !item.isGroup && item.email.toLowerCase() == email);
    if (index < 0) {
      var known = await checkEmail(email: email);
      GroupMember? contact;
      if (known?.registered ?? false) contact = await getUserByEmail(email);
      if (!mounted) return;
      String problem = known == null
          ? "Drives can't be reached - check your connection."
          : contact == null || contact.userId.isEmpty
              ? 'No Drives user has that email address - check it.'
              : email == Setup().user.email.toLowerCase()
                  ? "That's your own email address."
                  : '';
      if (problem.isNotEmpty) {
        // (a tile for "Not Registered" was added, and its messages lost)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(problem)));
        return;
      }
      widget.mailItems.add(MailItem(
          id: contact!.userId,
          name: '${contact.forename} ${contact.surname}',
          email: email));
      index = widget.mailItems.length - 1;
    }
    widget.onNewContact();
    widget.onTap(index);
  }

  dismissAction({required int index, required int action}) {}
}
