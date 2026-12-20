import 'package:flutter/material.dart';

/// The frame is the web's (website_frame_web.dart) - a phone shows the website
/// in a browser view instead (openWebsite()). Here for the tests, which send
/// its messages through [onMessage].
class WebsiteFrame extends StatelessWidget {
  final Uri url;
  final String name;
  final ValueChanged<String> onMessage;
  const WebsiteFrame(
      {super.key,
      required this.url,
      required this.name,
      required this.onMessage});

  @override
  Widget build(BuildContext context) => Center(child: Text(url.toString()));
}
