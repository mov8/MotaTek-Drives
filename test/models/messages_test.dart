// Tests for reading the API's conversations and messages.
//
// Run with:   flutter test test/models/messages_test.dart

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:drives/classes/classes.dart';
import 'package:drives/models/other_models.dart';

void main() {
  group('MailItem.fromMap (message/all_messages)', () {
    test('a person: the counts are strings, and the email is kept', () {
      // Without the email a reply had no one to go to
      MailItem item = MailItem.fromMap({
        'id': 'u1',
        'group': 0,
        'name': 'Ada Admin',
        'email': 'ada@example.com',
        'sent': '1',
        'received': '3',
        'read': '1',
      });
      expect(item.isGroup, isFalse);
      expect(item.email, 'ada@example.com');
      expect(item.received, 3);
      expect(item.unreadMessages, 2);
    });

    test('a group', () {
      MailItem item = MailItem.fromMap({
        'id': 'g1',
        'group': 1,
        'name': 'MG Club',
        'email': '',
        'sent': '0',
        'received': '0',
        'read': '0',
      });
      expect(item.isGroup, isTrue);
      expect(item.id, 'g1');
      expect(item.unreadMessages, 0);
    });
  });

  group('Message.fromMap (a conversation)', () {
    test("the server's time is shown as the phone's own", () {
      Message message = Message.fromMap({
        'id': 'm1',
        'message': 'Meet at 9',
        'sent': 1,
        'is_read': 1,
        'received': 'Sat, 28 Nov 2026 14:43:58 GMT',
      });
      String local = DateFormat('dd MMM yy HH:mm')
          .format(DateTime.utc(2026, 11, 28, 14, 43, 58).toLocal());
      expect(message.dated, local);
      expect(message.sent, isTrue);
      expect(message.read, isTrue);
    });

    test('a time in some other form is left as it is', () {
      expect(Message.fromMap({'received': 'yesterday'}).dated, 'yesterday');
    });
  });
}
