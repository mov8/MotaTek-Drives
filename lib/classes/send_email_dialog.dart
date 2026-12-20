import 'package:flutter/material.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';
import '/helpers/email_helpers.dart';
import '/models/email_item.dart';
import '/services/email_service.dart';

/// "Last sent 3/12/2026", or that it hasn't been
String lastSentText(EmailItem email) {
  final DateTime? sent = email.lastSent;
  return sent == null
      ? 'Not sent yet'
      : 'Last sent ${sent.day}/${sent.month}/${sent.year}';
}

/// "Send a general email", from the overflow menu: the general emails, each
/// with a button to send it
Future<void> showSendGeneralEmail(BuildContext context) async {
  final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
  List<EmailItem>? emails = await getEmails(EmailKind.general);
  if (!context.mounted) return;
  if (emails == null || emails.isEmpty) {
    messenger.showSnackBar(SnackBar(
        content: Text(emails == null
            ? "The emails couldn't be fetched"
            : 'No general emails yet - write one with Edit / add emails')));
    return;
  }
  await showDialog(
    context: context,
    // over the map on the web, which would otherwise take the clicks
    builder: (context) => PointerInterceptor(
      child: AlertDialog(
        title: const Text('Send a general email'),
        content: SizedBox(
          width: 460,
          child: ListView(
            shrinkWrap: true,
            children: [
              for (EmailItem email in emails)
                ListTile(
                  title: Text(
                      previewSubject(email.subject, EmailKind.general)),
                  subtitle: Text(lastSentText(email)),
                  trailing: FilledButton(
                    onPressed: () => _confirmAndSend(context, email, messenger),
                    child: const Text('Send'),
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close')),
        ],
      ),
    ),
  );
}

/// It goes to everyone, so how many that is is said first
Future<void> _confirmAndSend(BuildContext context, EmailItem email,
    ScaffoldMessengerState messenger) async {
  final int? count = await emailRecipients();
  if (!context.mounted) return;
  final bool sure = await confirmSend(
      context,
      email,
      EmailKind.general,
      count == null
          ? 'everyone'
          : '$count ${count == 1 ? 'person' : 'people'}');
  if (!sure || !context.mounted) return;
  Navigator.pop(context);
  messenger.showSnackBar(SnackBar(content: Text(await sendEmail(email.id))));
}

Future<bool> confirmSend(BuildContext context, EmailItem email, EmailKind kind,
        String who) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => PointerInterceptor(
        child: AlertDialog(
          title: Text('Send to $who?'),
          content: Text(previewSubject(email.subject, kind)),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text("Don't send")),
            TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Send')),
          ],
        ),
      ),
    ) ??
    false;
