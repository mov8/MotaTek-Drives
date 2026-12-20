import 'package:flutter/material.dart';
import '/constants.dart';
import '/services/services.dart';
import '/services/website.dart';

/// The ? on each main page: what the page is for - its summary from the
/// documentation on the website (HelpService) - with its full help there,
/// one docs page each, named as the Hugo docs are (HelpService.mainPages)
class HelpButton extends StatelessWidget {
  final double size;
  final Color colour;
  const HelpButton({super.key, this.size = 30, this.colour = Colors.white});

  @override
  Widget build(BuildContext context) {
    return HelpTip(
      helpKey: 'bar.help',
      child: IconButton(
        icon: Icon(Icons.help_outline, size: size, color: colour),
        onPressed: () => _summary(context),
      ),
    );
  }

  void _summary(BuildContext context) {
    String name =
        HelpService.mainPages.elementAtOrNull(NavigationService().page) ?? '';
    var page = HelpService().page(name);
    Uri full =
        page?.url ?? Uri.parse('$urlDocs${name.isEmpty ? '' : '$name/'}');
    if (page == null || page.summary.isEmpty) {
      openWebsite(context, full); // no summary to show - the help itself
      return;
    }
    showDialog(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(page.title),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Text(page.summary, style: const TextStyle(fontSize: 16)),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.of(dialog).pop();
              openWebsite(context, full);
            },
            child: const Text('Read the full help'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }
}
