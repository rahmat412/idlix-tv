import 'package:material_ui/material_ui.dart';

abstract final class AppColors {
  static const red = Color(0xFFE50914);
  static const redDark = Color(0xFFB81D24);
  static const cyan = Color(0xFF00ADB5);
  static const green = Color(0xFF4CAF50);
  static const gold = Color(0xFFFFB800);

  static const background = Color(0xFF0E0E12);
  static const surface = Color(0xFF16161E);
  static const surfaceVariant = Color(0xFF22222D);
  static const border = Color(0xFF2A2A38);

  static const text = Colors.white;
  static const textMuted = Color(0xFFAAAAAA);
  static const textDim = Color(0xFF6E6E7A);

  // Television.
  static const tvBackground = Color(0xFF141414);
  static const tvCard = Color(0xFF1F1F1F);
  static const tvGray = Color(0xFF2A2A2A);
}

ThemeData buildTheme({bool tv = false}) {
  final background = tv ? AppColors.tvBackground : AppColors.background;
  final surface = tv ? AppColors.tvCard : AppColors.surface;
  final variant = tv ? AppColors.tvGray : AppColors.surfaceVariant;
  final scheme = ColorScheme.dark(
    primary: AppColors.red,
    onPrimary: AppColors.text,
    primaryContainer: AppColors.redDark,
    onPrimaryContainer: AppColors.text,
    secondary: AppColors.cyan,
    onSecondary: background,
    surface: surface,
    onSurface: AppColors.text,
    surfaceContainerHighest: variant,
    onSurfaceVariant: AppColors.textMuted,
    error: AppColors.red,
  );
  OutlineInputBorder border(Color c) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(8),
    borderSide: BorderSide(color: c),
  );
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(8));
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: background,
    splashFactory: tv ? NoSplash.splashFactory : null,
    appBarTheme: AppBarTheme(
      backgroundColor: background,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: const TextStyle(
        fontSize: 20, fontWeight: FontWeight.bold, color: AppColors.text),
    ),
    cardTheme: CardThemeData(
      color: surface,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: surface,
      titleTextStyle: const TextStyle(
        fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.text),
      contentTextStyle: const TextStyle(fontSize: 14, color: AppColors.textMuted),
    ),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: surface),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(shape: shape)),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: shape,
        foregroundColor: AppColors.text,
        side: const BorderSide(color: AppColors.border),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: AppColors.textMuted)),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: variant,
      labelStyle: const TextStyle(color: AppColors.textDim),
      hintStyle: const TextStyle(color: AppColors.textDim, fontSize: 14),
      border: border(variant),
      enabledBorder: border(variant),
      focusedBorder: border(AppColors.red),
    ),
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.surfaceVariant,
      contentTextStyle: TextStyle(color: AppColors.text),
    ),
  );
}
