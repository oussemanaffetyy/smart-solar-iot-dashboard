import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:intl/intl.dart';
import 'package:lcoe/core/constants.dart';
import 'package:lcoe/models/weather_model.dart';
import 'package:lcoe/models/plant_data_model.dart';
import 'package:lcoe/services/weather_service.dart';
import 'package:lcoe/services/mqtt_service.dart';
import 'package:mqtt_client/mqtt_client.dart';
import 'package:lcoe/core/location_helper.dart';
import 'package:lcoe/screens/graphiques_screen.dart';
import 'package:lcoe/screens/history_screen.dart';
import 'package:lcoe/screens/anomalies_screen.dart';
import 'package:lcoe/screens/financial_screen.dart';
import 'package:lcoe/screens/alerts_screen.dart';
import 'package:lcoe/screens/settings_screen.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  String plantStatus = 'ok';
  int refreshCount = 0;
  final MqttService _mqttService = MqttService();

  // Chart data
  final List<FlSpot> actualEnergySpots = [];
  final List<FlSpot> predictedEnergySpots = [];
  int _pointIndex = 0;
  int _selectedIndex = 0;
  StreamSubscription<PlantDataModel>? _dataSub;
  PlantDataModel? latestData;

  // Local notifications
  final FlutterLocalNotificationsPlugin _localNotificationsPlugin =
      FlutterLocalNotificationsPlugin();
  int unreadNotifications = 0;

  @override
  void initState() {
    super.initState();
    _initLocalNotifications();

    _mqttService.connect().catchError((e) {
      print('MQTT connect error: $e');
    });

    _dataSub = _mqttService.dataStream.listen(
      (data) async {
        // Update chart data and status binding
        setState(() {
          latestData = data;
          plantStatus =
              (data.anomalyClass.toLowerCase() == 'normal' ||
                  data.zone.toLowerCase() == 'vert')
              ? 'ok'
              : (data.zone.toLowerCase());
          final x = _pointIndex.toDouble();
          actualEnergySpots.add(FlSpot(x, data.energyWh));
          predictedEnergySpots.add(FlSpot(x, data.energyPredWh));
          _pointIndex++;
          if (actualEnergySpots.length > 20) actualEnergySpots.removeAt(0);
          if (predictedEnergySpots.length > 20)
            predictedEnergySpots.removeAt(0);
        });

        // Trigger local notification & badge for critical cleaning decisions
        try {
          final zoneLower = data.zone.toLowerCase();
          final decisionLower = data.decision.toLowerCase();
          if (zoneLower == 'rouge' || decisionLower.contains('nettoyer')) {
            unreadNotifications++;
            await _showLocalCleaningAlert();
            // update app state to show badge
            setState(() {});
          }
        } catch (e) {
          print('Notification trigger error: $e');
        }
      },
      onError: (e) {
        print('MQTT stream subscription error: $e');
      },
    );
  }

  @override
  void dispose() {
    _dataSub?.cancel();
    _mqttService.dispose();
    super.dispose();
  }

  Future<void> _initLocalNotifications() async {
    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const iosInit = DarwinInitializationSettings();
    const settings = InitializationSettings(android: androidInit, iOS: iosInit);
    try {
      await _localNotificationsPlugin.initialize(settings);
    } catch (e) {
      print('Local notifications init error: $e');
    }
  }

  Future<void> _showLocalCleaningAlert() async {
    const androidDetails = AndroidNotificationDetails(
      'cleaning_alerts',
      'Cleaning Alerts',
      channelDescription: 'Alerts for cleaning decisions',
      importance: Importance.max,
      priority: Priority.high,
      ticker: 'ticker',
    );
    const iosDetails = DarwinNotificationDetails();
    const platform = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    try {
      await _localNotificationsPlugin.show(
        DateTime.now().millisecondsSinceEpoch & 0x7fffffff,
        'Alerte de Nettoyage',
        'Niveau critique atteint. Nettoyage requis.',
        platform,
      );
    } catch (e) {
      print('Failed to show local notification: $e');
    }
  }

  String _formatTimestampString(String rawIso) {
    try {
      if (rawIso.isEmpty) return '';
      final dt = DateTime.parse(rawIso);
      return DateFormat('dd/MM/yyyy - HH:mm').format(dt.toLocal());
    } catch (e) {
      return rawIso;
    }
  }

  Future<void> _onRefresh() async {
    await Future.delayed(const Duration(milliseconds: 500));
    setState(() {
      refreshCount++;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: _buildAppBar(),
      body: RefreshIndicator(
        onRefresh: _onRefresh,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              StreamBuilder<PlantDataModel>(
                stream: _mqttService.dataStream,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting &&
                      !snapshot.hasData) {
                    return Padding(
                      padding: const EdgeInsets.all(32.0),
                      child: Center(
                        child: Column(
                          children: const [
                            CircularProgressIndicator(),
                            SizedBox(height: 16),
                            Text('En attente des données MQTT...'),
                          ],
                        ),
                      ),
                    );
                  } else if (snapshot.hasError) {
                    return const Padding(
                      padding: EdgeInsets.all(16.0),
                      child: Center(
                        child: Text(
                          'Erreur API',
                          style: TextStyle(color: Colors.red),
                        ),
                      ),
                    );
                  } else if (snapshot.hasData) {
                    final data = snapshot.data!;

                    // compute chart scaling to avoid overlapping axis labels
                    final double actualMax = actualEnergySpots.isNotEmpty
                        ? actualEnergySpots.map((s) => s.y).reduce(math.max)
                        : data.energyWh;
                    final double predictedMax = predictedEnergySpots.isNotEmpty
                        ? predictedEnergySpots.map((s) => s.y).reduce(math.max)
                        : data.energyPredWh;
                    final double overallMax = math.max(actualMax, predictedMax);

                    double _niceInterval(double target) {
                      if (target <= 0) return 1.0;
                      final magnitude = math
                          .pow(10, (math.log(target) / math.ln10).floor())
                          .toDouble();
                      final normalized = target / magnitude;
                      double nice;
                      if (normalized < 1.5) {
                        nice = 1;
                      } else if (normalized < 3) {
                        nice = 2;
                      } else if (normalized < 7) {
                        nice = 5;
                      } else {
                        nice = 10;
                      }
                      return nice * magnitude;
                    }

                    final double yInterval = _niceInterval((overallMax) / 4);
                    final double chartMaxY = overallMax + (yInterval * 0.8);

                    String _formatY(double v) {
                      if (v >= 1000) {
                        final double k = v / 1000;
                        return k % 1 == 0
                            ? '${k.toInt()}k'
                            : '${k.toStringAsFixed(1)}k';
                      }
                      return v.toStringAsFixed(0);
                    }

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _StatusCard(
                          status: plantStatus,
                          lastUpdated: _formatTimestampString(
                            data.originalTime.isNotEmpty
                                ? data.originalTime
                                : data.timestamp,
                          ),
                        ),
                        const SizedBox(height: 16),
                        _KpiGrid(data: data),
                        const SizedBox(height: 16),

                        // Energy vs Predicted - Line Chart with modern styling
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(16.0),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Énergie : Mesurée vs Prédite',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 16,
                                  ),
                                ),
                                const SizedBox(height: 16),
                                SizedBox(
                                  height: 220,
                                  child: LineChart(
                                    LineChartData(
                                      gridData: FlGridData(
                                        show: true,
                                        drawHorizontalLine: true,
                                        drawVerticalLine: false,
                                        horizontalInterval: yInterval,
                                        getDrawingHorizontalLine: (value) =>
                                            FlLine(
                                              color: Colors.grey.withOpacity(
                                                0.08,
                                              ),
                                              strokeWidth: 1,
                                            ),
                                      ),
                                      titlesData: FlTitlesData(
                                        leftTitles: AxisTitles(
                                          sideTitles: SideTitles(
                                            showTitles: true,
                                            reservedSize: 60,
                                            interval: yInterval,
                                            getTitlesWidget: (v, meta) =>
                                                Padding(
                                                  padding:
                                                      const EdgeInsets.only(
                                                        right: 6.0,
                                                      ),
                                                  child: Text(
                                                    _formatY(v),
                                                    style: const TextStyle(
                                                      fontSize: 11,
                                                      color: Colors.black45,
                                                    ),
                                                    textAlign: TextAlign.right,
                                                  ),
                                                ),
                                          ),
                                        ),
                                        bottomTitles: AxisTitles(
                                          sideTitles: SideTitles(
                                            showTitles: true,
                                            reservedSize: 30,
                                            interval: 4,
                                            getTitlesWidget: (v, meta) => Text(
                                              v.toInt().toString(),
                                              style: const TextStyle(
                                                fontSize: 11,
                                                color: Colors.black45,
                                              ),
                                            ),
                                          ),
                                        ),
                                        topTitles: AxisTitles(
                                          sideTitles: SideTitles(
                                            showTitles: false,
                                          ),
                                        ),
                                        rightTitles: AxisTitles(
                                          sideTitles: SideTitles(
                                            showTitles: false,
                                          ),
                                        ),
                                      ),
                                      borderData: FlBorderData(show: false),
                                      minY: 0,
                                      maxY: chartMaxY <= 0
                                          ? yInterval * 4
                                          : chartMaxY,
                                      lineBarsData: [
                                        // Actual Energy (Énergie mesurée)
                                        LineChartBarData(
                                          spots: actualEnergySpots.isNotEmpty
                                              ? actualEnergySpots
                                              : [FlSpot(0, data.energyWh)],
                                          isCurved: true,
                                          color: Colors.green.shade600,
                                          barWidth: 3,
                                          isStrokeCapRound: true,
                                          dotData: FlDotData(show: true),
                                          belowBarData: BarAreaData(
                                            show: true,
                                            color: Colors.green.withOpacity(
                                              0.2,
                                            ),
                                          ),
                                        ),
                                        // Predicted Energy (Énergie prédite)
                                        LineChartBarData(
                                          spots: predictedEnergySpots.isNotEmpty
                                              ? predictedEnergySpots
                                              : [FlSpot(0, data.energyPredWh)],
                                          isCurved: true,
                                          color: Colors.blue.shade600,
                                          barWidth: 3,
                                          isStrokeCapRound: true,
                                          dotData: FlDotData(show: true),
                                          belowBarData: BarAreaData(
                                            show: true,
                                            color: Colors.blue.withOpacity(0.2),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 12),
                                Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Container(
                                                width: 12,
                                                height: 12,
                                                decoration: BoxDecoration(
                                                  color: Colors.green.shade600,
                                                  shape: BoxShape.circle,
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              Text(
                                                'Mesuré: ${data.energyWh.toStringAsFixed(2)} Wh',
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.w600,
                                                  fontSize: 13,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.end,
                                        children: [
                                          Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.end,
                                            children: [
                                              Container(
                                                width: 12,
                                                height: 12,
                                                decoration: BoxDecoration(
                                                  color: Colors.blue.shade600,
                                                  shape: BoxShape.circle,
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              Text(
                                                'Prédite: ${data.energyPredWh.toStringAsFixed(2)} Wh',
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.w600,
                                                  fontSize: 13,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),

                        const SizedBox(height: 16),

                        // Weather & Sensors quick row bound to live MQTT values
                        Row(
                          children: [
                            Expanded(
                              child: Card(
                                child: Padding(
                                  padding: const EdgeInsets.all(12),
                                  child: Column(
                                    children: [
                                      const Text(
                                        'Temp (°C)',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: Colors.black54,
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        '${data.tempC.toStringAsFixed(2)}°',
                                        style: const TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Card(
                                child: Padding(
                                  padding: const EdgeInsets.all(12),
                                  child: Column(
                                    children: [
                                      const Text(
                                        'Wind (m/s)',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: Colors.black54,
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        '${data.windMs.toStringAsFixed(2)}',
                                        style: const TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Card(
                                child: Padding(
                                  padding: const EdgeInsets.all(12),
                                  child: Column(
                                    children: [
                                      const Text(
                                        'Soiling (%)',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: Colors.black54,
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        '${data.soilingPct.toStringAsFixed(2)}%',
                                        style: const TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(height: 16),
                        _DecisionCard(data: data, mqttService: _mqttService),
                      ],
                    );
                  }
                  return const SizedBox.shrink();
                },
              ),
              const SizedBox(height: 16),
              _WeatherCard(key: ValueKey(refreshCount)),
              const SizedBox(height: 16),
              const _ShortcutsRow(),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  PreferredSizeWidget _buildAppBar() {
    return AppBar(
      backgroundColor: Colors.transparent,
      elevation: 0,
      leading: IconButton(
        icon: const Icon(Icons.menu, color: Colors.black87),
        onPressed: () {},
      ),
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: const [
              Text(
                'Smart Solar Iot',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: Colors.black87,
                  fontSize: 20,
                ),
              ),
              SizedBox(width: 8),
              Icon(Icons.wb_sunny, color: Colors.orange, size: 20),
            ],
          ),
          const Text(
            'Surveillance intelligente',
            style: TextStyle(fontSize: 12, color: Colors.black54),
          ),
        ],
      ),
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: 8.0),
          child: StreamBuilder<MqttConnectionState>(
            stream: _mqttService.connectionStateStream,
            initialData: MqttConnectionState.disconnected,
            builder: (context, snap) {
              final state = snap.data ?? MqttConnectionState.disconnected;
              Color color;
              String label;
              switch (state) {
                case MqttConnectionState.connected:
                  color = Colors.green;
                  label = 'MQTT';
                  break;
                case MqttConnectionState.connecting:
                  color = Colors.orange;
                  label = 'MQTT…';
                  break;
                default:
                  color = Colors.red;
                  label = 'MQTT';
              }

              return Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    label,
                    style: const TextStyle(color: Colors.black54, fontSize: 12),
                  ),
                  const SizedBox(width: 12),
                  Stack(
                    alignment: Alignment.center,
                    children: [
                      IconButton(
                        icon: const Icon(
                          Icons.notifications_outlined,
                          color: Colors.black87,
                        ),
                        onPressed: () {
                          // Open alerts and reset badge
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const AlertsScreen(),
                            ),
                          );
                          setState(() {
                            unreadNotifications = 0;
                          });
                        },
                      ),
                      Positioned(
                        right: 12,
                        top: 12,
                        child: Container(
                          padding: const EdgeInsets.all(2),
                          decoration: const BoxDecoration(
                            color: Colors.red,
                            shape: BoxShape.circle,
                          ),
                          constraints: const BoxConstraints(
                            minWidth: 16,
                            minHeight: 16,
                          ),
                          child: Text(
                            unreadNotifications > 0
                                ? unreadNotifications.toString()
                                : '',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

class _StatusCard extends StatelessWidget {
  final String status;
  final String lastUpdated;

  const _StatusCard({required this.status, this.lastUpdated = ''});

  Widget _getPlantStatusImage(String status) {
    switch (status.toLowerCase()) {
      case 'dust':
      case 'poussiere':
        return SvgPicture.asset(
          'assets/solar_dust.svg',
          width: 110,
          height: 90,
        );
      case 'offline':
      case 'off':
        return SvgPicture.asset(
          'assets/solar_offline.svg',
          width: 110,
          height: 90,
        );
      case 'ok':
      case 'vert':
      default:
        return SvgPicture.asset(
          'assets/solar_normal.svg',
          width: 110,
          height: 90,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isOk =
        status.toLowerCase() == 'ok' ||
        status.toLowerCase() == 'vert' ||
        status.toLowerCase() == 'normal';
    final badgeColor = isOk ? Colors.green : Colors.orange;
    final badgeLabel = isOk
        ? 'En bon état'
        : (status.isEmpty ? 'À vérifier' : status);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Row(
          children: [
            Expanded(
              flex: 2,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Statut de la centrale',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: badgeColor.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.circle, color: badgeColor, size: 10),
                        const SizedBox(width: 6),
                        Text(
                          badgeLabel,
                          style: TextStyle(
                            color: badgeColor,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    lastUpdated.isEmpty
                        ? ''
                        : 'Dernière mise à jour: $lastUpdated',
                    style: const TextStyle(fontSize: 10, color: Colors.black45),
                  ),
                ],
              ),
            ),
            Expanded(
              flex: 1,
              child: Center(child: _getPlantStatusImage(status)),
            ),
          ],
        ),
      ),
    );
  }
}

class _KpiGrid extends StatelessWidget {
  final PlantDataModel data;

  const _KpiGrid({required this.data});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrow = constraints.maxWidth < 600;
        final kpis = [
          _KpiItem(
            icon: Icons.solar_power,
            title: 'Énergie',
            value: '${data.energyWh.toStringAsFixed(1)} Wh',
            status: 'Mesuré',
            valueColor: Colors.green,
          ),
          _KpiItem(
            icon: Icons.speed,
            title: 'PR (IEC)',
            value: '${data.prIec.toStringAsFixed(1)} %',
            status: 'Performance',
            valueColor: Colors.blue,
          ),
          _KpiItem(
            icon: Icons.opacity,
            value: '${data.soilingPct.toStringAsFixed(1)} %',
            title: 'Soiling',
            status: 'Poussière',
            valueColor: Colors.orange,
          ),
          _KpiItem(
            icon: Icons.warning_amber_rounded,
            title: 'Anomalies',
            value: data.anomalyClass,
            status: data.anomalyClass == 'Normal' ? 'Aucune' : 'À vérifier',
            valueColor: data.anomalyClass == 'Normal'
                ? Colors.green
                : Colors.red,
          ),
        ];

        if (isNarrow) {
          return Column(
            children: [
              Row(
                children: [
                  Expanded(child: kpis[0]),
                  const SizedBox(width: 12),
                  Expanded(child: kpis[1]),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(child: kpis[2]),
                  const SizedBox(width: 12),
                  Expanded(child: kpis[3]),
                ],
              ),
            ],
          );
        } else {
          return Row(
            children: kpis
                .map(
                  (kpi) => Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: kpi,
                    ),
                  ),
                )
                .toList(),
          );
        }
      },
    );
  }
}

class _KpiItem extends StatelessWidget {
  final IconData icon;
  final String title;
  final String value;
  final String status;
  final Color valueColor;

  const _KpiItem({
    required this.icon,
    required this.title,
    required this.value,
    required this.status,
    required this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: Colors.black54, size: 24),
            const SizedBox(height: 12),
            Text(
              title,
              style: const TextStyle(fontSize: 12, color: Colors.black54),
            ),
            const SizedBox(height: 4),
            Text(
              value,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: valueColor,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              status,
              style: const TextStyle(fontSize: 10, color: Colors.black45),
            ),
          ],
        ),
      ),
    );
  }
}

class _EnergyCard extends StatelessWidget {
  final PlantDataModel data;

  const _EnergyCard({required this.data});

  @override
  Widget build(BuildContext context) {
    final progress = data.energyPredWh > 0
        ? (data.energyWh / data.energyPredWh).clamp(0.0, 1.0)
        : 0.0;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Énergie : Mesurée vs Prédite',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Mesurée',
                        style: TextStyle(color: Colors.black54),
                      ),
                      Text(
                        '${data.energyWh.toStringAsFixed(2)} Wh',
                        style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                          color: Colors.green,
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Cible (Prédite)',
                        style: TextStyle(color: Colors.black54),
                      ),
                      Text(
                        '${data.energyPredWh.toStringAsFixed(2)} Wh',
                        style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                          color: Colors.blue,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            LinearProgressIndicator(
              value: progress,
              backgroundColor: Colors.blue.withValues(alpha: 0.2),
              color: Colors.green,
              minHeight: 8,
            ),
          ],
        ),
      ),
    );
  }
}

class _DecisionAndSoilingCards extends StatelessWidget {
  final PlantDataModel data;

  const _DecisionAndSoilingCards({required this.data});

  @override
  Widget build(BuildContext context) {
    // kept for backward compatibility but not used when decision card is preferred
    Color zoneColor;
    IconData zoneIcon;
    switch (data.zone.toLowerCase()) {
      case 'red':
        zoneColor = Colors.red;
        zoneIcon = Icons.error;
        break;
      case 'yellow':
        zoneColor = Colors.orange;
        zoneIcon = Icons.warning;
        break;
      case 'green':
      default:
        zoneColor = Colors.green;
        zoneIcon = Icons.check_circle;
    }

    return Row(
      children: [
        Expanded(
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text(
                    'Décision d\'aujourd\'hui',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: Colors.black54,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: zoneColor.withValues(alpha: 0.1),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(zoneIcon, color: zoneColor, size: 40),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    data.decision.isEmpty ? 'Monitoring' : data.decision,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Zone : ${data.zone}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 10, color: Colors.black54),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Soiling (Poussière)',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: Colors.black54,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '${data.soilingPct.toStringAsFixed(2)} %',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: zoneColor,
                    ),
                  ),
                  const SizedBox(height: 16),
                  LinearProgressIndicator(
                    value: (data.soilingPct / 100).clamp(0.0, 1.0),
                    backgroundColor: zoneColor.withValues(alpha: 0.2),
                    color: zoneColor,
                    minHeight: 8,
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Taux actuel',
                    style: TextStyle(fontSize: 10, color: Colors.black54),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _DecisionCard extends StatelessWidget {
  final PlantDataModel data;
  final MqttService mqttService;

  const _DecisionCard({required this.data, required this.mqttService});

  Color _zoneColor() {
    switch (data.zone.toLowerCase()) {
      case 'rouge':
      case 'red':
        return Colors.red;
      case 'orange':
      case 'yellow':
        return Colors.orange;
      default:
        return Colors.green;
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = _zoneColor();
    return Card(
      elevation: 4,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  'Décision de nettoyage',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: Colors.black87,
                  ),
                ),
                const Spacer(),
                Chip(
                  label: Text(
                    data.zone.toUpperCase(),
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  backgroundColor: color,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              data.decision.isEmpty ? 'Aucune décision' : data.decision,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            _AnimatedRobotButton(
              onPressed: () async {
                try {
                  await mqttService.publishStartCleaning();
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Commande envoyée au robot')),
                  );
                } catch (e) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Erreur envoi commande: $e')),
                  );
                }
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _AnimatedRobotButton extends StatefulWidget {
  final Future<void> Function() onPressed;

  const _AnimatedRobotButton({required this.onPressed});

  @override
  State<_AnimatedRobotButton> createState() => _AnimatedRobotButtonState();
}

class _AnimatedRobotButtonState extends State<_AnimatedRobotButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _slideAnimation;
  bool _isSending = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 380),
    );
    _slideAnimation = Tween<double>(begin: 0, end: 8).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _playTapAnimation() async {
    _controller.repeat(reverse: true);
    await Future.delayed(const Duration(milliseconds: 2400));
    if (!mounted) return;
    _controller.stop();
    _controller.reset();
  }

  Future<void> _handleTap() async {
    if (_isSending) return;
    setState(() => _isSending = true);
    try {
      final animationFuture = _playTapAnimation();
      await widget.onPressed();
      await animationFuture;
    } finally {
      if (mounted) {
        _controller.reset();
        setState(() => _isSending = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: const LinearGradient(
          colors: [Color(0xFF2563EB), Color(0xFF3B82F6)],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF2563EB).withValues(alpha: 0.30),
            blurRadius: 14,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(28),
          onTap: _isSending ? null : _handleTap,
          child: SizedBox(
            height: 54,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AnimatedBuilder(
                    animation: _slideAnimation,
                    builder: (context, child) {
                      return Transform.translate(
                        offset: Offset(_slideAnimation.value, 0),
                        child: child,
                      );
                    },
                    child: Icon(
                      _isSending
                          ? Icons.hourglass_top_rounded
                          : Icons.smart_toy_outlined,
                      color: Colors.white,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    _isSending ? 'ENVOI EN COURS...' : 'DÉMARRER LE ROBOT',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.3,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WeatherCard extends StatefulWidget {
  const _WeatherCard({super.key});

  @override
  State<_WeatherCard> createState() => _WeatherCardState();
}

class _WeatherCardState extends State<_WeatherCard> {
  final WeatherService _weatherService = WeatherService();
  late Future<WeatherModel> _weatherFuture;
  String currentCity = '';

  @override
  void initState() {
    super.initState();
    _loadCityAndWeather();
  }

  Future<void> _loadCityAndWeather() async {
    final city = await LocationHelper.getCity();
    setState(() {
      currentCity = city;
      _weatherFuture = _weatherService.fetchTomorrowWeather(
        AppConstants.openWeatherApiKey,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Météo demain${currentCity.isNotEmpty ? ' ($currentCity)' : ''}',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            if (currentCity.isEmpty)
              const Center(child: CircularProgressIndicator())
            else
              FutureBuilder<WeatherModel>(
                future: _weatherFuture,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(
                      child: Padding(
                        padding: EdgeInsets.all(16.0),
                        child: CircularProgressIndicator(),
                      ),
                    );
                  } else if (snapshot.hasError) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(16.0),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: const [
                            Icon(
                              Icons.error_outline,
                              color: Colors.red,
                              size: 48,
                            ),
                            SizedBox(height: 8),
                            Text(
                              'Erreur API',
                              style: TextStyle(color: Colors.red),
                            ),
                          ],
                        ),
                      ),
                    );
                  } else if (snapshot.hasData) {
                    final weather = snapshot.data!;
                    final rainText = weather.rainAmount == 0.0
                        ? 'Aucune pluie prévue demain'
                        : 'Pluie prévue demain';
                    final rainColor = weather.rainAmount == 0.0
                        ? Colors.green
                        : Colors.blue;

                    return Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            _buildWeatherItem(
                              Icons.water_drop,
                              'Pluie',
                              '${weather.rainAmount.toStringAsFixed(1)} mm',
                              Colors.blue,
                            ),
                            Container(
                              height: 40,
                              width: 1,
                              color: Colors.grey.withValues(alpha: 0.2),
                            ),
                            _buildWeatherItem(
                              Icons.air,
                              'Vent',
                              '${weather.windSpeed.toStringAsFixed(1)} m/s',
                              Colors.grey,
                            ),
                            Container(
                              height: 40,
                              width: 1,
                              color: Colors.grey.withValues(alpha: 0.2),
                            ),
                            _buildWeatherItem(
                              Icons.thermostat,
                              'Température',
                              '${weather.temperature.toStringAsFixed(0)} °C',
                              Colors.orange,
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Center(
                          child: Text(
                            rainText,
                            style: TextStyle(
                              color: rainColor,
                              fontWeight: FontWeight.w500,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    );
                  }
                  return const SizedBox.shrink();
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildWeatherItem(
    IconData icon,
    String label,
    String value,
    Color iconColor,
  ) {
    return Column(
      children: [
        Icon(icon, color: iconColor, size: 24),
        const SizedBox(height: 8),
        Text(
          value,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: const TextStyle(fontSize: 10, color: Colors.black54),
        ),
      ],
    );
  }
}

class _ShortcutsRow extends StatelessWidget {
  const _ShortcutsRow();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Raccourcis',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: Colors.black87,
          ),
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Center(
                child: _buildShortcut(
                  context,
                  Icons.insights,
                  'Graphiques',
                  Colors.blue,
                  const GraphiquesScreen(),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Center(
                child: _buildShortcut(
                  context,
                  Icons.history,
                  'Historique',
                  Colors.orange,
                  const HistoryScreen(),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Center(
                child: _buildShortcut(
                  context,
                  Icons.report_problem,
                  'Anomalies',
                  Colors.purple,
                  const AnomaliesScreen(),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Center(
                child: _buildShortcut(
                  context,
                  Icons.description,
                  'Rapport',
                  Colors.green,
                  const FinancialScreen(),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildShortcut(
    BuildContext context,
    IconData icon,
    String label,
    Color color,
    Widget destination,
  ) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 75,
          height: 75,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (context) => destination),
                );
              },
              child: Center(child: Icon(icon, color: color, size: 32)),
            ),
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: 80,
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12, color: Colors.black87),
          ),
        ),
      ],
    );
  }
}
