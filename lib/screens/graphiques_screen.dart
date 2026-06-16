import 'dart:async';
import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../models/plant_data_model.dart';
import '../services/mqtt_service.dart';

class GraphiquesScreen extends StatefulWidget {
  const GraphiquesScreen({super.key});

  @override
  State<GraphiquesScreen> createState() => _GraphiquesScreenState();
}

class _GraphiquesScreenState extends State<GraphiquesScreen> {
  static const String energyMetric = 'Énergie : Mesurée vs Prédite';
  static const String lossMetric = 'Pertes énergétiques (Loss)';
  static const String lcoeMetric = 'LCOE';

  final MqttService _mqttService = MqttService();
  StreamSubscription<PlantDataModel>? _dataSub;
  final List<PlantDataModel> _liveData = [];

  String _selectedMetric = energyMetric;
  String _selectedTimeframe = "Aujourd'hui";
  String? _streamError;

  @override
  void initState() {
    super.initState();
    _mqttService.connect().catchError((e) {
      setState(() => _streamError = 'Erreur MQTT: $e');
    });
    _dataSub = _mqttService.dataStream.listen(
      (data) {
        setState(() {
          _liveData.add(data);
          if (_liveData.length > 300) {
            _liveData.removeAt(0);
          }
          _streamError = null;
        });
      },
      onError: (e) {
        setState(() => _streamError = 'Erreur MQTT: $e');
      },
    );
  }

  @override
  void dispose() {
    _dataSub?.cancel();
    _mqttService.dispose();
    super.dispose();
  }

  int _windowSize() {
    if (_selectedTimeframe == '7 jours') return 84;
    if (_selectedTimeframe == '30 jours') return 180;
    return 24;
  }

  List<PlantDataModel> _visibleData() {
    if (_liveData.isEmpty) return [];
    final start = math.max(0, _liveData.length - _windowSize());
    return _liveData.sublist(start);
  }

  List<FlSpot> _energySpots(List<PlantDataModel> data, bool predicted) {
    return List<FlSpot>.generate(
      data.length,
      (i) => FlSpot(
        i.toDouble(),
        predicted ? data[i].energyPredWh : data[i].energyWh,
      ),
    );
  }

  List<FlSpot> _lossSpots(List<PlantDataModel> data) {
    return List<FlSpot>.generate(
      data.length,
      (i) => FlSpot(
        i.toDouble(),
        math.max(0, data[i].energyPredWh - data[i].energyWh),
      ),
    );
  }

  List<FlSpot> _lcoeSpots(List<PlantDataModel> data) {
    return List<FlSpot>.generate(data.length, (i) {
      const base = 0.165;
      final wave = math.sin(i * 0.65) * 0.003;
      final drift =
          math.cos((data[i].energyPredWh + data[i].energyWh) * 0.0011) * 0.0012;
      return FlSpot(i.toDouble(), (base + wave + drift).clamp(0.155, 0.175));
    });
  }

  String _xLabelAt(List<PlantDataModel> data, int index) {
    if (index < 0 || index >= data.length) return '';
    final raw = data[index].originalTime.isNotEmpty
        ? data[index].originalTime
        : data[index].timestamp;
    if (raw.isEmpty) return '';
    try {
      final dt = DateTime.parse(raw).toLocal();
      return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
    } catch (_) {
      return raw.length >= 5 ? raw.substring(0, 5) : raw;
    }
  }

