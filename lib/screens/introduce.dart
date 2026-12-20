import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '/helpers/edit_helpers.dart';
import '/services/web_helper.dart';
import '/constants.dart';
import '/classes/classes.dart';
import '/theme.dart';

/// Invite a new user: someone not yet using Drives is emailed how to get it
class IntroduceForm extends StatefulWidget {
  const IntroduceForm({super.key, setup});

  @override
  State<IntroduceForm> createState() => _IntroduceFormState();
}

class _IntroduceFormState extends State<IntroduceForm> {
  final FocusNode _first = FocusNode();
  final TextEditingController _forename = TextEditingController();
  final TextEditingController _surname = TextEditingController();
  final TextEditingController _email = TextEditingController();
  final TextEditingController _phone = TextEditingController();
  bool _sending = false;

  // what happened to the last invitation
  String _result = '';
  bool _failed = false;

  @override
  void dispose() {
    _first.dispose();
    _forename.dispose();
    _surname.dispose();
    _email.dispose();
    _phone.dispose();
    super.dispose();
  }

  bool get _forenameOk => _forename.text.trim().isNotEmpty;
  bool get _surnameOk => _surname.text.trim().isNotEmpty;
  bool get _emailOk => emailRegex.hasMatch(_email.text.trim());
  bool get _phoneOk => _phone.text.trim().length > 9;
  bool get _ready => _forenameOk && _surnameOk && _emailOk && _phoneOk;

  Future<void> _invite() async {
    if (!_ready || _sending) return;
    final String email = _email.text.trim();
    setState(() {
      _sending = true;
      _result = '';
    });
    bool sent = false;
    try {
      sent = await inviteWebUser(
              body: jsonEncode({
            'forename': _forename.text.trim(),
            'surname': _surname.text.trim(),
            'email': email,
            'phone': _phone.text.trim(),
          })) ==
          200;
    } catch (e) {
      debugPrint('Invitation: ${e.toString()}');
    }
    if (!mounted) return;
    setState(() {
      _sending = false;
      _failed = !sent;
      _result = sent
          ? 'Invitation emailed to $email.'
          : "The invitation couldn't be sent - please try again.";
      if (sent) {
        _forename.clear();
        _surname.clear();
        _email.clear();
        _phone.clear();
        _first.requestFocus();
      }
    });
  }

  Widget _field(TextEditingController controller, String label, bool ok,
          {TextInputType keyboard = TextInputType.name,
          FocusNode? focus,
          bool last = false}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: TextField(
          controller: controller,
          focusNode: focus,
          autofocus: focus != null,
          style: formTextStyle,
          keyboardType: keyboard,
          textCapitalization: keyboard == TextInputType.name
              ? TextCapitalization.words
              : TextCapitalization.none,
          autocorrect: false,
          inputFormatters: keyboard == TextInputType.emailAddress
              ? [LowerCaseTextFormatter()]
              : null,
          textInputAction: last ? TextInputAction.done : TextInputAction.next,
          onChanged: (_) => setState(() => _result = ''),
          onSubmitted: (_) => last ? _invite() : null,
          decoration: formDecoration(label,
              suffixIcon:
                  Icon(ok ? Icons.check_circle_outline : Icons.star_outline)),
        ),
      );

  Widget _form() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('They are emailed how to get Drives. Fill in all four boxes.',
              style: TextStyle(fontSize: 18, color: DrivesColours.current.ink)),
          const SizedBox(height: 16),
          _field(_forename, 'Forename', _forenameOk, focus: _first),
          _field(_surname, 'Surname', _surnameOk),
          _field(_email, 'Email address', _emailOk,
              keyboard: TextInputType.emailAddress),
          _field(_phone, 'Mobile phone number', _phoneOk,
              keyboard: TextInputType.phone, last: true),
          if (_result.isNotEmpty) ...[
            Text(_result,
                style: TextStyle(
                    fontSize: 18,
                    color:
                        _failed ? Colors.red.shade800 : Colors.green.shade800)),
            const SizedBox(height: 14),
          ],
          FilledButton.icon(
            style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                textStyle: const TextStyle(fontSize: 20)),
            icon: const Icon(Icons.send_outlined),
            label: Text(_sending ? 'Please wait...' : 'Send invitation'),
            onPressed: _ready && !_sending ? _invite : null,
          ),
        ],
      );

  /// Laid out as Log in is: a white card under the app bar
  @override
  Widget build(BuildContext context) {
    final Widget content = FormCard(child: _form());
    if (kIsWeb) {
      return ScreensAppBarBottom(
        heading: 'Invite a new user',
        prompt: 'Invite someone to Drives.',
        textColor: DrivesColours.current.ink,
        content: content,
      );
    }
    return Scaffold(
      backgroundColor: DrivesColours.current.brand,
      appBar: ScreensAppBar(
        heading: 'Invite a new user',
        prompt: 'Invite someone to Drives.',
      ),
      body: content,
    );
  }
}
