import 'package:shared_preferences/shared_preferences.dart';

/// Process-wide preferences, loaded once before the first frame.
abstract final class Prefs {
  static late SharedPreferences instance;

  static Future<void> init() async {
    instance = await SharedPreferences.getInstance();
  }
}