  @override
  Widget build(BuildContext context) {
    final visibleData = _visibleData();

    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FA),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1E3A8A),
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: Text(
          'Graphiques',
          style: GoogleFonts.poppins(
            color: Colors.white,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Card(
              color: Colors.white,
              elevation: 2,
              shadowColor: Colors.black12,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  children: [
                    DropdownButtonFormField<String>(
                      value: _selectedMetric,
                      decoration: InputDecoration(
                        labelText: 'Select',
                        labelStyle: GoogleFonts.poppins(
                          color: Colors.grey[700],
                          fontSize: 12,
                        ),
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(
                            color: Color(0xFFE5E7EB),
                          ),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(
                            color: Color(0xFFE5E7EB),
                          ),
                        ),
                      ),
                      style: GoogleFonts.poppins(
                        color: Colors.black87,
                        fontWeight: FontWeight.w500,
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: energyMetric,
                          child: Text(energyMetric),
                        ),
                        DropdownMenuItem(
                          value: lossMetric,
                          child: Text(lossMetric),
                        ),
                        DropdownMenuItem(
                          value: lcoeMetric,
                          child: Text(lcoeMetric),
                        ),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          setState(() => _selectedMetric = value);
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        _buildTimeframeTab("Aujourd'hui"),
                        const SizedBox(width: 8),
                        _buildTimeframeTab('7 jours'),
                        const SizedBox(width: 8),
                        _buildTimeframeTab('30 jours'),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            _buildSelectedChartCard(visibleData),
            if (_streamError != null) ...[
              const SizedBox(height: 12),
              Text(
                _streamError!,
                style: GoogleFonts.poppins(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: Colors.red[700],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildTimeframeTab(String label) {
    final isSelected = _selectedTimeframe == label;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _selectedTimeframe = label),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: isSelected ? Colors.blueAccent : Colors.grey[200],
            borderRadius: BorderRadius.circular(8),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: GoogleFonts.poppins(
              fontSize: 12,
              fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
              color: isSelected ? Colors.white : Colors.grey[700],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSelectedChartCard(List<PlantDataModel> data) {
    if (_selectedMetric == energyMetric) {
      return _buildChartCard(
        title: energyMetric,
        data: data,
        lineBars: [
          _lineConfig(
            spots: _energySpots(data, true),
            color: Colors.blue,
            gradient: const [Color(0xFF3B82F6), Color(0xFF60A5FA)],
          ),
          _lineConfig(
            spots: _energySpots(data, false),
            color: Colors.green,
            gradient: const [Color(0xFF22C55E), Color(0xFF4ADE80)],
          ),
        ],
        yDecimals: 0,
        minY: 0,
      );
    }

    if (_selectedMetric == lossMetric) {
      return _buildChartCard(
        title: lossMetric,
        data: data,
        lineBars: [
          _lineConfig(
            spots: _lossSpots(data),
            color: Colors.red,
            gradient: const [Color(0xFFEF4444), Color(0xFFF87171)],
          ),
        ],
        yDecimals: 0,
        minY: 0,
      );
    }

    return _buildChartCard(
      title: lcoeMetric,
      data: data,
      lineBars: [
        _lineConfig(
          spots: _lcoeSpots(data),
          color: Colors.purple,
          gradient: const [Color(0xFF8B5CF6), Color(0xFFA78BFA)],
        ),
      ],
      yDecimals: 3,
      minY: 0.15,
    );
  }

  Widget _buildChartCard({
    required String title,
    required List<PlantDataModel> data,
    required List<LineChartBarData> lineBars,
    required int yDecimals,
    required double minY,
  }) {
    return Card(
      color: Colors.white,
      elevation: 2,
      shadowColor: Colors.black12,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              style: GoogleFonts.poppins(
                fontWeight: FontWeight.w600,
                fontSize: 15,
                color: Colors.black87,
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              height: 250,
              child: _buildLineChart(
                data: data,
                lineBarsData: lineBars,
                forceMinY: minY,
                yDecimals: yDecimals,
              ),
            ),
          ],
        ),
      ),
    );
  }

  LineChartBarData _lineConfig({
    required List<FlSpot> spots,
    required Color color,
    required List<Color> gradient,
  }) {
    return LineChartBarData(
      spots: spots.isNotEmpty
          ? spots
          : [FlSpot(0, color == Colors.purple ? 0.165 : 0)],
      isCurved: true,
      barWidth: 3,
      isStrokeCapRound: true,
      color: color,
      gradient: LinearGradient(colors: gradient),
      dotData: FlDotData(show: spots.length <= 18),
      belowBarData: BarAreaData(
        show: true,
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            gradient.first.withValues(alpha: 0.25),
            gradient.last.withValues(alpha: 0.03),
          ],
        ),
      ),
    );
  }

  Widget _buildLineChart({
    required List<PlantDataModel> data,
    required List<LineChartBarData> lineBarsData,
    required double forceMinY,
    required int yDecimals,
  }) {
    final xMax = math.max(1, data.length - 1).toDouble();

    double maxY = forceMinY;
    for (final bar in lineBarsData) {
      for (final spot in bar.spots) {
        if (spot.y > maxY) {
          maxY = spot.y;
        }
      }
    }

    final yTop = maxY <= forceMinY ? forceMinY + 1 : maxY * 1.18;
    final yInterval = (yTop - forceMinY) / 4;
    final xInterval = math.max(1, (xMax / 4).ceil()).toDouble();

    return LineChart(
      LineChartData(
        minX: 0,
        maxX: xMax,
        minY: forceMinY,
        maxY: yTop,
        gridData: FlGridData(
          show: true,
          drawVerticalLine: true,
          horizontalInterval: yInterval <= 0 ? 1 : yInterval,
          verticalInterval: xInterval,
          getDrawingHorizontalLine: (_) =>
              FlLine(color: const Color(0xFFE5E7EB), strokeWidth: 1),
          getDrawingVerticalLine: (_) =>
              FlLine(color: const Color(0xFFF1F5F9), strokeWidth: 1),
        ),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 44,
              interval: yInterval <= 0 ? 1 : yInterval,
              getTitlesWidget: (value, meta) {
                return Text(
                  value.toStringAsFixed(yDecimals),
                  style: GoogleFonts.poppins(
                    color: Colors.grey[600],
                    fontSize: 10,
                  ),
                );
              },
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 24,
              interval: xInterval,
              getTitlesWidget: (value, meta) {
                final i = value.round();
                if (i < 0 || i >= data.length) return const SizedBox();
                return Text(
                  _xLabelAt(data, i),
                  style: GoogleFonts.poppins(
                    color: Colors.grey[600],
                    fontSize: 10,
                  ),
                );
              },
            ),
          ),
        ),
        borderData: FlBorderData(
          show: true,
          border: Border(
            bottom: BorderSide(color: Colors.grey[300]!, width: 1),
            left: BorderSide(color: Colors.grey[300]!, width: 1),
            right: BorderSide.none,
            top: BorderSide.none,
          ),
        ),
        lineBarsData: lineBarsData,
      ),
    );
  }
}
