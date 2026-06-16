class PlantDataModel {
  final String timestamp;
  final String originalTime;
  final double energyWh;
  final double energyPredWh;
  final double prIec;
  final double soilingPct;
  final double tempC;
  final double windMs;
  final double rainMm;
  final String zone;
  final String decision;
  final String anomalyClass;

  PlantDataModel({
    required this.timestamp,
    required this.originalTime,
    required this.energyWh,
    required this.energyPredWh,
    required this.prIec,
    required this.soilingPct,
    required this.tempC,
    required this.windMs,
    required this.rainMm,
    required this.zone,
    required this.decision,
    required this.anomalyClass,
  });

  factory PlantDataModel.fromJson(Map<String, dynamic> json) {
    double _toDouble(dynamic v) {
      if (v == null) return 0.0;
      if (v is num) return v.toDouble();
      if (v is String) return double.tryParse(v) ?? 0.0;
      return 0.0;
    }

    String _toString(dynamic v) => v == null ? '' : v.toString();

    try {
      return PlantDataModel(
        timestamp: _toString(json['timestamp']),
        originalTime: _toString(json['original_time']),
        energyWh: _toDouble(json['energy_wh']),
        energyPredWh: _toDouble(json['energy_pred_wh']),
        prIec: _toDouble(json['pr_iec']),
        soilingPct: _toDouble(json['soiling_pct']),
        tempC: _toDouble(json['temp_c']),
        windMs: _toDouble(json['wind_ms']),
        rainMm: _toDouble(json['rain_mm']),
        zone: _toString(json['zone']),
        decision: _toString(json['decision']),
        anomalyClass: _toString(json['anomaly_class']),
      );
    } catch (e, st) {
      // Defensive fallback with logging
      print('⚠️ PlantDataModel.fromJson exception: $e\n$st');
      return PlantDataModel(
        timestamp: _toString(json['timestamp']),
        originalTime: _toString(json['original_time']),
        energyWh: _toDouble(json['energy_wh']),
        energyPredWh: _toDouble(json['energy_pred_wh']),
        prIec: _toDouble(json['pr_iec']),
        soilingPct: _toDouble(json['soiling_pct']),
        tempC: _toDouble(json['temp_c']),
        windMs: _toDouble(json['wind_ms']),
        rainMm: _toDouble(json['rain_mm']),
        zone: _toString(json['zone']),
        decision: _toString(json['decision']),
        anomalyClass: _toString(json['anomaly_class']),
      );
    }
  }

  Map<String, dynamic> toJson() => {
        'timestamp': timestamp,
        'original_time': originalTime,
        'energy_wh': energyWh,
        'energy_pred_wh': energyPredWh,
        'pr_iec': prIec,
        'soiling_pct': soilingPct,
        'temp_c': tempC,
        'wind_ms': windMs,
        'rain_mm': rainMm,
        'zone': zone,
        'decision': decision,
        'anomaly_class': anomalyClass,
      };

  @override
  String toString() => toJson().toString();
}

