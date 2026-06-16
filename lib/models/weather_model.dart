class WeatherModel {
  final double temperature;
  final double windSpeed;
  final double rainAmount;
  final String description;

  WeatherModel({
    required this.temperature,
    required this.windSpeed,
    required this.rainAmount,
    required this.description,
  });

  factory WeatherModel.fromJson(Map<String, dynamic> json) {
    // Parsing from OpenWeatherMap standard response (example)
    return WeatherModel(
      temperature: (json['main']['temp'] as num).toDouble(),
      windSpeed: (json['wind']['speed'] as num).toDouble(),
      rainAmount: json['rain'] != null ? (json['rain']['1h'] ?? json['rain']['3h'] ?? 0.0).toDouble() : 0.0,
      description: json['weather'][0]['description'] as String,
    );
  }
}
