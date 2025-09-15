import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ThemeProvider extends ChangeNotifier {
  // ---- Tema ----
  ThemeMode _themeMode = ThemeMode.light;
  ThemeMode get themeMode => _themeMode;
  bool get isDark => _themeMode == ThemeMode.dark;

  // ---- Dil ----
  Locale? _locale; // null => sistem varsayılanı
  Locale? get locale => _locale; // MaterialApp.locale için
  String get languageCode => _locale?.languageCode ?? 'tr';

  ThemeProvider() {
    _loadTheme();
    _loadLanguage();
  }

  // Tema yükle
  void _loadTheme() async {
    final prefs = await SharedPreferences.getInstance();
    final isDark = prefs.getBool('darkMode') ?? false;
    _themeMode = isDark ? ThemeMode.dark : ThemeMode.light;
    notifyListeners();
  }

  // Tema değiştir
  void toggleTheme(bool isDark) async {
    _themeMode = isDark ? ThemeMode.dark : ThemeMode.light;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('darkMode', isDark);
    notifyListeners();
  }

  // SettingsScreen'deki kullanım için
  void setDark(bool value) => toggleTheme(value);

  // Dil yükle
  Future<void> _loadLanguage() async {
    final prefs = await SharedPreferences.getInstance();
    final code = prefs.getString('language') ?? 'tr';
    _locale = Locale(code);
    notifyListeners();
  }

  // Dil değiştir
  Future<void> setLanguage(String code) async {
    _locale = Locale(code);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('language', code);
    notifyListeners();
  }
}
