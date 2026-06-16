import '../models/plant_data_model.dart';

class PlantApiService {
  Future<PlantDataModel> fetchPlantData() async {
    // Simulate a network delay
    await Future.delayed(const Duration(seconds: 1));

    // Placeholder mock data
    return PlantDataModel(
      energyToday: 18.45,
      prRatio: 82.5,
      soiling: 2.35,
      anomaliesCount: 0,
      decisionTitle: 'OK - Monitoring',
      decisionSubtitle: 'Aucun nettoyage',
      timestamp: DateTime.now().toIso8601String(),
      originalTime: DateTime.now().toIso8601String(),
      energyWh: 18.45,
      energyPredWh: 19.10,
      prIec: 82.5,
      soilingPct: 2.35,
      tempC: 30.0,
      windMs: 5.0,
      rainMm: 0.0,
      zone: 'Green',
      decision: 'OK - Monitoring',
      anomalyClass: 'Normal',
    );
  }
}
