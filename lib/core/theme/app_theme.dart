import 'package:flutter/material.dart';
import 'app_icons.dart';
import 'package:flutter/services.dart';
import 'colors.dart';

/// Light and dark themes built from one [AppPalette]. The app follows the
/// system setting. Controls have no hover, focus, splash or press effects.
class AppTheme {
  static ThemeData get lightTheme => _build(AppPalette.light, Brightness.light);
  static ThemeData get darkTheme => _build(AppPalette.dark, Brightness.dark);

  static ThemeData _build(AppPalette p, Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final base = isDark ? ThemeData.dark() : ThemeData.light();
    final overlay = isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark;

    return ThemeData(
      brightness: brightness,
      extensions: [p],
      highlightColor: Colors.transparent,
      splashColor: Colors.transparent,
      hoverColor: Colors.transparent,
      focusColor: Colors.transparent,
      splashFactory: NoSplash.splashFactory,
      fontFamily: "Figtree",
      primaryColor: p.accentDeep,
      scaffoldBackgroundColor: p.page,
      canvasColor: p.page,
      cardColor: p.card,
      dividerColor: p.separator,
      actionIconTheme: ActionIconThemeData(
        backButtonIconBuilder: (context) => const AppIcon(AppIcons.back),
      ),
      iconTheme: IconThemeData(color: p.textPrimary),
      textTheme: base.textTheme.apply(
        fontFamily: "Figtree",
        bodyColor: p.textPrimary,
        displayColor: p.textPrimary,
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: p.accentInk,
        selectionColor: p.accentInk.withValues(alpha: 0.25),
        selectionHandleColor: p.accentInk,
      ),
      listTileTheme: ListTileThemeData(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        selectedColor: p.accentInk,
        tileColor: Colors.transparent,
        iconColor: p.textPrimary,
        textColor: p.textPrimary,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      colorScheme: ColorScheme(
        brightness: brightness,
        primary: p.accentDeep,
        onPrimary: p.onAccent,
        secondary: p.accentInk,
        onSecondary: p.onAccent,
        error: p.danger,
        onError: p.onAccent,
        surface: p.card,
        onSurface: p.textPrimary,
        onSurfaceVariant: p.textSecondary,
        surfaceContainerHighest: p.fieldOnCard,
        outline: p.separator,
        outlineVariant: p.separator,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: p.page,
        foregroundColor: p.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        systemOverlayStyle: overlay.copyWith(
          statusBarColor: Colors.transparent,
          systemNavigationBarColor: Colors.transparent,
        ),
        titleTextStyle: TextStyle(
          fontFamily: "Figtree",
          color: p.textPrimary,
          fontSize: 18,
          fontWeight: FontWeight.w700,
        ),
      ),
      tabBarTheme: TabBarThemeData(
        indicatorColor: p.accentInk,
        indicatorSize: TabBarIndicatorSize.tab,
        dividerColor: Colors.transparent,
        labelColor: p.accentInk,
        unselectedLabelColor: p.textTertiary,
        overlayColor: WidgetStateProperty.all(Colors.transparent),
        labelStyle: const TextStyle(fontFamily: "Figtree", fontWeight: FontWeight.w600, fontSize: 14),
        unselectedLabelStyle: const TextStyle(fontFamily: "Figtree", fontWeight: FontWeight.w600, fontSize: 14),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: p.accentInk,
          overlayColor: Colors.transparent,
          textStyle: const TextStyle(fontFamily: "Figtree", fontWeight: FontWeight.w600),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: p.fieldOnCard,
        hintStyle: TextStyle(color: p.textTertiary),
        focusedBorder: UnderlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        enabledBorder: UnderlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        border: UnderlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: p.accentDeep,
          foregroundColor: p.onAccent,
          elevation: 0,
          shadowColor: Colors.transparent,
          overlayColor: Colors.transparent,
          minimumSize: const Size(88, 48),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
          textStyle: TextStyle(
            fontFamily: "Figtree",
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: p.accentDeep,
        foregroundColor: p.onAccent,
        elevation: 0,
        focusElevation: 0,
        hoverElevation: 0,
        disabledElevation: 0,
        highlightElevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: p.card,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      dividerTheme: DividerThemeData(color: p.separator, thickness: 1, space: 1),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: p.card,
        modalBackgroundColor: p.card,
        surfaceTintColor: Colors.transparent,
        showDragHandle: false,
        // Sheets span the whole screen on tablets too (Material caps them at 640 otherwise).
        constraints: const BoxConstraints(maxWidth: double.infinity),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: p.card,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        titleTextStyle: TextStyle(
          fontFamily: "Figtree",
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: p.textPrimary,
        ),
        contentTextStyle: TextStyle(fontFamily: "Figtree", fontSize: 14, color: p.textSecondary),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: p.card,
        surfaceTintColor: Colors.transparent,
        elevation: 2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: TextStyle(fontFamily: "Figtree", color: p.textPrimary, fontSize: 14),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: p.textPrimary,
        contentTextStyle: TextStyle(fontFamily: "Figtree", color: p.page),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.all(Colors.white),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? p.accentDeep : p.fieldOnPage,
        ),
        trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
        overlayColor: WidgetStateProperty.all(Colors.transparent),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: p.accentInk),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: p.card,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        headerBackgroundColor: p.card,
        headerForegroundColor: p.textPrimary,
        todayBackgroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? p.accentDeep : Colors.transparent,
        ),
        todayForegroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? p.onAccent : p.accentInk,
        ),
        todayBorder: BorderSide(color: p.accentInk),
        dayStyle: const TextStyle(fontFamily: "Figtree"),
        headerHeadlineStyle: TextStyle(
          fontFamily: "Figtree",
          fontSize: 24,
          fontWeight: FontWeight.w700,
          color: p.textPrimary,
        ),
        headerHelpStyle: TextStyle(
          fontFamily: "Figtree",
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: p.textTertiary,
        ),
        weekdayStyle: TextStyle(fontFamily: "Figtree", fontWeight: FontWeight.w600, color: p.textTertiary),
        dayOverlayColor: WidgetStateProperty.all(Colors.transparent),
        dayBackgroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? p.accentDeep : null,
        ),
        dayForegroundColor: WidgetStateProperty.resolveWith((s) {
          if (s.contains(WidgetState.selected)) return p.onAccent;
          if (s.contains(WidgetState.disabled)) return p.textTertiary.withValues(alpha: 0.5);
          return p.textPrimary;
        }),
        yearBackgroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? p.accentDeep : null,
        ),
        yearForegroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? p.onAccent : p.textPrimary,
        ),
        yearStyle: const TextStyle(fontFamily: "Figtree"),
        dividerColor: p.separator,
        cancelButtonStyle: TextButton.styleFrom(foregroundColor: p.textSecondary),
        confirmButtonStyle: TextButton.styleFrom(foregroundColor: p.accentInk),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: p.fieldOnCard,
          border: UnderlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide.none,
          ),
          enabledBorder: UnderlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide.none,
          ),
          focusedBorder: UnderlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide.none,
          ),
        ),
        // Range picker (full-screen date range selector)
        rangePickerBackgroundColor: p.page,
        rangePickerSurfaceTintColor: Colors.transparent,
        rangePickerElevation: 0,
        rangePickerHeaderBackgroundColor: p.page,
        rangePickerHeaderForegroundColor: p.textPrimary,
        rangePickerHeaderHeadlineStyle: TextStyle(
          fontFamily: "Figtree",
          fontSize: 24,
          fontWeight: FontWeight.w700,
          color: p.textPrimary,
        ),
        rangePickerHeaderHelpStyle: TextStyle(
          fontFamily: "Figtree",
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: p.textTertiary,
        ),
        rangeSelectionBackgroundColor: p.accentInk.withValues(alpha: 0.12),
        rangeSelectionOverlayColor: WidgetStateProperty.all(Colors.transparent),
      ),
    );
  }
}
