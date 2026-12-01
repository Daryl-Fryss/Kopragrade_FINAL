import 'package:flutter/material.dart';

/// Shared semantic palette: deep leaf green, harvest gold, warm paper and charcoal.
///
/// The palette is deliberately small. Screens use these names rather than raw colours so a
/// future brand adjustment stays consistent across farmers, buyers and authentication.
abstract final class KopraPalette {
  static const leaf = Color(0xFF1F5B45);
  static const leafDark = Color(0xFF123B2D);
  static const leafDeep = Color(0xFF0B2A1F);
  static const sunshine = Color(0xFFE9B949);
  static const canvas = Color(0xFFF5F7F3);
  static const paper = Color(0xFFFFFFFF);
  static const surfaceMuted = Color(0xFFEEF3EF);
  static const ink = Color(0xFF1C2A24);
  static const muted = Color(0xFF5E6F65);
  static const line = Color(0xFFD9E2DB);
  static const strongLine = Color(0xFFC4D1C8);
  static const leafTint = Color(0xFFE6F0E9);
  static const amber = Color(0xFF8A5A00);
  static const amberTint = Color(0xFFFFF3CE);
  static const danger = Color(0xFFB42318);
  static const dangerTint = Color(0xFFFCEAE5);
  static const shell = Color(0xFF7A5A47);
  static const flesh = Color(0xFFFBF3E4);
  static const scanBackground = Color(0xFF0E1A15);
  static const scanScrim = Color(0xB30E1A15);
  static const scanHighlight = Color(0xFFA8DB91);

  // After-login workspace: deep leaf sidebar, warm white top bar and soft
  // educational tints for the drying-quality guide.
  static const sidebar = Color(0xFF1D4A36);
  static const sidebarActive = Color(0xFF2D6750);
  static const sidebarInk = Color(0xFFEAF3EC);
  static const oliveLine = Color(0xFFDDE6D9);
  static const warmPaper = Color(0xFFFDFDFB);
  static const wellDriedTint = Color(0xFFE5F1E7);
  static const moderateTint = Color(0xFFFCF0D2);
  static const poorTint = Color(0xFFFBE8E3);
  static const exampleTint = Color(0xFFF2F4EF);
}

/// Shared spacing scale. Keeping gaps on this scale makes every screen line up.
abstract final class KopraSpace {
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 24.0;
  static const xxl = 32.0;
}

/// Shared corner radii. Cards stay modest so the interface does not look like a toy.
abstract final class KopraRadius {
  static const sm = 8.0;
  static const md = 10.0;
  static const lg = 12.0;
  static const xl = 18.0;
  static const xxl = 24.0;
  static const pill = 999.0;
}

/// Responsive breakpoints used by the shell and by two-column page layouts.
abstract final class KopraBreakpoints {
  static const compact = 600.0; // phone
  static const medium = 900.0; // tablet / small laptop: navigation rail
  static const wide =
      1100.0; // enough room for the full 216 px workspace sidebar
}

