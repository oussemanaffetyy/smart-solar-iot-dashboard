import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../models/plant_data_model.dart';
import '../services/mqtt_service.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  final MqttService _mqttService = MqttService();
  StreamSubscription<PlantDataModel>? _dataSub;
  final List<PlantDataModel> _historyData = [];
  String? _streamError;
  DateTime? _fromDate;
  DateTime? _toDate;

  @override
  void initState() {
    super.initState();
    _mqttService.connect().catchError((e) {
      setState(() => _streamError = 'Erreur MQTT: $e');
    });
    _dataSub = _mqttService.dataStream.listen(
      (data) {
        setState(() {
          _historyData.insert(0, data);
          if (_historyData.length > 250) {
            _historyData.removeRange(250, _historyData.length);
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

  DateTime? _parseDateTime(PlantDataModel data) {
    final raw = data.originalTime.isNotEmpty ? data.originalTime : data.timestamp;
    if (raw.isEmpty) return null;
    try {
      return DateTime.parse(raw).toLocal();
    } catch (_) {
      return null;
    }
  }

  String _formatDate(PlantDataModel data) {
    final dt = _parseDateTime(data);
    if (dt == null) return '--';
    return '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year}';
  }

  String _formatTime(PlantDataModel data) {
    final dt = _parseDateTime(data);
    if (dt == null) return '--';
    return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}:${dt.second.toString().padLeft(2, '0')}';
  }

  String _formatDateButton(DateTime? value, String fallback) {
    if (value == null) return fallback;
    return '${value.day.toString().padLeft(2, '0')}/${value.month.toString().padLeft(2, '0')}/${value.year}';
  }

  bool _isWithinDateRange(PlantDataModel data) {
    final dt = _parseDateTime(data);
    if (dt == null) return false;
    final day = DateTime(dt.year, dt.month, dt.day);
    final from = _fromDate == null
        ? null
        : DateTime(_fromDate!.year, _fromDate!.month, _fromDate!.day);
    final to = _toDate == null ? null : DateTime(_toDate!.year, _toDate!.month, _toDate!.day);

    if (from != null && day.isBefore(from)) return false;
    if (to != null && day.isAfter(to)) return false;
    return true;
  }

  List<PlantDataModel> _filteredHistory() {
    if (_fromDate == null && _toDate == null) return _historyData;
    return _historyData.where(_isWithinDateRange).toList();
  }

  String _selectedRangeLabel() {
    final from = _formatDateButton(_fromDate, 'N/A');
    final to = _formatDateButton(_toDate, 'N/A');
    if (_fromDate == null && _toDate == null) return 'Toutes les dates';
    return '$from  →  $to';
  }

  Future<void> _pickFromDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _fromDate ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked != null) {
      setState(() {
        _fromDate = picked;
        if (_toDate != null && _toDate!.isBefore(_fromDate!)) {
          _toDate = _fromDate;
        }
      });
    }
  }

  Future<void> _pickToDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _toDate ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked != null) {
      setState(() {
        _toDate = picked;
        if (_fromDate != null && _fromDate!.isAfter(_toDate!)) {
          _fromDate = _toDate;
        }
      });
    }
  }

  Future<void> _exportPdf(List<PlantDataModel> filteredData) async {
    if (filteredData.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Aucune donnée à exporter.')),
      );
      return;
    }

    final doc = pw.Document();
    final headers = ['Date', 'Time', 'Temp', 'Wind', 'Energy', 'PR'];
    final rows = filteredData.map((data) {
      return [
        _formatDate(data),
        _formatTime(data),
        '${data.tempC.toStringAsFixed(2)} °C',
        '${data.windMs.toStringAsFixed(2)} m/s',
        '${data.energyWh.toStringAsFixed(2)} Wh',
        '${data.prIec.toStringAsFixed(2)} %',
      ];
    }).toList();

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(24),
        build: (context) => [
          pw.Text(
            'Historique Smart Solar IoT',
            style: pw.TextStyle(
              fontSize: 20,
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.blue900,
            ),
          ),
          pw.SizedBox(height: 8),
          pw.Text(
            'Plage de dates: ${_selectedRangeLabel()}',
            style: const pw.TextStyle(
              fontSize: 12,
              color: PdfColors.grey700,
            ),
          ),
          pw.SizedBox(height: 6),
          pw.Text(
            'Nombre de lignes: ${filteredData.length}',
            style: const pw.TextStyle(
              fontSize: 11,
              color: PdfColors.grey700,
            ),
          ),
          pw.SizedBox(height: 18),
          pw.TableHelper.fromTextArray(
            headers: headers,
            data: rows,
            border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
            headerStyle: pw.TextStyle(
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.white,
            ),
            headerDecoration: const pw.BoxDecoration(color: PdfColors.blue700),
            cellStyle: const pw.TextStyle(fontSize: 10),
            cellAlignment: pw.Alignment.centerLeft,
            headerAlignment: pw.Alignment.centerLeft,
            rowDecoration: const pw.BoxDecoration(color: PdfColors.white),
          ),
        ],
      ),
    );

    await Printing.layoutPdf(
      onLayout: (format) async => doc.save(),
    );
  }

  Widget _buildDateActionButton({
    required String text,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFE5E7EB)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 16, color: Colors.blue[700]),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  text,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Colors.black87,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final filteredHistory = _filteredHistory();

    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FA),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: Text(
          'Historique ',
          style: GoogleFonts.poppins(
            color: Colors.black87,
            fontWeight: FontWeight.w600,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.search, color: Colors.black87),
            onPressed: () {},
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16.0),
        children: [
          Card(
            color: Colors.white,
            elevation: 2,
            shadowColor: Colors.black12,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
                      ),
          const SizedBox(height: 12),
          Card(
            color: Colors.white,
            elevation: 2,
            shadowColor: Colors.black12,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            child: Padding(
              padding: const EdgeInsets.all(12.0),
              child: Row(
                children: [
                  _buildDateActionButton(
                    text: _formatDateButton(_fromDate, 'From Date'),
                    icon: Icons.date_range_outlined,
                    onTap: _pickFromDate,
                  ),
                  const SizedBox(width: 8),
                  _buildDateActionButton(
                    text: _formatDateButton(_toDate, 'To Date'),
                    icon: Icons.event_outlined,
                    onTap: _pickToDate,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () => _exportPdf(filteredHistory),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF2563EB),
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: const Icon(Icons.picture_as_pdf_outlined, size: 16),
                      label: Text(
                        'Export PDF',
                        style: GoogleFonts.poppins(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            color: Colors.white,
            elevation: 2,
            shadowColor: Colors.black12,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            child: filteredHistory.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(28),
                    child: Center(
                      child: Text(
                        _streamError ?? 'En attente des données MQTT...',
                        style: GoogleFonts.poppins(
                          color: _streamError == null
                              ? Colors.grey[600]
                              : Colors.red[700],
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  )
                : ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: DataTable(
                        headingRowColor: MaterialStatePropertyAll(
                          const Color(0xFFF1F5F9),
                        ),
                        dataRowMinHeight: 48,
                        dataRowMaxHeight: 54,
                        columnSpacing: 24,
                        columns: [
                          DataColumn(
                            label: Text(
                              'Date',
                              style: GoogleFonts.poppins(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          DataColumn(
                            label: Text(
                              'Time',
                              style: GoogleFonts.poppins(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          DataColumn(
                            label: Text(
                              'Temp',
                              style: GoogleFonts.poppins(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          DataColumn(
                            label: Text(
                              'Wind',
                              style: GoogleFonts.poppins(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          DataColumn(
                            label: Text(
                              'Energy',
                              style: GoogleFonts.poppins(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          DataColumn(
                            label: Text(
                              'PR',
                              style: GoogleFonts.poppins(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                        rows: List<DataRow>.generate(filteredHistory.length, (
                          index,
                        ) {
                          final data = filteredHistory[index];
                          return DataRow.byIndex(
                            index: index,
                            color: MaterialStateProperty.resolveWith<Color?>((
                              states,
                            ) {
                              return index.isEven
                                  ? Colors.white
                                  : const Color(0xFFF9FAFB);
                            }),
                            cells: [
                              DataCell(
                                Text(
                                  _formatDate(data),
                                  style: GoogleFonts.poppins(fontSize: 12),
                                ),
                              ),
                              DataCell(
                                Text(
                                  _formatTime(data),
                                  style: GoogleFonts.poppins(fontSize: 12),
                                ),
                              ),
                              DataCell(
                                Text(
                                  '${data.tempC.toStringAsFixed(2)}°C',
                                  style: GoogleFonts.poppins(fontSize: 12),
                                ),
                              ),
                              DataCell(
                                Text(
                                  '${data.windMs.toStringAsFixed(2)} m/s',
                                  style: GoogleFonts.poppins(fontSize: 12),
                                ),
                              ),
                              DataCell(
                                Text(
                                  '${data.energyWh.toStringAsFixed(2)} Wh',
                                  style: GoogleFonts.poppins(fontSize: 12),
                                ),
                              ),
                              DataCell(
                                Text(
                                  '${data.prIec.toStringAsFixed(2)} %',
                                  style: GoogleFonts.poppins(fontSize: 12),
                                ),
                              ),
                            ],
                          );
                        }),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
