import '/models/models.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '/services/services.dart';
import '/screens/sign_up.dart';
import '/constants.dart';
import '/helpers/helpers.dart';
import '/classes/classes.dart';
import '/theme.dart';

class LoginScreen extends StatefulWidget {
  /// Called instead of popping the route when the screen isn't a route of
  /// its own - on the web it's shown in the SideDrawer
  final VoidCallback? onClose;

  /// When given, shows the sign-up form to register or reset a password
  /// (BetaWelcome does) - reset is true for an email with an account
  final ValueChanged<bool>? onRegister;
  const LoginScreen({super.key, this.onClose, this.onRegister});
  @override
  State<LoginScreen> createState() => _LoginScreen();
}

class _LoginScreen extends State<LoginScreen> {
  final FocusNode emFocusNode = FocusNode();
  final FocusNode pwFocusNode = FocusNode();
  final TextEditingController controllerEm = TextEditingController();
  final TextEditingController controllerPw = TextEditingController();
  LoginStatus loginStatus = LoginStatus.noData;
  bool _seePassword = false;

  /// The email was confirmed on the website's Join the beta page, and has no
  /// account yet: registering needs no emailed code
  bool _beta = false;

  /// The email has no account: the button stays Register, whatever is typed
  /// as a password
  bool _unknown = false;
  bool _known = false; // the email has an account
  bool _sending = false; // the code is being asked for
  String _problem = ''; // why Register or a password reset didn't work

  /// What's said under the boxes for each LoginStatus
  List<dynamic> statusPrompts = [
    {'hint': '', 'error': false}, // noData
    {'hint': 'Please type your email address', 'error': true}, // noEmail
    {'hint': "That email address isn't complete", 'error': false}, // invalid
    {'hint': "That email address isn't registered", 'error': false}, // unknown
    {'hint': '', 'error': false}, // emailKnown
    {'hint': 'Please type your password', 'error': false}, // noPassword
    {'hint': '', 'error': false}, // passwordValid
    {'hint': 'Incorrect password', 'error': true}, // passwordUnknown
    {
      'hint': 'The password needs 8 characters or more',
      'error': false
    }, // passwordTooShort
    {
      'hint': "Couldn't log in just now - please try again",
      'error': true
    }, // loginFailed
  ];
  User user = Setup().user;

  @override
  void initState() {
    super.initState();
    user.password = '';
    controllerEm.text = user.email;
    emFocusNode.requestFocus();
    if (emailRegex.hasMatch(user.email)) _lookUp(user.email);
  }

  @override
  void dispose() {
    emFocusNode.dispose();
    pwFocusNode.dispose();
    controllerEm.dispose();
    controllerPw.dispose();
    super.dispose();
  }

  void _close({bool loggedIn = false}) {
    // Logged in by either button or the keyboard's Done: the app bars'
    // account icon shows it, wherever the login screen was opened from
    if (loggedIn) {
      MapService().persistentAppBarController?.refresh();
      MapService().webAppBarController?.update();
    }
    if (widget.onClose != null) {
      widget.onClose!();
    } else {
      Navigator.pop(context);
    }
  }

  /// A registered email moves on to the password, any other offers Register -
  /// and a beta tester without an account goes straight to the sign-up form.
  /// (It used to fetch every registered email starting with what was typed and
  /// fill one in - so anyone could find out other people's emails.)
  Future<void> _lookUp(String typed) async {
    final found = await checkEmail(email: typed);
    // still the same email once the answer arrives
    if (!mounted || typed != user.email) return;
    if (found == null) {
      setState(() => _problem =
          "Couldn't check your email - check your internet connection");
    } else if (found.registered) {
      user.password = '';
      controllerPw.clear();
      setState(() {
        _problem = '';
        _known = true;
        loginStatus = LoginStatus.emailKnown;
      });
      pwFocusNode.requestFocus();
    } else {
      // The focus stays put: they may still be typing the address
      // (name@domain.co on the way to .com)
      setState(() {
        _problem = '';
        _unknown = true;
        _beta = found.beta;
        loginStatus = LoginStatus.emailUnknown;
      });
      // Register stays on the button, should the form not open
      if (found.beta) await _openSignUp();
    }
  }

  /// The sign-up form, to register or to choose a new password. Both need the
  /// emailed code, except a beta tester registering
  Future<void> _openSignUp() async {
    if (_sending) return;
    final bool reset = _canReset;
    Setup().user = user;
    user.password = '';
    if (!_beta) {
      setState(() {
        _sending = true;
        _problem = '';
      });
      bool sent = await postValidateUser(user: user);
      if (!mounted) return;
      setState(() => _sending = false);
      if (!sent) {
        setState(() =>
            _problem = "Couldn't email you a code just now - please try again");
        return;
      }
    }
    if (widget.onRegister != null) {
      widget.onRegister!(reset);
    } else if (kIsWeb) {
      MapService()
          .sideDrawerController
          ?.setContent(content: BottomDrawerItems.register);
      if (widget.onClose == null) Navigator.pop(context);
    } else {
      final navigator = Navigator.of(context);
      _close();
      navigator
          .push(MaterialPageRoute(builder: (context) => const SignupForm()));
    }
  }

