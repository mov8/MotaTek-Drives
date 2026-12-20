// The settings are kept on the device and, logged in, with the user's
// account, so the phone and the web match.
import 'dart:convert';
import 'package:http/http.dart' as http;
import '/constants.dart';
import '/helpers/hive_helpers.dart' show UserRepository;
import '/helpers/log.dart' as developer;
import '/models/models.dart';
import '/services/web_helper.dart' show getWebData, postWebData;

Uri get _uri => Uri.parse('$urlUser/settings');

/// After the user changes a setting: saved here, then to their account
Future<void> saveSettings() async {
  try {
    await UserRepository().saveSetup();
  } catch (e) {
    developer.log('saveSettings(): ${e.toString()}', name: 'error');
  }
  await _send();
}

/// At start-up and on logging in: the account's settings are taken - unless
/// this device has changes that never reached it, or it has none yet
Future<void> syncSettings() async {
  if (Setup().jwt.isEmpty) return;
  try {
    final UserRepository repository = UserRepository();
    if (await repository.settingsUnsent()) {
      await _send();
      return;
    }
    final http.Response response = await getWebData(uri: _uri, secure: true);
    if (response.statusCode == 204) {
      await _send();
    } else if (response.statusCode == 200) {
      Setup().fromJson(map: jsonDecode(response.body));
      await repository.saveSetup();
    }
  } catch (e) {
    developer.log('syncSettings(): ${e.toString()}', name: 'error');
  }
}

Future<void> _send() async {
  if (Setup().jwt.isEmpty) return;
  bool sent = false;
  try {
    final http.Response response =
        await postWebData(uri: _uri, body: jsonEncode(Setup().toJson()));
    sent = response.statusCode == 200;
  } catch (e) {
    developer.log('Sending the settings: ${e.toString()}', name: 'error');
  }
  try {
    await UserRepository().setSettingsUnsent(!sent);
  } catch (e) {
    developer.log('Noting unsent settings: ${e.toString()}', name: 'error');
  }
}
