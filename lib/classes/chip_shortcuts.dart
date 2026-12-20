import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Keys that do what clicking one of the chips inside does, for the web. They
/// are ignored while something is being typed, with Ctrl, Alt or the command
/// key held (the browser's own), while a dialog is open, and while the chips'
/// page isn't the one showing.
///
/// Chips in a panel - the SideDrawer, a dialog - can be on screen with the
/// map's, and want the same letter (S: Save, and Save trip). While a [panel]'s
/// chips are showing their keys are theirs: [claimed] says which, so the
/// others needn't underline them.
class ChipShortcuts extends StatefulWidget {
  /// What each letter, in lower case, does
  final Map<String, Future<void> Function()> shortcuts;
  final Widget child;
  final bool panel;
  const ChipShortcuts(
      {super.key,
      required this.shortcuts,
      required this.child,
      this.panel = false});

  /// The keys the panels showing have for themselves
  static final ValueNotifier<Set<String>> claimed = ValueNotifier(const {});

  /// A panel's chips, with their keys on the web - on a phone, just the chips
  static Widget forPanel(
          {required Map<String, Future<void> Function()> shortcuts,
          required Widget child}) =>
      kIsWeb
          ? ChipShortcuts(panel: true, shortcuts: shortcuts, child: child)
          : child;

  /// [label] with its [shortcut]'s letter underlined - where it starts a word,
  /// if it does. A key that isn't in the label (a number) goes in front of it.
  static TextSpan keyed(String label, String shortcut, {Color? underline}) {
    int at = label.toLowerCase().indexOf(RegExp('\\b$shortcut'));
    if (at < 0) at = label.toLowerCase().indexOf(shortcut);
    TextSpan mark(String text) => TextSpan(
        text: text,
        style: TextStyle(
            decoration: TextDecoration.underline,
            decorationColor: underline,
            decorationThickness: 2));
    if (at < 0) {
      return TextSpan(children: [mark(shortcut), TextSpan(text: '  $label')]);
    }
    return TextSpan(children: [
      TextSpan(text: label.substring(0, at)),
      mark(label.substring(at, at + 1)),
      TextSpan(text: label.substring(at + 1)),
    ]);
  }

  /// A panel chip's label - underlined on the web, where there are keys
  static Widget label(String text, String shortcut, {TextStyle? style}) =>
      kIsWeb
          ? Text.rich(keyed(text, shortcut, underline: style?.color),
              style: style)
          : Text(text, style: style);

  static final List<_ChipShortcutsState> _all = [];

  static void _publish() {
    final Set<String> keys = {
      for (final state in _all)
        if (state.widget.panel && state._live) ...state.widget.shortcuts.keys
    };
    if (!setEquals(keys, claimed.value)) claimed.value = keys;
  }

  @override
  State<ChipShortcuts> createState() => _ChipShortcutsState();
}

class _ChipShortcutsState extends State<ChipShortcuts> {
  // a page kept alive out of sight has its tickers off
  bool _showing = true;
  // inside a drawer that's put away
  bool _enabled = true;
  ModalRoute? _route;
  // one thing at a time: a second W mustn't add a waypoint during the first
  bool _busy = false;

  bool get _live => mounted && _showing && _enabled;

  /// After the frame - the others can't be rebuilt while this one is
  void _changed() => WidgetsBinding.instance
      .addPostFrameCallback((_) => ChipShortcuts._publish());

  @override
  void initState() {
    super.initState();
    ChipShortcuts._all.add(this);
    HardwareKeyboard.instance.addHandler(_onKey);
    _changed();
  }

  @override
  void didUpdateWidget(ChipShortcuts oldWidget) {
    super.didUpdateWidget(oldWidget);
    _changed();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _showing = TickerMode.valuesOf(context).enabled;
    _enabled = ShortcutsScope.of(context);
    _route = ModalRoute.of(context);
    _changed();
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    ChipShortcuts._all.remove(this);
    _changed();
    super.dispose();
  }

  bool _typing() {
    BuildContext? focused = FocusManager.instance.primaryFocus?.context;
    return focused != null &&
        (focused.widget is EditableText ||
            focused.findAncestorWidgetOfExactType<EditableText>() != null);
  }

  bool _onKey(KeyEvent event) {
    if (event is! KeyDownEvent || !_live || _busy) return false;
    HardwareKeyboard keyboard = HardwareKeyboard.instance;
    if (keyboard.isControlPressed ||
        keyboard.isAltPressed ||
        keyboard.isMetaPressed) {
      return false;
    }
    String key = event.logicalKey.keyLabel.toLowerCase();
    Future<void> Function()? action = widget.shortcuts[key];
    if (action == null || _typing()) return false;
    // A dialog's own chips answer while it's the one in front - nothing else
    // does while there's a dialog
    final ModalRoute? route = _route;
    if (route is PopupRoute) {
      if (!route.isCurrent) return false;
    } else if (Navigator.maybeOf(context, rootNavigator: true)?.canPop() ??
        false) {
      return false;
    }
    // Every handler hears the key, so only one of those wanting it answers:
    // the last panel showing it, or else these
    final Iterable<_ChipShortcutsState> panels = ChipShortcuts._all.where((s) =>
        s.widget.panel && s._live && s.widget.shortcuts.containsKey(key));
    if (panels.isNotEmpty && panels.last != this) return false;
    _busy = true;
    action().whenComplete(() => _busy = false);
    return true;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Turns off the keys of the chips inside while they can't be seen - a
/// drawer that's put away still has them
class ShortcutsScope extends InheritedWidget {
  final bool enabled;
  const ShortcutsScope(
      {super.key, required this.enabled, required super.child});

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ShortcutsScope>()?.enabled ??
      true;

  @override
  bool updateShouldNotify(ShortcutsScope oldWidget) =>
      enabled != oldWidget.enabled;
}
