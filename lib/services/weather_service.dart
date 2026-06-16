import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/weather_model.dart';
import '../core/location_helper.dart';

class WeatherService {
  Future<WeatherModel> fetchTomorrowWeather(String apiKey) async {
    final location = await LocationHelper.getCity();
    
    // OpenWeatherMap API endpoint for current weather (or forecast)
    // We're using current weather as a simplified placeholder if 5-day forecast isn't fully structured yet.
    // Replace "weather" with "forecast" and parse the relevant day for a true "tomorrow" forecast.
    final url = Uri.parse(
        'https://api.openweathermap.org/data/2.5/weather?q=$location&appid=$apiKey&units=metric&lang=fr');

    try {
      final response = await http.get(url);

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        return WeatherModel.fromJson(data);
      } else {
        throw Exception('Failed to load weather data: ${response.statusCode}');
      }
    } catch (e) {
      throw Exception('Error fetching weather: $e');
    }
  }
}
