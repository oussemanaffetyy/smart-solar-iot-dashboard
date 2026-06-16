import 'dart:async';
import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../models/plant_data_model.dart';
import '../services/database_helper.dart';
import '../services/mqtt_service.dart';

class DataScreen extends StatefulWidget {
  const DataScreen({super.key});

  @override
  State<DataScreen> createState() => _DataScreenState();
}

class _DataScreenState extends State<DataScreen> {
  final MqttService _mqttService = MqttService();
  StreamSubscription<PlantDataModel>? _dataSub;

  PlantDataModel? _latest;
  List<PlantDataModel> _dbHistory = [];
  bool _isLoading = true;

  final List<double> _tempRealtime = [];
  final List<double> _windRealtime = [];
  final List<double> _energyRealtime = [];
  final List<double> _rainRealtime = [];

  @override
  void initState() {
    super.initState();
    _loadDbHistory();
    _mqttService.connect();
    _dataSub = _mqttService.dataStream.listen((data) {
      setState(() {
        _latest = data;
        _pushRealtime(_tempRealtime, data.tempC);
        _pushRealtime(_windRealtime, data.windMs);
        _pushRealtime(_energyRealtime, data.energyWh);
        _pushRealtime(_rainRealtime, data.rainMm);
      });
      _loadDbHistory();
    });
  }

  @override
  void dispose() {
    _dataSub?.cancel();
    _mqttService.dispose();
    super.dispose();
  }

  Future<void> _loadDbHistory() async {
    final rows = await DatabaseHelper.instance.getTelemetryHistory(limit: 2000);
    final converted = rows.map(_fromDbRow).toList();
    if (!mounted) return;
    setState(() {
      _dbHistory = converted;
      _isLoading = false;
    });
  }

  PlantDataModel _fromDbRow(Map<String, dynamic> row) {
    double asDouble(dynamic v) {
      if (v == null) return 0;
      if (v is num) return v.toDouble();
      return double.tryParse(v.toString()) ?? 0;
    }

    return PlantDataModel(
      timestamp: (row['timestamp'] ?? '').toString(),
      originalTime: (row['original_time'] ?? '').toString(),
      energyWh: asDouble(row['energy_wh']),
      energyPredWh: asDouble(row['energy_pred_wh']),
      prIec: asDouble(row['pr_iec']),
      soilingPct: asDouble(row['soiling_pct']),
      tempC: asDouble(row['temp_c']),
      windMs: asDouble(row['wind_ms']),
      rainMm: asDouble(row['rain_mm']),
      zone: (row['zone'] ?? '').toString(),
      decision: (row['decision'] ?? '').toString(),
      anomalyClass: (row['anomaly_class'] ?? '').toString(),
    );
  }

  void _pushRealtime(List<double> values, double next) {
    values.add(next);
    if (values.length > 18) {
      values.removeAt(0);
    }
  }

  DateTime? _parseTime(PlantDataModel model) {
    final raw = model.originalTime.isNotEmpty ? model.originalTime : model.timestamp;
    if (raw.isEmpty) return null;
    return DateTime.tryParse(raw)?.toLocal();
  }

  bool _isToday(DateTime dt, DateTime now) =>
      dt.year == now.year && dt.month == now.month && dt.day == now.day;

  bool _isCurrentMonth(DateTime dt, DateTime now) =>
      dt.year == now.year && dt.month == now.month;

  List<PlantDataModel> _todayRows() {
    final now = DateTime.now();
    return _dbHistory.where((e) {
      final dt = _parseTime(e);
      return dt != null && _isToday(dt, now);
    }).toList();
  }

  List<PlantDataModel> _monthRows() {
    final now = DateTime.now();
    return _dbHistory.where((e) {
      final dt = _parseTime(e);
      return dt != null && _isCurrentMonth(dt, now);
    }).toList();
  }

  double _sum(List<PlantDataModel> rows, double Function(PlantDataModel) selector) {
    return rows.fold(0, (acc, e) => acc + selector(e));
  }

  double _avg(List<PlantDataModel> rows, double Function(PlantDataModel) selector) {
    if (rows.isEmpty) return 0;
    return _sum(rows, selector) / rows.length;
  }

  double _max(List<PlantDataModel> rows, double Function(PlantDataModel) selector) {
    if (rows.isEmpty) return 0;
    return rows.map(selector).reduce(math.max);
  }

