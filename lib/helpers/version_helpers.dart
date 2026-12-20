import 'package:package_info_plus/package_info_plus.dart';
import '/constants.dart';

/// The version this build was made as - pubspec.yaml's, written as latest.json
/// writes it, e.g. 0.9.0+9. (It was typed into constants.dart, and fell behind.)
Future<String> appVersionText() async {
  try {
    final info = await PackageInfo.fromPlatform();
    final String number =
        info.buildNumber.isEmpty ? '' : '+${info.buildNumber}';
    return '${info.version}$number${betaBuild ? ' beta' : ''}';
  } catch (e) {
    return '';
  }
}

/// When this build was made - the build command gives it, with
/// --dart-define=DRIVES_BUILT=... - as the version number alone doesn't
/// change from one build to the next
const String buildStamp = String.fromEnvironment('DRIVES_BUILT');

/// The version as it's shown, '' if it isn't known
Future<String> versionLine() async {
  final String version = await appVersionText();
  if (version.isEmpty) return '';
  return buildStamp.isEmpty
      ? 'Version $version'
      : 'Version $version, built $buildStamp';
}
