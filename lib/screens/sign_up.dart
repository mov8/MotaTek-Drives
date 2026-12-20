import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '/services/services.dart';
import '/models/other_models.dart';
import '/screens/dialogs.dart';
import '/classes/classes.dart';
import '/constants.dart';
import '/helpers/hive_helpers.dart';
import '/theme.dart';

/// Registering (or choosing a new password after forgetting it), and - once
/// registered - changing your details.
///
/// Registering proves the email address with a six digit code emailed to it.
/// Beta testers don't need one: they confirmed their address on the website's
/// Join the beta page (see checkEmail()).
class SignupForm extends StatefulWidget {
  /// Given when the form is the way into the app (BetaWelcome): it has no
  /// way back, and offers logging in instead - which an email with an account
  /// goes to by itself, unless [resetting] its password
  final VoidCallback? onLogin;

  /// Called after registering, instead of popping the route
  final VoidCallback? onRegistered;
  final bool resetting;

  const SignupForm(
      {super.key, this.onLogin, this.onRegistered, this.resetting = false});
  @override
  State<SignupForm> createState() => _SignupFormState();
}

class _SignupFormState extends State<SignupForm> {
  /// false: registering, or a new password. true: changing details
  bool _editing = false;
  bool _beta = false;
  bool _checked = false; // the server has been asked about the email
  bool _busy = false;
  bool _seePassword = false;
  bool hasChanged = false;

  /// The password kept on this device, which the server needs to change details
  String _savedPassword = '';

  String _code = '';
  String _currentPassword = '';
  String _newPassword = '';
  String _retyped = '';
  String _message = ''; // what happened to the last request

  late Future<bool> _loadedOk;

  @override
  void initState() {
    super.initState();
    _savedPassword = Setup().user.password;
    bool userExists =
        Setup().user.email.isNotEmpty && Setup().user.surname.isNotEmpty;
    _editing =
        (userExists && _savedPassword.length > 7) || Setup().jwt.isNotEmpty;
    // Registering, the form waits to know whether a code is needed, so a beta
    // tester never sees the code box come and go
    _loadedOk = _editing
        ? checkUserData()
        : _lookUp(Setup().user.email).then((_) => checkUserData());
  }

  /// Logged in, their details from the server, so the boxes are filled in -
  /// those kept on the device can be missing (e.g. the web, after a reload)
  Future<bool> checkUserData() async {
    if (Setup().jwt.isNotEmpty) {
      try {
        // (the server ignores the email - it knows them by their login)
        await getUserDetails(
            email: Setup().user.email.isEmpty ? 'me' : Setup().user.email);
      } catch (e) {
        if (mounted) {
          Utility().showOkCancelDialog(
              context: context,
              alertTitle: 'Data issue',
              alertMessage:
                  'Error getting user data email: ${Setup().user.email}',
              okValue: 1,
              callback: (_) {});
        }
      }
    }
    return true;
  }

  /// Whether this address needs no emailed code
  Future<void> _lookUp(String email) async {
    if (!emailRegex.hasMatch(email)) return;
    final found = await checkEmail(email: email);
    // still the same email once the answer arrives
    if (!mounted || email != Setup().user.email) return;
    if (found != null &&
        found.registered &&
        widget.onLogin != null &&
        !widget.resetting) {
      widget.onLogin!();
    } else {
      setState(() {
        _checked = true;
        _beta = found?.beta ?? false;
      });
    }
  }

  /// On the beta's way in, nothing is said about a code until the email shows
  /// whether one is needed - most there need none
  bool get _waitingForEmail =>
      widget.onLogin != null && !widget.resetting && !_checked;

  /// What is still needed before Register or Save - '' when nothing is
  String _missing() {
    final user = Setup().user;
    if (user.forename.trim().isEmpty || user.surname.trim().isEmpty) {
      return 'Please give your forename and surname';
    }
    if (!emailRegex.hasMatch(user.email)) {
      return 'Please give your email address';
    }
    if (user.phone.trim().isEmpty) return 'Please give your phone number';
    if (!_editing && !_beta && !RegExp(r'^\d{6}$').hasMatch(_code)) {
      return 'Please type the six digit code from the email';
    }
    if (_editing && _savedPassword.isEmpty && _currentPassword.length < 8) {
      return 'Please type your current password';
    }
    // a new password is optional when changing details
    if (!_editing || _newPassword.isNotEmpty || _retyped.isNotEmpty) {
      if (_newPassword.length < 8) {
        return 'The password needs 8 characters or more';
      }
      if (_retyped != _newPassword) return "The two passwords don't match";
    }
    return '';
  }

