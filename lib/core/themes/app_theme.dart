import 'dart:math';

import 'package:flutter/material.dart';
import 'package:openreads/logic/bloc/theme_bloc/theme_bloc.dart';

/// The corner radius of the app's own boxes (covers, fields, buttons)
double get cornerRadius => _cornerRadius;
double _cornerRadius = 12;

Color primaryRed = const Color(0xffB73E3E);

class AppTheme {
  static init(SetThemeState state, BuildContext context) {
    _cornerRadius = 12;
  }

  static ColorScheme _scheme(Color seed, Brightness brightness, bool amoled) {
    final scheme = ColorScheme.fromSeed(
      seedColor: seed,
      dynamicSchemeVariant: DynamicSchemeVariant.fidelity,
      brightness: brightness,
      surface: amoled ? Colors.black : null,
      surfaceContainer: amoled ? Colors.black : null,
    );
    final light = brightness == Brightness.light;
    final accent = _accent(seed, scheme, light);
    // what is chosen has a breath of the accent, not a block of it
    final soft = Color.alphaBlend(
      accent.withValues(alpha: brightness == Brightness.light ? 0.10 : 0.22),
      scheme.surfaceContainerLowest,
    );
    // neutral, whatever the seed: only what can be pressed has its colour
    final page = light
        ? Colors.white
        : amoled
            ? Colors.black
            : const Color(0xff0E0E10);
    final raised = light ? const Color(0xffF4F4F6) : const Color(0xff1C1C1E);
    return scheme.copyWith(
      primary: accent,
      onPrimary: _contrast(scheme.onPrimary, accent) >= 4.5
          ? scheme.onPrimary
          : _contrast(Colors.white, accent) >= 4.5
              ? Colors.white
              : Colors.black,
      surface: page,
      surfaceTint: Colors.transparent,
      surfaceContainerLowest: page,
      surfaceContainerLow: raised,
      surfaceContainer: raised,
      surfaceContainerHigh:
          light ? const Color(0xffEDEDF0) : const Color(0xff2A2A2D),
      surfaceContainerHighest:
          light ? const Color(0xffE5E5EA) : const Color(0xff39393D),
      onSurface: light ? const Color(0xff111114) : const Color(0xffF4F4F6),
      onSurfaceVariant:
          light ? const Color(0xff5F6068) : const Color(0xffADAEB8),
      outline: light ? const Color(0xff85868F) : const Color(0xff8A8B94),
      outlineVariant: light ? const Color(0xffDADADF) : const Color(0xff38383C),
      primaryContainer: soft,
      onPrimaryContainer:
          light ? const Color(0xff111114) : const Color(0xffF4F4F6),
      secondaryContainer: soft,
      onSecondaryContainer:
          light ? const Color(0xff111114) : const Color(0xffF4F4F6),
    );
  }

  static double _contrast(Color a, Color b) {
    final x = a.computeLuminance(), y = b.computeLuminance();
    return (max(x, y) + 0.05) / (min(x, y) + 0.05);
  }

  /// The seed itself by day, a lighter one by night; as much darker or
  /// lighter as it takes to be read on every layer, and on what is chosen,
  /// which has a breath of the same colour
  static Color _accent(Color seed, ColorScheme scheme, bool light) {
    final layers = light
        ? const [Colors.white, Color(0xffF4F4F6), Color(0xffEDEDF0)]
        : const [Color(0xff1C1C1E), Color(0xff2A2A2D)];
    bool readable(Color color) => layers.every((layer) =>
        _contrast(color, layer) >= 4.5 &&
        _contrast(color,
                Color.alphaBlend(color.withValues(alpha: 0.14), layer)) >=
            4.5);
    final from = light ? seed : Color.lerp(scheme.primary, seed, 0.25)!;
    for (var step = 0; step < 20; step++) {
      final color =
          Color.lerp(from, light ? Colors.black : Colors.white, step / 20)!;
      if (readable(color)) return color;
    }
    return light ? Colors.black : Colors.white;
  }

  /// The light theme from the seed (the Material You colour or mine)
  static ThemeData light({
    required Color seed,
    String? fontFamily,
    Locale? locale,
  }) =>
      _build(_scheme(seed, Brightness.light, false), fontFamily, locale,
          amoled: false);

  static ThemeData dark({
    required Color seed,
    String? fontFamily,
    Locale? locale,
    bool amoled = false,
  }) =>
      _build(_scheme(seed, Brightness.dark, amoled), fontFamily, locale,
          amoled: amoled);

  static ThemeData _build(
    ColorScheme scheme,
    String? fontFamily,
    Locale? locale, {
    required bool amoled,
  }) {
    final japanese = locale?.languageCode == 'ja';
    final base = ThemeData(
      colorScheme: scheme,
      brightness: scheme.brightness,
      fontFamily: fontFamily,
    );
    final textTheme = japanese ? _japaneseText(base.textTheme) : base.textTheme;
    // sizes come with the locale only later, these styles need them now.
    // zh and ko are dense too, but only ja is offered with these settings.
    final geometry =
        japanese ? Typography.dense2021 : Typography.englishLike2021;

    final background = scheme.surfaceContainerLowest;
    final raised = scheme.surfaceContainerLow;
    final rounded = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
    );

