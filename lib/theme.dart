import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// The few colours the app's look comes from. Buttons, chips, switches,
/// dialogs, cards and the bottom bar take theirs from these, through the
/// theme, rather than each setting its own - so the look stays the same from
/// screen to screen, and changing these changes it everywhere. (To come:
/// MotaTek's, and each club's, set in the control panel.)
class DrivesColours {
  /// The main colour: app bars, page backgrounds, buttons, the page you're on
  final Color brand;

  /// AI assist, and Write it for me - so what the AI does stands out
  final Color ai;

  /// Quieter controls: the drawer's handle, swipe-to-delete, hints
  final Color neutral;

  /// Headings and labels on white or pale backgrounds
  final Color ink;

  const DrivesColours({
    this.brand = const Color(0xFF2196F3), // Colors.blue
    this.ai = const Color(0xFF673AB7), // Colors.deepPurple
    this.neutral = const Color(0xFF607D8B), // Colors.blueGrey
    this.ink = const Color(0xFF011D33),
  });

  /// A page's panel over the brand background - the brand, see-through
  Color get panel => brand.withValues(alpha: 0.41);

  static DrivesColours current = const DrivesColours();
}

/// Every tile - a card, or an RrExpansionTile - has the same shadow and the
/// same space round it: [tileGap] between two, and at each side. Cards take
/// these from the theme, so they aren't set on each one.
const double tileElevation = 4;
const double tileGap = 10;
const EdgeInsets tileMargin =
    EdgeInsets.symmetric(horizontal: tileGap, vertical: tileGap / 2);

/// The whole app's theme, from its colours. (Without one, anything that
/// didn't set its own colour took Flutter's default - purple.)
ThemeData drivesTheme([DrivesColours? colours]) {
  DrivesColours c = colours ?? DrivesColours.current;
  ColorScheme scheme = _scheme(c.brand).copyWith(
    tertiary: c.ai,
    onTertiary: Colors.white,
  );
  return ThemeData(
    colorScheme: scheme,
    cardTheme: const CardThemeData(
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      shadowColor: Colors.black,
      elevation: tileElevation,
      margin: tileMargin,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: c.brand,
      foregroundColor: Colors.white,
      iconTheme: const IconThemeData(color: Colors.white),
      actionsIconTheme: const IconThemeData(color: Colors.white),
      titleTextStyle: const TextStyle(
          fontSize: 20, color: Colors.white, fontWeight: FontWeight.w700),
      // light status bar icons, over the app bar's own colour (left to
      // Android, the status bar is a darker shade)
      systemOverlayStyle: SystemUiOverlayStyle.light
          .copyWith(statusBarColor: Colors.transparent),
    ),
    // The whole width - Material 3 stops bottom sheets at 640 wide, so on a
    // tablet the BottomDrawer was narrower than the screen
    bottomSheetTheme: const BottomSheetThemeData(constraints: BoxConstraints()),
  );
}

/// The text typed into the boxes on Log in and Register
const TextStyle formTextStyle = TextStyle(fontSize: 20, color: Colors.black);

/// Those boxes
InputDecoration formDecoration(String label, {Widget? suffixIcon}) =>
    InputDecoration(
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      labelText: label,
      labelStyle: TextStyle(fontSize: 18, color: DrivesColours.current.ink),
      suffixIcon: suffixIcon,
      counterText: '',
    );

/// Switches that show on a blue page as well as a white one: green with a tick
/// when on, grey when off. (The theme's own on switch is the brand blue, so on
/// the setup page only its white dot could be seen.)
final SwitchThemeData drivesSwitchTheme = SwitchThemeData(
  trackColor: WidgetStateProperty.resolveWith((states) =>
      states.contains(WidgetState.selected)
          ? Colors.green.shade600
          : Colors.blueGrey.shade100),
  trackOutlineColor: const WidgetStatePropertyAll(Colors.white),
  thumbColor: WidgetStateProperty.resolveWith((states) =>
      states.contains(WidgetState.selected)
          ? Colors.white
          : Colors.blueGrey.shade600),
  thumbIcon: WidgetStateProperty.resolveWith((states) =>
      states.contains(WidgetState.selected)
          ? Icon(Icons.check, color: Colors.green.shade800)
          : null),
);

/// AI assist's own colours - wrap an AI part in Theme(data: aiTheme(...))
/// and its buttons, chips and progress take the AI colour
ThemeData aiTheme(ThemeData base) => base.copyWith(
      colorScheme: _scheme(DrivesColours.current.ai),
    );

/// The shades Material builds from one colour, with that colour itself as
/// the main one (fromSeed alone gives a darker tone of it)
ColorScheme _scheme(Color main) => ColorScheme.fromSeed(seedColor: main)
    .copyWith(primary: main, onPrimary: Colors.white);