  bool isComplete() => _missing().isEmpty;

  void _changed(VoidCallback change) => setState(() {
        change();
        hasChanged = true;
        _message = '';
      });

  Future<void> _sendCode() async {
    if (!emailRegex.hasMatch(Setup().user.email)) {
      setState(() => _message = 'Please give your email address first');
      return;
    }
    setState(() => _message = 'Sending...');
    bool sent = await postValidateUser(user: Setup().user);
    if (!mounted) return;
    setState(() => _message = sent
        ? "We've emailed you a code - check your spam folder too"
        : "Couldn't email you a code just now - please try again");
  }

  /// Registers, or saves the changed details
  Future<void> register() async {
    if (_busy || !isComplete()) return;
    final user = Setup().user;
    // The server's two fields: password proves who this is - the current one,
    // or the emailed code, or nothing for a beta tester - and newPassword is
    // the one to keep
    if (_editing) {
      user.password =
          _savedPassword.isNotEmpty ? _savedPassword : _currentPassword;
    } else {
      user.password = _beta ? '' : _code;
    }
    user.newPassword = _newPassword;
    setState(() {
      _busy = true;
      _message = '';
    });

    Map<String, dynamic> status = await postUser(user: user, register: true);

    if (status['code'] == 201) {
      if (user.newPassword.isNotEmpty) user.password = user.newPassword;
      user.newPassword = '';
      _savedPassword = user.password;
      await saveUserLocally(user);
      await Setup().saveUser();
      Setup().save();
      ClubService().refresh();
      MapService().persistentAppBarController?.refresh();
      MapService().webAppBarController?.update();
      // registered, or their details changed - AI assist, if they haven't
      // got it
      Future.delayed(const Duration(milliseconds: 500), offerAiAssist);
      if (!mounted) return;
      setState(() {
        _busy = false;
        hasChanged = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(_editing
              ? 'Your details are saved'
              : "Welcome to Drives - you're logged in")));
      if (!_editing) {
        // On the web the form is in the SideDrawer, not a page of its own
        if (widget.onRegistered != null) {
          widget.onRegistered!();
        } else if (kIsWeb) {
          MapService().sideDrawerController?.restore();
        } else {
          Navigator.pop(context);
        }
      }
      return;
    }

    user.password = _savedPassword;
    user.newPassword = '';
    if (!mounted) return;
    setState(() {
      _busy = false;
      switch (status['code']) {
        case 400:
          _message = 'Please check all the boxes';
        case 401:
          _message = 'Password is incorrect';
        case 404:
          if (_beta) _beta = false; // so the code box shows
          _message = 'The code is wrong or missing - please check the latest '
              'email, or tap Email me a code';
        default:
          _message = "Couldn't save - check your internet connection";
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    Widget content = FutureBuilder<bool>(
      future: _loadedOk,
      builder: (BuildContext context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        return FormCard(child: _form());
      },
    );
    if (kIsWeb) {
      return ScreensAppBarBottom(
        heading: _editing ? 'Edit my details' : 'Register my details',
        textColor: DrivesColours.current.ink,
        updateHeading: 'You have changed your details.',
        updateSubHeading: 'Press Save to confirm the changes or Ignore',
        update: _editing && hasChanged && isComplete(),
        updateMethod: (_) => register(),
        content: content,
      );
    }
    return Scaffold(
      backgroundColor: DrivesColours.current.brand,
      appBar: ScreensAppBar(
        heading: _editing ? 'My details' : 'Register',
        prompt: _editing ? 'Please update your details.' : 'Join Drives.',
        updateHeading: 'You have changed your details.',
        updateSubHeading: 'Press Save to confirm the changes or Ignore',
        update: _editing && hasChanged && isComplete(),
        updateMethod: (_) => register(),
        showAction: _editing && hasChanged && isComplete(),
        showLeading: widget.onLogin == null,
      ),
      body: content,
    );
  }

  Widget _field(
    String label, {
    String initialValue = '',
    required ValueChanged<String> onChanged,
    TextInputType keyboardType = TextInputType.text,
    TextCapitalization capitals = TextCapitalization.none,
    bool readOnly = false,
    bool password = false,
    int? maxLength,
    List<String>? autofill,
    Key? key,
  }) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: TextFormField(
          key: key ?? ValueKey(label),
          initialValue: initialValue,
          readOnly: readOnly,
          obscureText: password && !_seePassword,
          keyboardType: keyboardType,
          textCapitalization: capitals,
          textInputAction: TextInputAction.next,
          maxLength: maxLength,
          autofillHints: readOnly ? null : autofill,
          style: formTextStyle,
          decoration: formDecoration(
            label,
            suffixIcon: password
                ? IconButton(
                    icon: Icon(
                        _seePassword ? Icons.visibility_off : Icons.visibility),
                    tooltip: _seePassword ? 'Hide passwords' : 'Show passwords',
                    onPressed: () =>
                        setState(() => _seePassword = !_seePassword),
                  )
                : null,
          ),
          onChanged: onChanged,
        ),
      );

  Widget _note(String text, {Color? color}) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Text(text,
            style: TextStyle(
                fontSize: 16, color: color ?? DrivesColours.current.ink)),
      );

  Widget _form() {
    final user = Setup().user;
    final String missing = _missing();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!_editing)
          _note(_waitingForEmail
              ? 'Start with the email address you used to join the beta.'
              : _beta
                  ? 'Your email address was confirmed when you joined the '
                      'beta - just fill in your details and choose a password.'
                  : 'We email a six digit code to your address, to check it is '
                      'yours. Please check your spam folder too.'),
        _field('Email address',
            initialValue: user.email,
            readOnly: _editing,
            keyboardType: TextInputType.emailAddress,
            autofill: const [AutofillHints.email], onChanged: (text) {
          _changed(() {
            user.email = text.trim().toLowerCase();
            _beta = false;
            _checked = false;
          });
          _lookUp(user.email);
        }),
        _field('Forename',
            initialValue: user.forename,
            capitals: TextCapitalization.words,
            autofill: const [AutofillHints.givenName],
            onChanged: (text) => _changed(() => user.forename = text)),
        _field('Surname',
            initialValue: user.surname,
            capitals: TextCapitalization.words,
            autofill: const [AutofillHints.familyName],
            onChanged: (text) => _changed(() => user.surname = text)),
        _field('Phone number',
            initialValue: user.phone,
            keyboardType: TextInputType.phone,
            autofill: const [AutofillHints.telephoneNumber],
            onChanged: (text) => _changed(() => user.phone = text)),
        if (!_editing && !_beta && !_waitingForEmail) ...[
          _field('Code from the email',
              keyboardType: TextInputType.number,
              maxLength: 6,
              autofill: const [AutofillHints.oneTimeCode],
              onChanged: (text) => _changed(() => _code = text.trim())),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              icon: const Icon(Icons.mail_outline),
              label: const Text('Email me a code'),
              onPressed: _sendCode,
            ),
          ),
          const SizedBox(height: 8),
        ],
        if (_editing && _savedPassword.isEmpty)
          _field('Current password',
              password: true,
              onChanged: (text) => _changed(() => _currentPassword = text)),
        if (_editing) _note('To keep your password, leave these two empty.'),
        _field(_editing ? 'New password' : 'Password - 8 characters or more',
            password: true,
            autofill: const [AutofillHints.newPassword],
            onChanged: (text) => _changed(() => _newPassword = text)),
        _field('Type the password again',
            password: true,
            autofill: const [AutofillHints.newPassword],
            onChanged: (text) => _changed(() => _retyped = text)),
        if (_message.isNotEmpty) _note(_message, color: Colors.red.shade800),
        if (_message.isEmpty && missing.isNotEmpty) _note(missing),
        FilledButton.icon(
          style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
              textStyle: const TextStyle(fontSize: 20)),
          icon: Icon(_editing ? Icons.save_outlined : Icons.person_add_alt),
          label: Text(_busy
              ? 'Please wait...'
              : _editing
                  ? 'Save changes'
                  : 'Register now'),
          onPressed: !_busy && missing.isEmpty && (!_editing || hasChanged)
              ? register
              : null,
        ),
        if (widget.onLogin != null) ...[
          const SizedBox(height: 8),
          TextButton(
            onPressed: _busy ? null : widget.onLogin,
            child: const Text('Already registered? Log in',
                style: TextStyle(fontSize: 18)),
          ),
        ],
      ],
    );
  }
}
