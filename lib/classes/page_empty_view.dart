import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import '/classes/screens_appbar.dart';
import '/theme.dart';

/// What a page shows when it has nothing to list, or the user has to log in
/// first - the whole screen on a phone, the whole SideDrawer on the web: an
/// icon, a heading and a few words, with an optional button, e.g. to log in.
class PageEmptyView extends StatelessWidget {
  final IconData icon;
  final String heading;
  final List<String> lines;
  final String? buttonLabel;
  final VoidCallback? onButton;

  const PageEmptyView({
    super.key,
    required this.icon,
    required this.heading,
    required this.lines,
    this.buttonLabel,
    this.onButton,
  });

  @override
  Widget build(BuildContext context) {
    final Color ink = DrivesColours.current.ink;
    return SizedBox.expand(
      child: ColoredBox(
        color: DrivesColours.current.brand,
        child: PageNotice(
          icon: icon,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(heading,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 24, fontWeight: FontWeight.bold, color: ink)),
              const SizedBox(height: 14),
              for (String line in lines) ...[
                Text(line,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 18, color: ink)),
                const SizedBox(height: 12),
              ],
              if (buttonLabel != null) ...[
                const SizedBox(height: 8),
                FilledButton(
                  style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                      textStyle: const TextStyle(fontSize: 20)),
                  onPressed: onButton,
                  child: Text(buttonLabel!),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// A large icon over [child], on a white card
class PageNotice extends StatelessWidget {
  final IconData icon;
  final Widget child;

  const PageNotice({super.key, required this.icon, required this.child});

  @override
  Widget build(BuildContext context) {
    return FormCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 8),
          Icon(icon, size: 72, color: DrivesColours.current.brand),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

/// Markdown on a PageNotice
MarkdownStyleSheet noticeStyleSheet(BuildContext context) {
  final ThemeData theme = Theme.of(context);
  final Color ink = DrivesColours.current.ink;
  return MarkdownStyleSheet.fromTheme(theme.copyWith(
          textTheme: theme.textTheme.apply(bodyColor: ink, displayColor: ink)))
      .copyWith(
    p: TextStyle(fontSize: 18, color: ink),
    listBullet: TextStyle(fontSize: 18, color: ink),
    blockquote: TextStyle(fontSize: 18, color: ink),
  );
}
