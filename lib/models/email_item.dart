// Emails written in the Markdown editor (the API's /v1/email_item).

/// Who an email is for, and so what can be filled in for each of them. A
/// field is written {{name}} in the Markdown; the server fills it in as each
/// email is sent. (The API's list is api/email_html.py.)
enum EmailKind {
  general('general', 'General email', {
    'current_date': 'Current date',
    'user_name': 'First name',
  }),
  group('group', 'Group email', {
    'current_date': 'Current date',
    'member_name': 'First name',
    'group_name': 'Group name',
  }),
  drive('drive', 'Group drive email', {
    'current_date': 'Current date',
    'member_name': 'First name',
    'group_name': 'Group name',
    'group_drive_name': 'Group drive name',
    'group_drive_date': 'Group drive date',
  });

  const EmailKind(this.value, this.title, this.fields);

  /// As the API knows it
  final String value;
  final String title;

  /// {name in the Markdown: what it's called}
  final Map<String, String> fields;

  /// MarkdownForm's dataType for this kind of email
  String get dataType => 'email_$value';

  static EmailKind? ofDataType(String dataType) {
    for (EmailKind kind in values) {
      if (kind.dataType == dataType) return kind;
    }
    return null;
  }
}

class EmailItem {
  final String id;
  final String subject;
  final String markdown;
  final Map<String, dynamic> style;
  final DateTime? lastSent;

  const EmailItem(
      {required this.id,
      required this.subject,
      this.markdown = '',
      this.style = const {},
      this.lastSent});
}
