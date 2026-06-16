import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../models/plant_data_model.dart';
import '../services/database_helper.dart';
import '../services/mqtt_service.dart';

class AnomaliesScreen extends StatefulWidget {
  const AnomaliesScreen({super.key});

  @override
  State<AnomaliesScreen> createState() => _AnomaliesScreenState();
}

class _AnomaliesScreenState extends State<AnomaliesScreen> {
  final MqttService _mqttService = MqttService();
  StreamSubscription<PlantDataModel>? _dataSub;

  List<Map<String, dynamic>> _anomalies = [];
  int _total = 0;
  int _today = 0;
  int _thisWeek = 0;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadAnomalies();
    _mqttService.connect();
    _dataSub = _mqttService.dataStream.listen((_) {
      _loadAnomalies();
    });
  }

  @override
  void dispose() {
    _dataSub?.cancel();
    _mqttService.dispose();
    super.dispose();
  }

  Future<void> _loadAnomalies() async {
    final anomalies = await DatabaseHelper.instance.getAnomalies();
    final total = await DatabaseHelper.instance.getTotalAnomaliesCount();
    final today = await DatabaseHelper.instance.getTodayAnomaliesCount();
    final week = await DatabaseHelper.instance.getThisWeekAnomaliesCount();

    if (!mounted) return;
    setState(() {
      _anomalies = anomalies;
      _total = total;
      _today = today;
      _thisWeek = week;
      _loading = false;
    });
  }

  String _formatEventTime(Map<String, dynamic> row) {
    final raw = (row['original_time']?.toString().isNotEmpty == true)
        ? row['original_time'].toString()
        : (row['timestamp']?.toString() ?? '');
    if (raw.isEmpty) return '--';
    try {
      final dt = DateTime.parse(raw).toLocal();
      return '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year} - ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
    } catch (_) {
      return raw;
    }
  }

  Color _severityColor(Map<String, dynamic> row) {
    final zone = (row['zone'] ?? '').toString().toUpperCase();
    if (zone == 'ROUGE') return Colors.red;
    if (zone == 'ORANGE') return Colors.orange;
    return Colors.deepOrange;
  }

  String _severityLabel(Map<String, dynamic> row) {
    final zone = (row['zone'] ?? '').toString().toUpperCase();
    if (zone == 'ROUGE') return 'Critique';
    if (zone == 'ORANGE') return 'Moyenne';
    return 'Info';
  }

  Future<void> _clearAnomalies() async {
    final shouldDelete = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text(
            'Supprimer les anomalies ?',
            style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
          ),
          content: Text(
            'Cette action effacera tout l’historique des anomalies.',
            style: GoogleFonts.poppins(),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text('Annuler', style: GoogleFonts.poppins()),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(context, true),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red,
                foregroundColor: Colors.white,
              ),
              child: Text('Supprimer', style: GoogleFonts.poppins()),
            ),
          ],
        );
      },
    );

    if (shouldDelete != true) return;
    await DatabaseHelper.instance.clearAnomalies();
    await _loadAnomalies();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FA),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: Text(
          'Anomalies',
          style: GoogleFonts.poppins(
            color: Colors.black87,
            fontWeight: FontWeight.w600,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.delete_outline, color: Colors.black87),
            onPressed: _anomalies.isEmpty ? null : _clearAnomalies,
            tooltip: 'Vider les anomalies',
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
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: 16.0,
                  horizontal: 8.0,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _StatItem(label: 'Total', value: _total.toString()),
                    Container(width: 1, height: 40, color: Colors.grey[300]),
                    _StatItem(label: "Aujourd'hui", value: _today.toString()),
                    Container(width: 1, height: 40, color: Colors.grey[300]),
                    _StatItem(
                      label: 'Cette semaine',
                      value: _thisWeek.toString(),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: 16.0,
              vertical: 8.0,
            ),
            child: Text(
              'Dernières anomalies',
              style: GoogleFonts.poppins(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Colors.black87,
              ),
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _anomalies.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(24),
                          decoration: BoxDecoration(
                            color: Colors.green.withValues(alpha: 0.1),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.check_circle_outline,
                            size: 80,
                            color: Colors.green,
                          ),
                        ),
                        const SizedBox(height: 24),
                        Text(
                          'Aucune anomalie détectée.',
                          style: GoogleFonts.poppins(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: Colors.black87,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Tout fonctionne normalement.',
                          style: GoogleFonts.poppins(
                            color: Colors.grey[600],
                            fontSize: 14,
                          ),
                        ),
                        const SizedBox(height: 48),
                      ],
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: _anomalies.length,
                    itemBuilder: (context, index) {
                      final anomaly = _anomalies[index];
                      final anomalyType =
                          (anomaly['anomaly_class'] ?? 'Inconnue').toString();
                      final severityColor = _severityColor(anomaly);
                      return Card(
                        color: Colors.white,
                        elevation: 2,
                        shadowColor: Colors.black12,
                        margin: const EdgeInsets.only(bottom: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(16.0),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              CircleAvatar(
                                backgroundColor: severityColor.withValues(
                                  alpha: 0.12,
                                ),
                                child: Icon(
                                  Icons.warning_amber_rounded,
                                  color: severityColor,
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      anomalyType,
                                      style: GoogleFonts.poppins(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w600,
                                        color: Colors.black87,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Sévérité: ${_severityLabel(anomaly)}',
                                      style: GoogleFonts.poppins(
                                        fontSize: 12,
                                        color: severityColor,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      _formatEventTime(anomaly),
                                      style: GoogleFonts.poppins(
                                        color: Colors.grey[600],
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _StatItem extends StatelessWidget {
  final String label;
  final String value;

  const _StatItem({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value,
          style: GoogleFonts.poppins(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: Colors.black87,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: GoogleFonts.poppins(fontSize: 12, color: Colors.grey[600]),
        ),
      ],
    );
  }
}
