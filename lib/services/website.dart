import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '/classes/website_panel.dart';
import '/classes/my_trip_item.dart';
import '/constants.dart';

/// Shows the website without leaving Drives: on the web in a panel over the
/// app (WebsitePanel), on a phone in a browser view over it, with its close
/// button. In a tab of its own, its "Plan a drive" looked like the way back,
/// and opened a second Drives.
Future<void> openWebsite(BuildContext context, Uri url) async {
  // Anyone else's website opens on its own - it may refuse to be in a panel
  if (url.host != Uri.parse(urlWebsite).host) {
    await launchUrl(url, mode: LaunchMode.externalApplication);
    return;
  }
  // With a trip on the map, the way back says so
  final bool planning = kIsWeb && CurrentTripItem().tripState != TripState.none;
  final Uri page = websiteForApp(url, planning: planning);
  if (kIsWeb) {
    await showWebsitePanel(context, page, planning: planning);
  } else {
    await launchUrl(page, mode: LaunchMode.inAppBrowserView);
  }
}

/// [url] saying that Drives is showing it, so the website deals with whatever
/// would open Drives (its static/js/in-app.js) - and [planning], that the way
/// back is to a plan
Uri websiteForApp(Uri url, {bool planning = false}) =>
    url.replace(queryParameters: {
      ...url.queryParameters,
      'app': websiteAppName,
      if (planning) 'back': 'plan',
    });