    return base.copyWith(
      textTheme: textTheme,
      scaffoldBackgroundColor: background,
      appBarTheme: AppBarTheme(
        backgroundColor: background,
        scrolledUnderElevation: 0,
        titleTextStyle:
            geometry.titleLarge!.merge(textTheme.titleLarge).copyWith(
                  // a page of the bar has a larger one of its own
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurface,
                ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: background,
        elevation: 0,
        height: 60,
        // the colour tells the page, not a shape around it
        indicatorColor: Colors.transparent,
        overlayColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.focused)
                ? scheme.primary.withValues(alpha: 0.2)
                : states.contains(WidgetState.hovered)
                    ? scheme.onSurface.withValues(alpha: 0.06)
                    : Colors.transparent),
        iconTheme: WidgetStateProperty.resolveWith((states) => IconThemeData(
              size: 25,
              color: states.contains(WidgetState.selected)
                  ? scheme.primary
                  : scheme.onSurfaceVariant,
            )),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return geometry.labelMedium!.merge(textTheme.labelMedium).copyWith(
                fontSize: 11,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                color: selected ? scheme.primary : scheme.onSurfaceVariant,
              );
        }),
      ),
      // the fidelity scheme's text on containers is too faint to read
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        elevation: 2,
        highlightElevation: 2,
      ),
      chipTheme: ChipThemeData(
        shape: const StadiumBorder(),
        side: BorderSide.none,
        backgroundColor: chipColor(scheme, false),
        selectedColor: chipColor(scheme, true),
      ),
      tabBarTheme: TabBarThemeData(
        dividerColor: Colors.transparent,
        labelColor: scheme.onSurface,
        labelStyle: geometry.titleSmall!
            .merge(textTheme.titleSmall)
            .copyWith(fontSize: 15, fontWeight: FontWeight.w700),
        unselectedLabelColor: scheme.onSurfaceVariant,
        unselectedLabelStyle: geometry.titleSmall!
            .merge(textTheme.titleSmall)
            .copyWith(fontSize: 15, fontWeight: FontWeight.w500),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: raised,
        modalBackgroundColor: raised,
        dragHandleColor: scheme.onSurfaceVariant.withValues(alpha: 0.4),
        dragHandleSize: const Size(36, 5),
        shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      ),
      dividerTheme: DividerThemeData(
          color: scheme.outlineVariant, thickness: 0.5, space: 0.5),
      filledButtonTheme: FilledButtonThemeData(style: _button(null)),
      // no line around a button: a quiet fill, and the accent on it
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: _button(scheme).copyWith(
          side: const WidgetStatePropertyAll(BorderSide.none),
          foregroundColor: WidgetStateProperty.resolveWith((states) =>
              states.contains(WidgetState.disabled)
                  ? scheme.onSurface.withValues(alpha: 0.38)
                  : scheme.primary),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: rounded,
      ),
      popupMenuTheme: PopupMenuThemeData(
        shape: rounded,
        color: scheme.brightness == Brightness.light
            ? Colors.white
            : scheme.surfaceContainerHigh,
        shadowColor: const Color(0x66000000),
      ),
    );
  }

  /// Opaque, as a chip has the colour of the page under its own, which in
  /// the dark is that of a card
  static Color chipColor(ColorScheme scheme, bool selected) {
    final light = scheme.brightness == Brightness.light;
    return Color.alphaBlend(
      selected
          ? scheme.primary.withValues(alpha: 0.14)
          : scheme.onSurface.withValues(alpha: light ? 0.07 : 0.12),
      light ? scheme.surfaceContainerLowest : scheme.surfaceContainerHigh,
    );
  }

  static ButtonStyle _button(ColorScheme? quiet) => ButtonStyle(
        shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
        backgroundColor: quiet == null
            ? null
            : WidgetStatePropertyAll(quiet.onSurface.withValues(alpha: 0.06)),
      );

  /// Japanese reads better with no tracking and more leading. Labels keep
  /// their height, buttons and chips are sized by them.
  static TextTheme _japaneseText(TextTheme theme) {
    TextStyle? style(TextStyle? style, [double? height]) => style?.copyWith(
          letterSpacing: 0,
          leadingDistribution: TextLeadingDistribution.even,
          height: height ?? style.height,
        );

    return theme.copyWith(
      displayLarge: style(theme.displayLarge),
      displayMedium: style(theme.displayMedium),
      displaySmall: style(theme.displaySmall),
      headlineLarge: style(theme.headlineLarge),
      headlineMedium: style(theme.headlineMedium),
      headlineSmall: style(theme.headlineSmall),
      titleLarge: style(theme.titleLarge, 1.4),
      titleMedium: style(theme.titleMedium, 1.4),
      titleSmall: style(theme.titleSmall, 1.4),
      bodyLarge: style(theme.bodyLarge, 1.6),
      bodyMedium: style(theme.bodyMedium, 1.5),
      bodySmall: style(theme.bodySmall, 1.5),
      labelLarge: style(theme.labelLarge),
      labelMedium: style(theme.labelMedium),
      labelSmall: style(theme.labelSmall),
    );
  }
}

class ThemeGetters {
  static Color getSelectionColor(BuildContext context) =>
      Theme.of(context).colorScheme.primary.withOpacity(0.4);
}
