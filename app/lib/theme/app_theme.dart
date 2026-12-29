import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

import 'palettes.dart';

const displayFont = 'Red Hat Display';

abstract final class Corners {
  static const panel = 26.0;
  static const control = 18.0;
  static const bubble = 20.0;
}

/// A rounded shape with smooth, continuous corners.
OutlinedBorder smooth(double radius, {BorderSide side = BorderSide.none}) =>
    RoundedSuperellipseBorder(
      borderRadius: BorderRadius.circular(radius),
      side: side,
    );

/// A quick movement that slightly overshoots, for answering a tap.
const springy = Cubic(0.34, 1.46, 0.64, 1);

extension PaletteOf on BuildContext {
  Palette get palette => Theme.of(this).extension<PaletteTheme>()!.palette;
  TextTheme get text => Theme.of(this).textTheme;
}

class PaletteTheme extends ThemeExtension<PaletteTheme> {
  const PaletteTheme(this.palette);

  final Palette palette;

  @override
  PaletteTheme copyWith() => this;

  @override
  PaletteTheme lerp(PaletteTheme? other, double t) =>
      t < 0.5 || other == null ? this : other;
}

ThemeData buildTheme(Palette p) {
  final scheme =
      ColorScheme.fromSeed(
        seedColor: p.accent,
        brightness: p.brightness,
      ).copyWith(
        primary: p.accent,
        onPrimary: p.onAccent,
        surface: p.base,
        onSurface: p.ink,
        onSurfaceVariant: p.inkSoft,
        outline: p.inkSoft.withValues(alpha: 0.4),
        outlineVariant: p.ink.withValues(alpha: 0.1),
        error: p.danger,
        inverseSurface: p.ink,
        onInverseSurface: p.solid,
      );

  TextStyle display(double size, double height) => TextStyle(
    fontFamily: displayFont,
    fontSize: size,
    fontWeight: FontWeight.w700,
    height: height,
    color: p.ink,
    letterSpacing: -0.3,
  );
  TextStyle body(
    double size, {
    FontWeight weight = FontWeight.w400,
    Color? color,
  }) => TextStyle(
    fontFamily: 'Red Hat Text',
    fontSize: size,
    fontWeight: weight,
    height: 1.36,
    letterSpacing: 0,
    color: color ?? p.ink,
  );

  final text = TextTheme(
    displaySmall: display(38, 1.08),
    headlineMedium: display(32, 1.15),
    titleLarge: display(20, 1.25),
    titleMedium: body(16, weight: FontWeight.w600),
    titleSmall: body(14, weight: FontWeight.w600),
    bodyLarge: body(16),
    bodyMedium: body(15),
    bodySmall: body(13, color: p.inkSoft),
    labelLarge: body(16, weight: FontWeight.w600),
    labelMedium: body(13, weight: FontWeight.w500),
    labelSmall: body(12, weight: FontWeight.w500, color: p.inkSoft),
  );

  final field = OutlineInputBorder(
    borderRadius: BorderRadius.circular(Corners.control),
    borderSide: p.isDark ? BorderSide.none : BorderSide(color: p.light(0.65)),
  );
  const buttonSize = Size(64, 54);
  const pages = CupertinoPageTransitionsBuilder();

  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: Colors.transparent,
    canvasColor: p.solid,
    textTheme: text,
    fontFamily: 'Red Hat Text',
    extensions: [PaletteTheme(p)],
    splashFactory: NoSplash.splashFactory,
    highlightColor: p.ink.withValues(alpha: 0.06),
    hoverColor: p.ink.withValues(alpha: 0.04),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: buttonSize,
        backgroundColor: p.action,
        foregroundColor: p.onAction,
        shape: const StadiumBorder(),
        textStyle: text.labelLarge,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: buttonSize,
        shape: const StadiumBorder(),
        backgroundColor: p.well,
        side: p.isDark ? BorderSide.none : BorderSide(color: p.light(0.75)),
        foregroundColor: p.ink,
        textStyle: text.labelLarge,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        shape: const StadiumBorder(),
        textStyle: text.labelLarge?.copyWith(fontSize: 15),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.well,
      border: field,
      enabledBorder: field,
      focusedBorder: field.copyWith(
        borderSide: BorderSide(color: p.accent, width: 2),
      ),
      errorBorder: field.copyWith(borderSide: BorderSide(color: scheme.error)),
      focusedErrorBorder: field.copyWith(
        borderSide: BorderSide(color: scheme.error, width: 2),
      ),
      labelStyle: text.bodyMedium?.copyWith(color: p.inkSoft),
      hintStyle: text.bodyMedium?.copyWith(color: p.inkSoft),
      helperStyle: text.bodySmall,
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: smooth(Corners.control),
      backgroundColor: p.ink,
      elevation: 0,
      contentTextStyle: text.bodyMedium?.copyWith(color: p.solid),
    ),
    dividerTheme: DividerThemeData(color: scheme.outlineVariant, space: 1),
    listTileTheme: ListTileThemeData(
      iconColor: p.accent,
      titleTextStyle: text.titleMedium,
      subtitleTextStyle: text.bodySmall,
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: pages,
        TargetPlatform.iOS: pages,
        TargetPlatform.linux: pages,
        TargetPlatform.macOS: pages,
        TargetPlatform.windows: pages,
      },
    ),
  );
}
