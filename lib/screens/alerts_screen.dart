import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../models/plant_data_model.dart';
import '../services/mqtt_service.dart';

class AlertsScreen extends StatefulWidget {
  const AlertsScreen({super.key});

  @override
  State<AlertsScreen> createState() => _AlertsScreenState();
}

class _AlertsScreenState extends State<AlertsScreen> {
  final MqttService _mqttService = MqttService();
  StreamSubscription<PlantDataModel>? _dataSub;

  bool pushNotifications = true;
  final List<_LiveAlert> _alerts = [];
  String? _streamError;

  @override
  void initState() {
    super.initState();
    _mqttService.connect().catchError((e) {
      setState(() => _streamError = 'Erreur MQTT: $e');
    });
    _dataSub = _mqttService.dataStream.listen(
      (data) {
        if (!pushNotifications) return;
        setState(() {
          _appendAlertsFromData(data);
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

  void _appendAlertsFromData(PlantDataModel data) {
    final anomaly = data.anomalyClass.trim();
    final zone = data.zone.trim().toUpperCase();
    final decision = data.decision.trim();
    final formattedTime = _formatTimestamp(data);

    if (anomaly.isNotEmpty && anomaly.toLowerCase() != 'normal') {
      _alerts.insert(
        0,
        _LiveAlert(
          icon: Icons.warning_amber_rounded,
          iconColor: Colors.deepOrange,
          title: 'Anomalie détectée',
          description: 'Classe: $anomaly',
          timestamp: formattedTime,
        ),
      );
    }

    if (zone == 'ROUGE' || zone == 'ORANGE') {
      final levelText = zone == 'ROUGE' ? 'Critique' : 'Surveillance';
      _alerts.insert(
        0,
        _LiveAlert(
          icon: Icons.water_drop_outlined,
          iconColor: zone == 'ROUGE' ? Colors.red : Colors.orange,
          title: 'Alerte soiling / décision',
          description:
              '$levelText (${data.zone})${decision.isNotEmpty ? ' - $decision' : ''}',
          timestamp: formattedTime,
        ),
      );
    }

    if (_alerts.length > 250) {
      _alerts.removeRange(250, _alerts.length);
    }
  }

  String _formatTimestamp(PlantDataModel data) {
    final raw = data.originalTime.isNotEmpty ? data.originalTime : data.timestamp;
    if (raw.isEmpty) return '--';
    try {
      final dt = DateTime.parse(raw).toLocal();
      return '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year} - ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
    } catch (_) {
      return raw;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FA),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: Text(
          'Alertes & Notifications',
          style: GoogleFonts.poppins(
            color: Colors.black87,
            fontWeight: FontWeight.w600,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings, color: Colors.black87),
            onPressed: () {},
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: Card(
              color: Colors.white,
              elevation: 2,
              shadowColor: Colors.black12,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              child: SwitchListTile(
                title: Text(
                  'Notifications push',
                  style: GoogleFonts.poppins(
                    fontWeight: FontWeight.w500,
                  ),
                ),
                subtitle: Text(
                  'Alertes en direct (${_alerts.length})',
                  style: GoogleFonts.poppins(
                    color: Colors.black54,
                    fontSize: 12,
                  ),
                ),
                value: pushNotifications,
                activeColor: Colors.green,
                onChanged: (val) {
                  setState(() {
                    pushNotifications = val;
                  });
                },
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
            child: Text(
              'Alertes actives',
              style: GoogleFonts.poppins(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Colors.black87,
              ),
            ),
          ),
          Expanded(
            child: _alerts.isEmpty
                ? ListView(
                    padding: const EdgeInsets.symmetric(horizontal: 16.0),
                    children: [
                      Card(
                        color: Colors.white,
                        elevation: 2,
                        shadowColor: Colors.black12,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(24.0),
                          child: Center(
                            child: Text(
                              _streamError ?? 'Aucune alerte dynamique pour le moment.',
                              style: GoogleFonts.poppins(
                                color: _streamError == null
                                    ? Colors.grey[600]
                                    : Colors.red[700],
                                fontWeight: FontWeight.w500,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ),
                      ),
                    ],
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 16.0),
                    itemCount: _alerts.length,
                    itemBuilder: (context, index) {
                      final alert = _alerts[index];
                      return _AlertCard(
                        icon: alert.icon,
                        iconColor: alert.iconColor,
                        title: alert.title,
                        subtitle: alert.description,
                        date: alert.timestamp,
                      );
                    },
                  ),
          ),
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: TextButton(
              onPressed: () {},
              child: Text(
                'Voir toutes les alertes',
                style: GoogleFonts.poppins(
                  fontWeight: FontWeight.w600,
                  color: Colors.blue[800],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LiveAlert {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String description;
  final String timestamp;

  const _LiveAlert({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.description,
    required this.timestamp,
  });
}

class _AlertCard extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final String date;

  const _AlertCard({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.date,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Colors.white,
      elevation: 2,
      shadowColor: Colors.black12,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              backgroundColor: iconColor.withValues(alpha: 0.1),
              child: Icon(icon, color: iconColor),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: GoogleFonts.poppins(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: GoogleFonts.poppins(
                      color: Colors.black54,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    date,
                    style: GoogleFonts.poppins(
                      color: Colors.grey,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