const Color kopraGreen = KopraPalette.leaf;

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: KopraPalette.leaf,
    brightness: Brightness.light,
  ).copyWith(
    primary: KopraPalette.leaf,
    onPrimary: KopraPalette.paper,
    primaryContainer: KopraPalette.leafTint,
    onPrimaryContainer: KopraPalette.leafDark,
    secondary: KopraPalette.amber,
    onSecondary: KopraPalette.paper,
    secondaryContainer: KopraPalette.amberTint,
    onSecondaryContainer: KopraPalette.ink,
    surface: KopraPalette.paper,
    onSurface: KopraPalette.ink,
    onSurfaceVariant: KopraPalette.muted,
    surfaceContainerLowest: KopraPalette.paper,
    surfaceContainerLow: KopraPalette.canvas,
    surfaceContainer: KopraPalette.surfaceMuted,
    outline: KopraPalette.muted,
    outlineVariant: KopraPalette.line,
    error: KopraPalette.danger,
    errorContainer: KopraPalette.dangerTint,
    onErrorContainer: KopraPalette.danger,
  );
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    visualDensity: VisualDensity.standard,
  );
  const shape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(KopraRadius.md)),
  );

  return base.copyWith(
    scaffoldBackgroundColor: KopraPalette.canvas,
    canvasColor: KopraPalette.canvas,
    splashFactory: InkRipple.splashFactory,
    textTheme: base.textTheme
        .copyWith(
          headlineLarge: const TextStyle(
            fontSize: 34,
            height: 1.15,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.6,
            color: KopraPalette.ink,
          ),
          headlineMedium: const TextStyle(
            fontSize: 27,
            height: 1.2,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.4,
            color: KopraPalette.ink,
          ),
          headlineSmall: const TextStyle(
            fontSize: 22,
            height: 1.25,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.2,
            color: KopraPalette.ink,
          ),
          titleLarge: const TextStyle(
            fontSize: 21,
            height: 1.3,
            fontWeight: FontWeight.w700,
            color: KopraPalette.ink,
          ),
          titleMedium: const TextStyle(
            fontSize: 16,
            height: 1.4,
            fontWeight: FontWeight.w700,
            color: KopraPalette.ink,
          ),
          titleSmall: const TextStyle(
            fontSize: 14,
            height: 1.4,
            fontWeight: FontWeight.w600,
            color: KopraPalette.ink,
          ),
          bodyLarge: const TextStyle(
            fontSize: 16,
            height: 1.55,
            color: KopraPalette.ink,
          ),
          bodyMedium: const TextStyle(
            fontSize: 14,
            height: 1.5,
            color: KopraPalette.ink,
          ),
          bodySmall: const TextStyle(
            fontSize: 12,
            height: 1.5,
            color: KopraPalette.muted,
          ),
          labelLarge: const TextStyle(
            fontSize: 14,
            height: 1.2,
            fontWeight: FontWeight.w700,
          ),
          labelSmall: const TextStyle(
            fontSize: 11,
            height: 1.4,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.8,
            color: KopraPalette.muted,
          ),
        )
        .apply(letterSpacingDelta: 0),
    appBarTheme: const AppBarTheme(
      backgroundColor: KopraPalette.warmPaper,
      foregroundColor: KopraPalette.ink,
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
      elevation: 0,
      scrolledUnderElevation: 0,
      toolbarHeight: 72,
      titleSpacing: 24,
      shape: Border(bottom: BorderSide(color: KopraPalette.line)),
      iconTheme: IconThemeData(color: KopraPalette.ink, size: 22),
      titleTextStyle: TextStyle(
        fontSize: 19,
        fontWeight: FontWeight.w700,
        color: KopraPalette.ink,
      ),
    ),
    inputDecorationTheme: const InputDecorationTheme(
      filled: true,
      fillColor: KopraPalette.paper,
      contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 17),
      labelStyle: TextStyle(color: KopraPalette.muted, fontSize: 14),
      floatingLabelStyle: TextStyle(
        color: KopraPalette.leaf,
        fontWeight: FontWeight.w600,
      ),
      hintStyle: TextStyle(color: KopraPalette.muted, fontSize: 14),
      helperStyle: TextStyle(color: KopraPalette.muted, fontSize: 12),
      helperMaxLines: 2,
      errorStyle: TextStyle(color: KopraPalette.danger, fontSize: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(KopraRadius.md)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(KopraRadius.md)),
        borderSide: BorderSide(color: KopraPalette.line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(KopraRadius.md)),
        borderSide: BorderSide(color: KopraPalette.leaf, width: 1.6),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(KopraRadius.md)),
        borderSide: BorderSide(color: KopraPalette.danger),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(KopraRadius.md)),
        borderSide: BorderSide(color: KopraPalette.danger, width: 1.6),
      ),
      prefixIconColor: KopraPalette.muted,
      suffixIconColor: KopraPalette.muted,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        shape: shape,
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        padding: const EdgeInsets.symmetric(horizontal: 20),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 48),
        shape: shape,
        side: const BorderSide(color: KopraPalette.strongLine),
        foregroundColor: KopraPalette.ink,
        textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        padding: const EdgeInsets.symmetric(horizontal: 16),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: KopraPalette.leaf,
        minimumSize: const Size(0, 44),
        shape: shape,
        textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: KopraPalette.paper,
      surfaceTintColor: Colors.transparent,
      indicatorColor: KopraPalette.leafTint,
      elevation: 0,
      height: 72,
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontSize: 12,
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w700
              : FontWeight.w500,
          color: states.contains(WidgetState.selected)
              ? KopraPalette.leaf
              : KopraPalette.muted,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          size: 22,
          color: states.contains(WidgetState.selected)
              ? KopraPalette.leaf
              : KopraPalette.muted,
        ),
      ),
    ),
    navigationRailTheme: const NavigationRailThemeData(
      backgroundColor: KopraPalette.paper,
      indicatorColor: KopraPalette.leafTint,
      selectedIconTheme: IconThemeData(color: KopraPalette.leaf, size: 22),
      unselectedIconTheme: IconThemeData(color: KopraPalette.muted, size: 22),
      selectedLabelTextStyle: TextStyle(
        color: KopraPalette.leaf,
        fontSize: 12,
        fontWeight: FontWeight.w700,
      ),
      unselectedLabelTextStyle: TextStyle(
        color: KopraPalette.muted,
        fontSize: 12,
        fontWeight: FontWeight.w500,
      ),
      groupAlignment: -0.9,
    ),
    cardTheme: const CardThemeData(
      color: KopraPalette.paper,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(KopraRadius.lg)),
        side: BorderSide(color: KopraPalette.line),
      ),
    ),
    dialogTheme: const DialogThemeData(
      backgroundColor: KopraPalette.paper,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(KopraRadius.lg)),
      ),
      titleTextStyle: TextStyle(
        color: KopraPalette.ink,
        fontSize: 19,
        fontWeight: FontWeight.w700,
      ),
      contentTextStyle: TextStyle(
        color: KopraPalette.ink,
        fontSize: 14,
        height: 1.5,
      ),
    ),
    dividerTheme: const DividerThemeData(
      color: KopraPalette.line,
      thickness: 1,
      space: 24,
    ),
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: KopraPalette.ink,
      actionTextColor: KopraPalette.sunshine,
      contentTextStyle: TextStyle(
        color: KopraPalette.paper,
        fontSize: 14,
        height: 1.35,
      ),
      shape: shape,
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: KopraPalette.leaf,
      linearTrackColor: KopraPalette.leafTint,
    ),
    listTileTheme: const ListTileThemeData(
      iconColor: KopraPalette.leaf,
      textColor: KopraPalette.ink,
      contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: KopraPalette.ink,
        borderRadius: BorderRadius.circular(KopraRadius.sm),
      ),
      textStyle: const TextStyle(
        color: KopraPalette.paper,
        fontSize: 12,
        height: 1.3,
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        foregroundColor: KopraPalette.ink,
        minimumSize: const Size(44, 44),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(KopraRadius.sm)),
        ),
      ),
    ),
    checkboxTheme: CheckboxThemeData(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(4),
      ),
      side: const BorderSide(color: KopraPalette.strongLine),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        selectedBackgroundColor: KopraPalette.leafTint,
        selectedForegroundColor: KopraPalette.leafDark,
        foregroundColor: KopraPalette.ink,
        minimumSize: const Size(0, 44),
        side: const BorderSide(color: KopraPalette.strongLine),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(KopraRadius.md)),
        ),
        textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      ),
    ),
    scrollbarTheme: ScrollbarThemeData(
      thumbColor: WidgetStatePropertyAll(
        KopraPalette.muted.withAlpha(90),
      ),
      radius: const Radius.circular(KopraRadius.pill),
      thickness: const WidgetStatePropertyAll(6),
    ),
  );
}

Color gradeColor(String grade) => switch (grade) {
      'Well-Dried' => KopraPalette.leaf,
      'Moderately Dried' => KopraPalette.amber,
      _ => KopraPalette.danger,
    };

IconData gradeIcon(String grade) => switch (grade) {
      'Well-Dried' => Icons.check_circle_outline_rounded,
      'Moderately Dried' => Icons.wb_sunny_outlined,
      _ => Icons.water_drop_outlined,
    };