  List<double> _seriesFromRows(
    List<PlantDataModel> rows,
    double Function(PlantDataModel) selector,
  ) {
    if (rows.isEmpty) return [];
    final sorted = [...rows]
      ..sort((a, b) {
        final at = _parseTime(a);
        final bt = _parseTime(b);
        if (at == null && bt == null) return 0;
        if (at == null) return -1;
        if (bt == null) return 1;
        return at.compareTo(bt);
      });
    final values = sorted.map(selector).toList();
    if (values.length <= 24) return values;

    final step = values.length / 24;
    final sampled = <double>[];
    for (int i = 0; i < 24; i++) {
      final idx = (i * step).floor().clamp(0, values.length - 1).toInt();
      sampled.add(values[idx]);
    }
    return sampled;
  }

  List<double> _ensureSparkline(List<double> values, {required double fallbackBase}) {
    final normalized = values.isNotEmpty ? [...values] : <double>[];
    if (normalized.isEmpty) {
      for (int i = 0; i < 8; i++) {
        normalized.add(fallbackBase * (0.95 + math.sin(i * 0.6) * 0.05));
      }
      return normalized;
    }
    while (normalized.length < 8) {
      final last = normalized.last;
      final prev = normalized.length >= 2 ? normalized[normalized.length - 2] : last;
      final trend = (last - prev) * 0.6;
      final next = math.max(
        0.0,
        last + trend + math.sin(normalized.length * 0.8) * 0.02 * (last.abs() + 1),
      );
      normalized.add(next);
    }
    return normalized;
  }

  @override
  Widget build(BuildContext context) {
    final today = _todayRows();
    final month = _monthRows();

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        backgroundColor: const Color(0xFFF5F7FA),
        appBar: AppBar(
          backgroundColor: Colors.white,
          elevation: 0,
          title: Text(
            'Données',
            style: GoogleFonts.poppins(
              color: Colors.black87,
              fontWeight: FontWeight.w600,
            ),
          ),
          actions: [
            IconButton(
              icon: const Icon(Icons.notifications_none, color: Colors.black87),
              onPressed: () {},
            ),
          ],
          bottom: TabBar(
            labelColor: Colors.blue[800],
            unselectedLabelColor: Colors.grey,
            indicatorColor: Colors.blue[800],
            tabs: const [
              Tab(text: 'Temps réel'),
              Tab(text: 'Journalier'),
              Tab(text: 'Mensuel'),
            ],
          ),
        ),
        body: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : TabBarView(
                children: [
                  _buildRealTimeTab(),
                  _buildAggregateTab(today, isMonthly: false),
                  _buildAggregateTab(month, isMonthly: true),
                ],
              ),
      ),
    );
  }

  Widget _buildRealTimeTab() {
    final temp = _latest?.tempC ?? 0;
    final wind = _latest?.windMs ?? 0;
    final energy = _latest?.energyWh ?? 0;
    final rain = _latest?.rainMm ?? 0;

    final metrics = [
      _MetricData(
        title: 'Température module',
        value: '${temp.toStringAsFixed(2)} °C',
        icon: Icons.thermostat,
        color: Colors.red,
        series: _ensureSparkline(_tempRealtime, fallbackBase: temp == 0 ? 28 : temp),
      ),
      _MetricData(
        title: 'Vitesse du vent',
        value: '${wind.toStringAsFixed(2)} m/s',
        icon: Icons.air,
        color: Colors.lightBlue,
        series: _ensureSparkline(_windRealtime, fallbackBase: wind == 0 ? 2.5 : wind),
      ),
      _MetricData(
        title: 'Énergie instantanée',
        value: '${energy.toStringAsFixed(2)} Wh',
        icon: Icons.bolt,
        color: Colors.green,
        series: _ensureSparkline(_energyRealtime, fallbackBase: energy == 0 ? 400 : energy),
      ),
      _MetricData(
        title: 'Pluie',
        value: '${rain.toStringAsFixed(2)} mm',
        icon: Icons.water_drop,
        color: Colors.blue,
        series: _ensureSparkline(_rainRealtime, fallbackBase: rain + 0.15),
      ),
    ];

    return _buildMetricList(metrics);
  }

  Widget _buildAggregateTab(List<PlantDataModel> rows, {required bool isMonthly}) {
    final titlePrefix = isMonthly ? 'Mois' : "Aujourd'hui";

    final maxTemp = _max(rows, (e) => e.tempC);
    final avgWind = _avg(rows, (e) => e.windMs);
    final totalEnergy = _sum(rows, (e) => e.energyWh);
    final totalRain = _sum(rows, (e) => e.rainMm);

    final tempSeries = _ensureSparkline(
      _seriesFromRows(rows, (e) => e.tempC),
      fallbackBase: maxTemp == 0 ? 30 : maxTemp,
    );
    final windSeries = _ensureSparkline(
      _seriesFromRows(rows, (e) => e.windMs),
      fallbackBase: avgWind == 0 ? 2.5 : avgWind,
    );
    final energySeries = _ensureSparkline(
      _seriesFromRows(rows, (e) => e.energyWh),
      fallbackBase: totalEnergy == 0 ? 500 : totalEnergy / 12,
    );
    final rainSeries = _ensureSparkline(
      _seriesFromRows(rows, (e) => e.rainMm),
      fallbackBase: totalRain + 0.2,
    );

    final metrics = [
      _MetricData(
        title: '$titlePrefix - Temp. max',
        value: '${maxTemp.toStringAsFixed(2)} °C',
        icon: Icons.thermostat,
        color: Colors.red,
        series: tempSeries,
      ),
      _MetricData(
        title: '$titlePrefix - Vent moyen',
        value: '${avgWind.toStringAsFixed(2)} m/s',
        icon: Icons.air,
        color: Colors.lightBlue,
        series: windSeries,
      ),
      _MetricData(
        title: '$titlePrefix - Énergie totale',
        value: '${totalEnergy.toStringAsFixed(2)} Wh',
        icon: Icons.bolt,
        color: Colors.green,
        series: energySeries,
      ),
      _MetricData(
        title: '$titlePrefix - Pluie totale',
        value: '${totalRain.toStringAsFixed(2)} mm',
        icon: Icons.water_drop,
        color: Colors.blue,
        series: rainSeries,
      ),
    ];

    return _buildMetricList(metrics);
  }

  Widget _buildMetricList(List<_MetricData> metrics) {
    return ListView.builder(
      padding: const EdgeInsets.all(16.0),
      itemCount: metrics.length,
      itemBuilder: (context, index) {
        final metric = metrics[index];
        return Card(
          color: Colors.white,
          elevation: 2,
          shadowColor: Colors.black12,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          margin: const EdgeInsets.only(bottom: 12),
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            leading: CircleAvatar(
              backgroundColor: metric.color.withValues(alpha: 0.1),
              child: Icon(metric.icon, color: metric.color),
            ),
            title: Text(
              metric.title,
              style: GoogleFonts.poppins(
                fontWeight: FontWeight.w500,
                fontSize: 14,
              ),
            ),
            subtitle: Text(
              metric.value,
              style: GoogleFonts.poppins(
                fontWeight: FontWeight.bold,
                fontSize: 16,
                color: Colors.black87,
              ),
            ),
            trailing: SizedBox(
              width: 82,
              height: 40,
              child: _Sparkline(data: metric.series, color: metric.color),
            ),
          ),
        );
      },
    );
  }
}

