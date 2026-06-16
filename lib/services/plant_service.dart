import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/plant_data_model.dart';

class PlantService {
  Future<PlantDataModel> fetchPlantData() async {
    final url = Uri.parse(
      'https://gist.githubusercontent.com/oussemanaffetyy/541321ad1be0b56d3c2c636fcaf16aff/raw/1bb7fe88a11d6cc229994792195add18ce5e3a89/plant_data.json',
    );

    try {
      final response = await http.get(url);

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        return PlantDataModel.fromJson(data);
      } else {
        throw Exception('Failed to load plant data: ${response.statusCode}');
      }
    } catch (e) {
      throw Exception('Error fetching plant data: $e');
    }
  }
}
