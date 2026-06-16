import 'dart:async';
import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../models/plant_data_model.dart';
import '../services/mqtt_service.dart';

class ChartsScreen extends StatefulWidget {
  const ChartsScreen({super.key});

  @override
  State<ChartsScreen> createState() => _ChartsScreenState();
}

class _ChartsScreenState extends State<ChartsScreen> {
  final MqttService _mqttService = MqttService();
  StreamSubscription<PlantDataModel>? _dataSub;
  final List<PlantDataModel> _liveData = [];

  String selectedMetric = 'Énergie : Mesurée vs Prédite';
  String selectedTimeframe = "Aujourd'hui";
  DateTime? selectedDate;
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
    if (selectedTimeframe == "7 jours") return 84;
    if (selectedTimeframe == "30 jours") return 180;
    return 24;
  }

  List<PlantDataModel> _visibleData() {
    if (_liveData.isEmpty) return [];
    final maxPoints = _windowSize();
    final start = math.max(0, _liveData.length - maxPoints);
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
    return List<FlSpot>.generate(data.length, (i) {
      final loss = math.max(0.0, data[i].energyPredWh - data[i].energyWh);
      return FlSpot(i.toDouble(), loss);
    });
  }

  double _mockedLcoeValue(int index, PlantDataModel data) {
    const base = 0.165;
    final wave = math.sin(index * 0.6) * 0.003;
    final payloadImpact =
        math.cos((data.energyPredWh + data.energyWh) * 0.0012) * 0.0015;
    return (base + wave + payloadImpact).clamp(0.155, 0.175);
  }

  List<FlSpot> _lcoeSpots(List<PlantDataModel> data) {
    return List<FlSpot>.generate(
      data.length,
      (i) => FlSpot(i.toDouble(), _mockedLcoeValue(i, data[i])),
    );
  }

  String _timeLabelAt(List<PlantDataModel> data, int index) {
    if (index < 0 || index >= data.length) return '';
    final raw = data[index].originalTime.isNotEmpty
        ? data[index].originalTime
        : data[index].timestamp;
    if (raw.isEmpty) return '';
    try {
      final dt = DateTime.parse(raw).toLocal();
      return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
    } catch (_) {
      if (raw.length >= 5) return raw.substring(0, 5);
      return raw;
    }
  }

  @override
  Widget build(BuildContext context) {
    final visibleData = _visibleData();
    final measuredSpots = _energySpots(visibleData, false);
    final predictedSpots = _energySpots(visibleData, true);
    final lossSpots = _lossSpots(visibleData);
    final lcoeSpots = _lcoeSpots(visibleData);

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
        actions: [
          IconButton(
            icon: const Icon(Icons.calendar_today, color: Colors.white),
            onPressed: () async {
              final DateTime? picked = await showDatePicker(
                context: context,
                initialDate: selectedDate ?? DateTime.now(),
                firstDate: DateTime(2020),
                lastDate: DateTime(2030),
              );
              if (picked != null && picked != selectedDate) {
                setState(() {
                  selectedDate = picked;
                });
                if (context.mounted) {
                  final formattedDate =
                      '${picked.day.toString().padLeft(2, '0')}/${picked.month.toString().padLeft(2, '0')}/${picked.year}';
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        'Date sélectionnée : $formattedDate',
                        style: GoogleFonts.poppins(),
                      ),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                }
              }
            },
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Top Section (Filters)
            _buildFiltersSection(),
            const SizedBox(height: 24),

            // Chart Section
            _buildChartCard(visibleData, measuredSpots, predictedSpots),
            const SizedBox(height: 24),

            // Bottom Section
            Text(
              'Autres graphiques',
              style: GoogleFonts.poppins(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Colors.black87,
              ),
            ),
            const SizedBox(height: 12),
            _buildOtherGraphsList(visibleData, lossSpots, lcoeSpots),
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

  Widget _buildFiltersSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Dropdown Container
        GestureDetector(
          onTap: () {
            // Simple fake dropdown interaction
            showModalBottomSheet(
              context: context,
              builder: (BuildContext context) {
                return SafeArea(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ListTile(
                        title: Text(
                          'Énergie : Mesurée vs Prédite',
                          style: GoogleFonts.poppins(),
                        ),
                        onTap: () {
                          setState(
                            () =>
                                selectedMetric = 'Énergie : Mesurée vs Prédite',
                          );
                          Navigator.pop(context);
                        },
                      ),
                      ListTile(
                        title: Text(
                          'Puissance instantanée',
                          style: GoogleFonts.poppins(),
                        ),
                        onTap: () {
                          setState(
                            () => selectedMetric = 'Puissance instantanée',
                          );
                          Navigator.pop(context);
                        },
                      ),
                    ],
                  ),
                );
              },
            );
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.grey[300]!),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.02),
                  blurRadius: 4,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  selectedMetric,
                  style: GoogleFonts.poppins(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: Colors.black87,
                  ),
                ),
                const Icon(Icons.keyboard_arrow_down, color: Colors.grey),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        // Timeframe Tabs
        Row(
          children: [
            _buildTimeframeTab("Aujourd'hui"),
            const SizedBox(width: 8),
            _buildTimeframeTab("7 jours"),
            const SizedBox(width: 8),
            _buildTimeframeTab("30 jours"),
          ],
        ),
      ],
    );
  }

  Widget _buildTimeframeTab(String label) {
    final isSelected = selectedTimeframe == label;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          setState(() {
            selectedTimeframe = label;
          });
        },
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
              fontSize: 13,
              fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
              color: isSelected ? Colors.white : Colors.grey[700],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildChartCard(
    List<PlantDataModel> visibleData,
    List<FlSpot> measuredSpots,
    List<FlSpot> predictedSpots,
  ) {
    return Card(
      color: Colors.white,
      elevation: 2,
      shadowColor: Colors.black12,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Legend Above Chart
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _buildLegend(Colors.green, 'Mesurée (Wh)'),
                const SizedBox(width: 24),
                _buildLegend(Colors.blue, 'Prédite (Wh)'),
              ],
            ),
            const SizedBox(height: 24),
            // Line Chart
            SizedBox(
              height: 250,
              child: _buildLineChart(
                data: visibleData,
                lineBarsData: [
                  _lineConfig(
                    spots: predictedSpots,
                    color: Colors.blue,
                    gradient: const [Color(0xFF3B82F6), Color(0xFF60A5FA)],
                  ),
                  _lineConfig(
                    spots: measuredSpots,
                    color: Colors.green,
                    gradient: const [Color(0xFF22C55E), Color(0xFF4ADE80)],
                  ),
                ],
                forceMinY: 0,
                yDecimals: 0,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLegend(Color color, String text) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 8),
        Text(
          text,
          style: GoogleFonts.poppins(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: Colors.grey[800],
          ),
        ),
      ],
    );
  }

  Widget _buildOtherGraphsList(
    List<PlantDataModel> visibleData,
    List<FlSpot> lossSpots,
    List<FlSpot> lcoeSpots,
  ) {
    return Column(
      children: [
        _buildSingleMetricChartCard(
          title: 'Pertes énergétiques',
          lineColor: Colors.red,
          gradient: const [Color(0xFFEF4444), Color(0xFFF87171)],
          spots: lossSpots,
          data: visibleData,
          forceMinY: 0,
          yDecimals: 0,
        ),
        const SizedBox(height: 12),
        _buildSingleMetricChartCard(
          title: 'LCOE',
          lineColor: Colors.purple,
          gradient: const [Color(0xFF8B5CF6), Color(0xFFA78BFA)],
          spots: lcoeSpots,
          data: visibleData,
          forceMinY: 0.15,
          yDecimals: 3,
        ),
      ],
    );
  }

  Widget _buildSingleMetricChartCard({
    required String title,
    required Color lineColor,
    required List<Color> gradient,
    required List<FlSpot> spots,
    required List<PlantDataModel> data,
    required double forceMinY,
    required int yDecimals,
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
            Row(
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: lineColor,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: GoogleFonts.poppins(
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                    color: Colors.black87,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            SizedBox(
              height: 220,
              child: _buildLineChart(
                data: data,
                lineBarsData: [
                  _lineConfig(
                    spots: spots,
                    color: lineColor,
                    gradient: gradient,
                  ),
                ],
                forceMinY: forceMinY,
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
      spots: spots.isNotEmpty ? spots : const [FlSpot(0, 0)],
      isCurved: true,
      barWidth: 3,
      isStrokeCapRound: true,
      color: color,
      gradient: LinearGradient(colors: gradient),
      dotData: FlDotData(
        show: spots.length <= 20,
        getDotPainter: (spot, percent, barData, index) {
          return FlDotCirclePainter(
            radius: 2.8,
            color: color,
            strokeWidth: 1,
            strokeColor: Colors.white,
          );
        },
      ),
      belowBarData: BarAreaData(
        show: true,
        gradient: LinearGradient(
          colors: [
            gradient.first.withValues(alpha: 0.25),
            gradient.last.withValues(alpha: 0.02),
          ],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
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
    for (final line in lineBarsData) {
      for (final spot in line.spots) {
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
              reservedSize: 42,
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
                  _timeLabelAt(data, i),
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
