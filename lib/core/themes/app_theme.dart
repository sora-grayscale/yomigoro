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
    // what is chosen has a breath of the accent, not a block of it
    final soft = Color.alphaBlend(
      scheme.primary
          .withValues(alpha: brightness == Brightness.light ? 0.10 : 0.22),
      scheme.surfaceContainerLowest,
    );
    return scheme.copyWith(
      primaryContainer: soft,
      onPrimaryContainer: scheme.onSurface,
      secondaryContainer: soft,
      onSecondaryContainer: scheme.onSurface,
    );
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

    final background = amoled ? Colors.black : scheme.surfaceContainerLowest;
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
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                  color: scheme.onSurface,
                ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: background,
        elevation: 0,
        height: 68,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return geometry.labelMedium!.merge(textTheme.labelMedium).copyWith(
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? scheme.onSurface : scheme.onSurfaceVariant,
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
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          foregroundColor: WidgetStateProperty.resolveWith((states) =>
              states.contains(WidgetState.selected)
                  ? scheme.onSurface
                  : scheme.onSurfaceVariant),
          // the fill tells what is chosen, a dark line all around doesn't
          side:
              WidgetStatePropertyAll(BorderSide(color: scheme.outlineVariant)),
        ),
      ),
      chipTheme: const ChipThemeData(shape: StadiumBorder()),
      tabBarTheme: const TabBarThemeData(dividerColor: Colors.transparent),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: rounded,
      ),
      popupMenuTheme: PopupMenuThemeData(shape: rounded),
    );
  }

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
