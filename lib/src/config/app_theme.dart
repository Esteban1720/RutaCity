import 'package:flutter/material.dart';

class AppTheme {
  static ThemeData temaPrincipal() {
    return ThemeData(
      brightness: Brightness.light,
      primaryColor: const Color.fromARGB(255, 32, 146, 70),
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color.fromARGB(255, 143, 143, 143),
      ),
    );
  }
}
