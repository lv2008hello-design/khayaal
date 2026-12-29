import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Khayaal’s charcoal, ivory and muted blue design tokens.
class AppTheme {
  AppTheme._();

  // Stitch palette: obsidian, graphite and cobalt.
  static const Color background = Color(0xFF101116);
  static const Color surface = Color(0xFF1B1D22);
  static const Color surfaceElevated = Color(0xFF24262B);
  static const Color surfaceHighlight = Color(0xFF303238);
  static const Color selectedSurface = Color(0xFF292B30);
  static const Color navigationBackground = Color(0xFF131419);
  static const Color primary = Color(0xFF405C80);
  static const Color primarySoft = Color(0xFF9BC2F1);
  static const Color secondary = Color(0xFFD0D0D6);
  static const Color accentWarm = Color(0xFF78ACF0);
  static const Color error = Color(0xFFFF897D);
  static const Color textPrimary = Color(0xFFF5F1E9);
  static const Color textSecondary = Color(0xFFD0D0D6);
  static const Color textMuted = Color(0xFFA6A8B0);
  static const Color divider = Color(0xFF34363D);

  static const LinearGradient heroGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF181A20), Color(0xFF1B1D22), Color(0xFF101116)],
    stops: [0, 0.38, 1],
  );

  static const LinearGradient accentGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF405C80), Color(0xFF22242A)],
  );

  static const TextStyle editorial = TextStyle(
    fontFamily: 'KhayaalSerif', fontSize: 22, color: textPrimary,
    fontWeight: FontWeight.w700, height: 1.2,
  );

  static const TextStyle songTitle = TextStyle(
    fontFamily: 'KhayaalSerif', fontSize: 16, fontWeight: FontWeight.w700,
    color: textPrimary, height: 1.18,
  );
  static const TextStyle songDetails = TextStyle(
    fontFamily: 'KhayaalSerif', fontSize: 13, color: textSecondary, height: 1.25,
  );

  static ThemeData get darkTheme {
    final base = ThemeData(brightness: Brightness.dark, useMaterial3: true, fontFamily: 'KhayaalSerif');
    const colorScheme = ColorScheme.dark(
      primary: primary,
      onPrimary: Colors.white,
      secondary: secondary,
      onSecondary: Colors.black,
      surface: surface,
      onSurface: textPrimary,
      error: error,
      onError: Colors.white,
      outline: divider,
      surfaceContainerHighest: surfaceHighlight,
      surfaceContainerHigh: surfaceElevated,
      surfaceContainer: surface,
      surfaceContainerLow: background,
    );

    return base.copyWith(
      brightness: Brightness.dark,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: background,
      canvasColor: background,
      cardColor: surface,
      dividerColor: divider,
      splashFactory: InkSparkle.splashFactory,
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        foregroundColor: textPrimary,
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.light,
          systemNavigationBarColor: surface,
          systemNavigationBarIconBrightness: Brightness.light,
        ),
        titleTextStyle: TextStyle(
          fontFamily: 'KhayaalSerif',
          color: textPrimary,
          fontSize: 22,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
      ),
      textTheme: base.textTheme.copyWith(
        headlineMedium: const TextStyle(
          color: textPrimary,
          fontSize: 26,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.6,
        ),
        headlineSmall: const TextStyle(
          color: textPrimary,
          fontSize: 22,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.4,
        ),
        titleLarge: const TextStyle(
          color: textPrimary,
          fontSize: 22,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
        ),
        titleMedium: const TextStyle(
          color: textPrimary,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        titleSmall: const TextStyle(
          color: textSecondary,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
        bodyLarge: const TextStyle(color: textPrimary, fontSize: 15),
        bodyMedium: const TextStyle(color: textSecondary, fontSize: 13.5),
        bodySmall: const TextStyle(color: textMuted, fontSize: 12),
        labelLarge: const TextStyle(
          color: textPrimary,
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
        ),
      ).apply(fontFamily: 'KhayaalSerif'),
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: surface,
        selectedItemColor: Colors.white,
        unselectedItemColor: textMuted,
        type: BottomNavigationBarType.fixed,
        elevation: 0,
        showUnselectedLabels: true,
        selectedLabelStyle: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
        unselectedLabelStyle: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w500),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface,
        indicatorColor: selectedSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        height: 66,
        labelTextStyle: WidgetStateProperty.resolveWith((states) => TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: states.contains(WidgetState.selected) ? Colors.white : textSecondary,
        )),
        iconTheme: WidgetStateProperty.resolveWith((states) => IconThemeData(
          color: states.contains(WidgetState.selected) ? Colors.white : textSecondary,
          size: 23,
        )),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: accentWarm,
        inactiveTrackColor: surfaceHighlight,
        thumbColor: textPrimary,
        overlayColor: primary.withValues(alpha: 0.22),
        trackHeight: 4,
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
        overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: surfaceElevated,
        contentTextStyle: const TextStyle(color: textPrimary, fontSize: 13.5),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: surface,
        modalBackgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surfaceElevated,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surfaceElevated,
        hintStyle: const TextStyle(color: textMuted, fontSize: 14),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: divider),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: primary, width: 1.5),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: surfaceElevated,
        selectedColor: selectedSurface,
        side: const BorderSide(color: divider),
        labelStyle: const TextStyle(color: textPrimary, fontSize: 12.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        ),
      ),
    );
  }
}