  Future<void> _login() async {
    Setup().user = user;
    Map<String, dynamic> response = await tryLogin(user: user);
    if (!mounted) return;
    if (response['msg'] == 'OK') {
      /// If the user has logged in correctly then the api will contain the
      /// user's details.
      Setup().saveUser();
      _close(loggedIn: true);
    } else {
      setState(() => loginStatus = loginRefused(response));
    }
  }

  void _onButton() {
    if (loginStatus == LoginStatus.emailUnknown) {
      _openSignUp();
    } else {
      _login();
    }
  }

  /// The button is Register for an email with no account, and otherwise Log
  /// in, which waits for a password long enough to try
  bool get _canPress => const [
        LoginStatus.emailUnknown,
        LoginStatus.passwordValid,
        LoginStatus.loginFailed,
      ].contains(loginStatus);

  /// Offered once the email is known to have an account
  bool get _canReset => _known || loginStatus == LoginStatus.passwordUnknown;

  String get _hint {
    if (_problem.isNotEmpty) return _problem;
    return statusPrompts[loginStatus.index]['hint'];
  }

  Widget _form() {
    final bool register = loginStatus == LoginStatus.emailUnknown;
    final bool error = _problem.isNotEmpty ||
        statusPrompts[loginStatus.index]['error'] == true;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          style: formTextStyle,
          maxLength: 100,
          controller: controllerEm,
          focusNode: emFocusNode,
          textInputAction: TextInputAction.next,
          keyboardType: TextInputType.emailAddress,
          autofillHints: const [AutofillHints.email],
          textCapitalization: TextCapitalization.none,
          inputFormatters: [
            LowerCaseTextFormatter(),
          ],
          decoration: formDecoration('Email address'),
          onChanged: (value) {
            user.email = value.toLowerCase();

            /// Clear error message if correcting email
            setState(() {
              loginStatus = LoginStatus.noData;
              _known = false;
              _unknown = false;
              _beta = false;
              _problem = '';
            });
            if (emailRegex.hasMatch(user.email)) _lookUp(user.email);
          },
          onSubmitted: (text) {
            if (loginStatus == LoginStatus.emailKnown) {
              setState(() => loginStatus = LoginStatus.noPassword);
              pwFocusNode.requestFocus();
            } else if (emailRegex.hasMatch(user.email)) {
              setState(() => loginStatus = LoginStatus.emailUnknown);
            } else {
              setState(() => loginStatus = LoginStatus.emailInvalid);
            }
          },
        ),
        const SizedBox(height: 14),
        TextField(
          controller: controllerPw,
          focusNode: pwFocusNode,
          obscureText: !_seePassword,
          style: formTextStyle,
          textInputAction: TextInputAction.done,
          keyboardType: TextInputType.visiblePassword,
          autofillHints: const [AutofillHints.password],
          decoration: formDecoration(
            'Password',
            suffixIcon: IconButton(
              icon:
                  Icon(_seePassword ? Icons.visibility_off : Icons.visibility),
              tooltip: _seePassword ? 'Hide password' : 'Show password',
              onPressed: () => setState(() => _seePassword = !_seePassword),
            ),
          ),
          onChanged: (value) => setState(() {
            user.password = value;
            if (_unknown) return;
            loginStatus = value.length < 8
                ? LoginStatus.passwordTooShort
                : LoginStatus.passwordValid;
            _problem = '';
          }),
          onSubmitted: (_) {
            if (_unknown) return;
            if (user.password.length < 8) {
              setState(() => loginStatus = LoginStatus.passwordTooShort);
            } else {
              _login();
            }
          },
        ),
        if (_canReset)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: _sending ? null : _openSignUp,
              child: const Text('Forgotten your password?',
                  style: TextStyle(fontSize: 16)),
            ),
          ),
        const SizedBox(height: 14),
        if (_hint.isNotEmpty) ...[
          Text(
            _hint,
            style: TextStyle(
                fontSize: 16,
                color: error ? Colors.red.shade800 : DrivesColours.current.ink),
          ),
          const SizedBox(height: 14),
        ],
        FilledButton.icon(
          style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
              textStyle: const TextStyle(fontSize: 20)),
          icon: Icon(register ? Icons.person_add_alt : Icons.login),
          label: Text(_sending
              ? 'Please wait...'
              : register
                  ? 'Register'
                  : 'Log in'),
          onPressed: !_sending && _canPress ? _onButton : null,
        ),
        // The way into the app (BetaWelcome) has no back arrow
        if (widget.onRegister != null) ...[
          const SizedBox(height: 8),
          TextButton(
            onPressed: _sending ? null : _close,
            child: const Text('New to Drives? Register',
                style: TextStyle(fontSize: 18)),
          ),
        ],
      ],
    );
  }

  /// Laid out as Register is (SignupForm): a white card under the app bar
  @override
  Widget build(BuildContext context) {
    final Widget content = FormCard(child: _form());
    if (kIsWeb) {
      return ScreensAppBarBottom(
        heading: 'Log in to Drives',
        textColor: DrivesColours.current.ink,
        content: content,
      );
    }
    return Scaffold(
      backgroundColor: DrivesColours.current.brand,
      appBar: ScreensAppBar(
        heading: 'Log in',
        prompt: 'Log in to Drives.',
        showLeading: widget.onRegister == null,
      ),
      body: content,
    );
  }
}
