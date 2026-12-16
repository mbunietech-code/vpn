import 'package:flutter/material.dart';

const kBlue = Color(0xFF2F7BFF);
const kCyan = Color(0xFF22D3EE);
const kInk = Color(0xFF080C1A);
const kPanel = Color(0xFF111833);
const kLine = Color(0xFF222C52);
const kMuted = Color(0xFF8D98BD);
const kGood = Color(0xFF34D399);
const kWarn = Color(0xFFFBBF24);
const kBad = Color(0xFFFB7185);

ThemeData adminTheme() {
  final scheme = ColorScheme.fromSeed(
          seedColor: kBlue, brightness: Brightness.dark)
      .copyWith(primary: kBlue, secondary: kCyan, surface: kInk, error: kBad);
  final shape =
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
  final field = OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: kLine));

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: kInk,
    appBarTheme: const AppBarTheme(
      backgroundColor: kInk,
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
      titleTextStyle: TextStyle(
          color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800),
    ),
    cardTheme: CardThemeData(
      color: kPanel,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: kLine)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: kPanel,
      indicatorColor: kBlue.withValues(alpha: .25),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: kPanel,
      border: field,
      enabledBorder: field,
    ),
    filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
            minimumSize: const Size(0, 48), shape: shape)),
    outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
            minimumSize: const Size(0, 48),
            shape: shape,
            side: const BorderSide(color: kLine))),
  );
}
