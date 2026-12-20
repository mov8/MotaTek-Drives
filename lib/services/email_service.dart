import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '/constants.dart';
import '/helpers/log.dart' as developer;
import '/models/email_item.dart';
import '/models/models.dart';
import '/services/markdown_service.dart';

/// The emails written in the Markdown editor: the API's /v1/email_item.

const Duration _wait = Duration(seconds: 30);

Map<String, String> get _headers => {'Authorization': 'Bearer ${Setup().jwt}'};

Map<String, String> get _json =>
    {..._headers, 'Content-Type': 'application/json'};

/// The server's reason, or one of our own
String _reason(http.Response response, String otherwise) {
  try {
    final String msg = '${jsonDecode(response.body)['msg'] ?? ''}';
    if (msg.isNotEmpty) return msg;
  } catch (_) {}
  return otherwise;
}

/// The emails of one kind, newest first - null if they couldn't be fetched
/// (not allowed, or no connection)
Future<List<EmailItem>?> getEmails(EmailKind kind) async {
  try {
    final response = await http
        .get(Uri.parse('$urlEmailItem/get?kind=${kind.value}'),
            headers: _headers)
        .timeout(_wait);
    if (response.statusCode != 200) return null;
    return [
      for (Map item in jsonDecode(response.body))
        EmailItem(
          id: item['id'],
          subject: item['subject'] ?? '',
          markdown: item['markdown'] ?? '',
          style: item['style'] is String && item['style'].isNotEmpty
              ? Map<String, dynamic>.from(jsonDecode(item['style']))
              : {},
          lastSent: DateTime.tryParse(item['last_sent'] ?? ''),
        )
    ];
  } catch (e) {
    developer.log('getEmails: ${e.toString()}', name: 'error');
    return null;
  }
}

/// Saves an email, new or changed, with the pictures just added to it
/// ([pictures]: {file name: its key in the image repository}). Returns what
/// went wrong ('' if nothing did) and the Markdown as the server keeps it.
Future<({String problem, String markdown})> saveEmail(
    Map<String, dynamic> email, Map<String, String> pictures) async {
  try {
    final request = http.MultipartRequest(
        'POST', Uri.parse('$urlEmailItem/publish'))
      ..headers.addAll(_headers)
      ..fields['data'] = jsonEncode(email);
    for (MapEntry<String, String> picture in pictures.entries) {
      request.files.add(http.MultipartFile.fromBytes('files',
          MarkdownService().imageRepository.getBytes(key: picture.value),
          filename: picture.key));
    }
    final response =
        await http.Response.fromStream(await request.send().timeout(_wait));
    if (response.statusCode != 200) {
      return (
        problem: _reason(response, 'Not saved - try again'),
        markdown: ''
      );
    }
    return (
      problem: '',
      markdown: '${jsonDecode(response.body)['markdown'] ?? ''}'
    );
  } catch (e) {
    developer.log('saveEmail: ${e.toString()}', name: 'error');
    return (problem: 'Not saved - check your connection', markdown: '');
  }
}

Future<bool> deleteEmail(String id) async {
  try {
    final response = await http.post(Uri.parse('$urlEmailItem/delete'),
        headers: _headers, body: {'uri': id}).timeout(_wait);
    return response.statusCode == 200;
  } catch (e) {
    developer.log('deleteEmail: ${e.toString()}', name: 'error');
    return false;
  }
}

/// Sends the email to the person writing it - returns what to tell them
Future<String> testEmail(String id) async {
  try {
    final response = await http
        .post(Uri.parse('$urlEmailItem/test'),
            headers: _json, body: jsonEncode({'uri': id}))
        .timeout(_wait);
    return _reason(response, "The test couldn't be sent");
  } catch (e) {
    developer.log('testEmail: ${e.toString()}', name: 'error');
    return "The test couldn't be sent - check your connection";
  }
}

/// How many a general email would go to, or null
Future<int?> emailRecipients() async {
  try {
    final response = await http
        .get(Uri.parse('$urlEmailItem/recipients'), headers: _headers)
        .timeout(_wait);
    if (response.statusCode != 200) return null;
    return jsonDecode(response.body)['count'];
  } catch (e) {
    developer.log('emailRecipients: ${e.toString()}', name: 'error');
    return null;
  }
}

/// Sends a general email, or a group email to [groupId]'s members - returns
/// what to tell the user
Future<String> sendEmail(String id, {String groupId = ''}) async {
  try {
    final response = await http
        .post(Uri.parse('$urlEmailItem/send'),
            headers: _json,
            body: jsonEncode({'uri': id, 'group_id': groupId}))
        .timeout(_wait);
    if (response.statusCode != 200) {
      return _reason(response, "The email couldn't be sent");
    }
    final int sent = jsonDecode(response.body)['sent'] ?? 0;
    return 'Sending to $sent ${sent == 1 ? 'person' : 'people'}';
  } catch (e) {
    developer.log('sendEmail: ${e.toString()}', name: 'error');
    return "The email couldn't be sent - check your connection";
  }
}
