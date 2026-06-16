import 'package:shared_preferences/shared_preferences.dart';

class LocationHelper {
  static const String _cityKey = 'city';

  static Future<String> getCity() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_cityKey) ?? 'Tozeur';
  }

  static Future<void> setCity(String city) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_cityKey, city);
  }
}