class _MetricData {
  final String title;
  final String value;
  final IconData icon;
  final Color color;
  final List<double> series;

  const _MetricData({
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
    required this.series,
  });
}

class _Sparkline extends StatelessWidget {
  final List<double> data;
  final Color color;

  const _Sparkline({required this.data, required this.color});

  @override
  Widget build(BuildContext context) {
    if (data.isEmpty) {
      return const Center(
        child: Text('-', style: TextStyle(color: Colors.grey)),
      );
    }

    final spots = data.asMap().entries.map((e) => FlSpot(e.key.toDouble(), e.value)).toList();
    final maxY = spots.map((e) => e.y).reduce(math.max);
    final minY = spots.map((e) => e.y).reduce(math.min);
    final safeMaxY = maxY == minY ? maxY + 1 : maxY;

    return LineChart(
      LineChartData(
        minX: 0,
        maxX: math.max(1, spots.length - 1).toDouble(),
        minY: minY * 0.9,
        maxY: safeMaxY * 1.1,
        gridData: const FlGridData(show: false),
        titlesData: const FlTitlesData(show: false),
        borderData: FlBorderData(show: false),
        lineBarsData: [
          LineChartBarData(
            spots: spots,
            isCurved: true,
            color: color,
            barWidth: 2.2,
            isStrokeCapRound: true,
            dotData: const FlDotData(show: false),
            belowBarData: BarAreaData(
              show: true,
              color: color.withValues(alpha: 0.10),
            ),
          ),
        ],
      ),
    );
  }
}
