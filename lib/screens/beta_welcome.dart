import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '/helpers/hive_helpers.dart';
import '/models/other_models.dart';
import '/screens/login_screen.dart';
import '/screens/sign_up.dart';

/// What a beta build of the phone app shows first when nobody is logged in:
/// registering, so testers are known. It stays until they're registered or
/// logged in - there's no way round it into the app.
///
/// The app can't know who downloaded it (everyone gets the same file), so it
/// opens on Register and the email address typed decides what happens next:
/// an account moves to logging in.
class BetaWelcome extends StatefulWidget {
  const BetaWelcome({super.key});
  @override
  State<BetaWelcome> createState() => _BetaWelcomeState();
}

class _BetaWelcomeState extends State<BetaWelcome> {
  bool _ready = false;
  bool _login = false;

  /// Registering to choose a new password: the email has an account, so it
  /// mustn't send them back to logging in
  bool _reset = false;

  @override
  void initState() {
    super.initState();
    _prepare();
  }

  /// A user kept from before (logged out, or restored from Android's backup)
  /// is loaded first, so their email is filled in. Start-up's own loading
  /// (Setup().loaded) then leaves it alone
  Future<void> _prepare() async {
    try {
      final User? saved = await UserRepository().getUser();
      if (saved != null && Setup().user.email.isEmpty) Setup().user = saved;
    } catch (e) {
      debugPrint('Error reading the saved user: ${e.toString()}');
    }
    // nobody is logged in, so this is registering, not changing details
    Setup().user.password = '';
    if (mounted) setState(() => _ready = true);
  }

  void _showLogin() => setState(() => _login = true);

  void _showRegister({bool reset = false}) => setState(() {
        _login = false;
        _reset = reset;
      });

  /// Back to Register from logging in, to use a different address - kept, an
  /// address with an account would go straight back to logging in
  void _startAgain() {
    Setup().user.email = '';
    _showRegister();
  }

  /// Logged in: on into the app
  void _finish() {
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final Widget page;
    if (!_ready) {
      page = const Scaffold(body: Center(child: CircularProgressIndicator()));
    } else if (_login) {
      page = LoginScreen(
        key: const ValueKey('login'),
        onClose: () => Setup().jwt.isEmpty ? _startAgain() : _finish(),
        onRegister: (reset) => _showRegister(reset: reset),
      );
    } else {
      page = SignupForm(
        key: const ValueKey('register'),
        resetting: _reset,
        onLogin: _showLogin,
        onRegistered: _finish,
      );
    }
    // Back goes from logging in to registering, and from there out of the app
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_login) {
          _startAgain();
        } else {
          SystemNavigator.pop();
        }
      },
      child: page,
    );
  }
}
