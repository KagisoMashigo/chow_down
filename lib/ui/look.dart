import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Chow Down's colours come from the photos behind the very first version: a red wall, a
/// blue one, a yellow one and a green one, with ice cream. Each part of the app has its own.
class Accent {
  const Accent(this.color, this.on);

  final Color color;

  /// Text and icons on top of it.
  final Color on;

  static const raspberry = Accent(Color(0xFFB5263B), Colors.white);
  static const mango = Accent(Color(0xFFFFB638), ink);
  static const cone = Accent(Color(0xFF21B5E3), ink);
  static const sorbet = Accent(Color(0xFFFF9DB0), ink);
  static const leaf = Accent(Color(0xFF1B6246), Colors.white);

  static const all = [raspberry, mango, cone, leaf, sorbet];

  /// Always the same one for the same dish.
  static int indexFor(String text) => text.codeUnits.fold(0, (sum, c) => sum + c) % all.length;
  static Accent forDish(String text) => all[indexFor(text)];
}

const ink = Color(0xFF111111);

/// Square-ish, like the logo.
const corner = Radius.circular(4);
const corners = BorderRadius.all(corner);
const square = RoundedRectangleBorder(borderRadius: corners);

const displayFont = 'Outfit';

TextStyle display(
  double size, {
  FontWeight weight = FontWeight.w700,
  Color? color,
  double height = 1.05,
}) => TextStyle(
  fontFamily: displayFont,
  fontSize: size,
  fontWeight: weight,
  fontVariations: [FontVariation.weight(weight.value.toDouble())],
  letterSpacing: -size * 0.015,
  height: height,
  color: color,
);

extension Look on BuildContext {
  ColorScheme get colors => Theme.of(this).colorScheme;
  TextTheme get texts => Theme.of(this).textTheme;
  Color get faint => colors.onSurfaceVariant;
  bool get still => MediaQuery.disableAnimationsOf(this);

  void say(String message, {String? action, VoidCallback? onAction}) {
    ScaffoldMessenger.of(this)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          persist: false,
          duration: Duration(seconds: action == null ? 3 : 6),
          action: action == null ? null : SnackBarAction(label: action, onPressed: onAction!),
        ),
      );
  }
}

ThemeData look(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final paper = dark ? const Color(0xFF0D0D0D) : Colors.white;
  final text = dark ? const Color(0xFFF4F4F2) : ink;
  final raised = dark ? const Color(0xFF1C1C1C) : const Color(0xFFF2F2F0);
  final colors = ColorScheme(
    brightness: brightness,
    primary: text,
    onPrimary: paper,
    secondary: text,
    onSecondary: paper,
    error: dark ? const Color(0xFFFF8A97) : const Color(0xFFB5263B),
    onError: dark ? ink : Colors.white,
    surface: paper,
    onSurface: text,
    onSurfaceVariant: dark ? const Color(0xFFA9A9A5) : const Color(0xFF62625E),
    surfaceContainerLowest: paper,
    surfaceContainerLow: raised,
    surfaceContainer: raised,
    surfaceContainerHigh: raised,
    surfaceContainerHighest: dark ? const Color(0xFF292929) : const Color(0xFFE6E6E3),
    outline: dark ? const Color(0xFF6B6B68) : const Color(0xFF8B8B87),
    outlineVariant: dark ? const Color(0xFF2D2D2D) : const Color(0xFFDEDEDA),
    inverseSurface: dark ? Colors.white : ink,
    onInverseSurface: dark ? ink : Colors.white,
    inversePrimary: Accent.mango.color,
  );
  final base = ThemeData(
    colorScheme: colors,
    fontFamily: 'Lato',
    scaffoldBackgroundColor: paper,
    // Ripples are Android's. An iPhone only darkens what you press.
    splashFactory: defaultTargetPlatform == TargetPlatform.iOS ? NoSplash.splashFactory : null,
  );
  final button = ButtonStyle(
    shape: const WidgetStatePropertyAll(square),
    minimumSize: const WidgetStatePropertyAll(Size(48, 52)),
    padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 20, vertical: 12)),
    textStyle: WidgetStatePropertyAll(display(17, weight: FontWeight.w600, height: 1.2)),
  );
  return base.copyWith(
    textTheme: base.textTheme
        .copyWith(
          headlineLarge: display(34),
          headlineMedium: display(27),
          headlineSmall: display(22),
          titleLarge: display(20, weight: FontWeight.w600, height: 1.15),
          titleMedium: display(17, weight: FontWeight.w600, height: 1.2),
          bodyLarge: const TextStyle(
            fontFamily: 'Lato',
            fontSize: 17,
            height: 1.45,
            letterSpacing: 0,
          ),
          bodyMedium: const TextStyle(
            fontFamily: 'Lato',
            fontSize: 15,
            height: 1.4,
            letterSpacing: 0,
          ),
          bodySmall: const TextStyle(
            fontFamily: 'Lato',
            fontSize: 13,
            height: 1.35,
            letterSpacing: 0,
          ),
        )
        .apply(bodyColor: text, displayColor: text),
    filledButtonTheme: FilledButtonThemeData(style: button),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: button.copyWith(
        foregroundColor: WidgetStatePropertyAll(text),
        side: WidgetStatePropertyAll(BorderSide(color: text, width: 2)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: button.copyWith(foregroundColor: WidgetStatePropertyAll(text)),
    ),
    chipTheme: base.chipTheme.copyWith(
      shape: const RoundedRectangleBorder(borderRadius: corners),
      side: BorderSide.none,
      showCheckmark: false,
      backgroundColor: raised,
      selectedColor: text,
      labelStyle: TextStyle(fontFamily: 'Lato', fontSize: 15, color: text),
      secondaryLabelStyle: TextStyle(fontFamily: 'Lato', fontSize: 15, color: paper),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: raised,
      border: const OutlineInputBorder(borderRadius: corners, borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(
        borderRadius: corners,
        borderSide: BorderSide(color: text, width: 2),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      hintStyle: TextStyle(color: colors.onSurfaceVariant),
    ),
    dialogTheme: const DialogThemeData(shape: square),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: paper,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(8)),
      ),
    ),
    popupMenuTheme: const PopupMenuThemeData(shape: square),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: square,
      backgroundColor: colors.inverseSurface,
      contentTextStyle: TextStyle(fontFamily: 'Lato', fontSize: 15, color: colors.onInverseSurface),
      actionTextColor: dark ? Accent.raspberry.color : Accent.mango.color,
    ),
    dividerTheme: DividerThemeData(color: colors.outlineVariant, space: 1, thickness: 1),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        shape: const WidgetStatePropertyAll(square),
        side: WidgetStatePropertyAll(BorderSide(color: colors.outlineVariant)),
        backgroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? text : paper,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? paper : text,
        ),
      ),
    ),
  );
}

/// Status bar icons that can be read on this colour.
SystemUiOverlayStyle overlayOn(Accent accent) => accent.on == Colors.white
    ? SystemUiOverlayStyle.light.copyWith(systemNavigationBarColor: Colors.transparent)
    : SystemUiOverlayStyle.dark.copyWith(systemNavigationBarColor: Colors.transparent);
