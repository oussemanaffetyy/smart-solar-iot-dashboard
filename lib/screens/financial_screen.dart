import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../services/database_helper.dart';
import '../services/mqtt_service.dart';

class FinancialScreen extends StatefulWidget {
  const FinancialScreen({super.key});

  @override
  State<FinancialScreen> createState() => _FinancialScreenState();
}

class _FinancialScreenState extends State<FinancialScreen> {
  final MqttService _mqttService = MqttService();
  final NumberFormat _numberFormat = NumberFormat('#,##0', 'en_US');

  Map<String, dynamic>? _savedFinancialData;
  bool _loadingInitial = true;

  @override
  void initState() {
    super.initState();
    _loadSavedFinancialData();
    _mqttService.connect();
  }

  @override
  void dispose() {
    _mqttService.dispose();
    super.dispose();
  }

  Future<void> _loadSavedFinancialData() async {
    final cached = await DatabaseHelper.instance.getLatestFinancialReport();
    if (!mounted) return;
    setState(() {
      _savedFinancialData = cached;
      _loadingInitial = false;
    });
  }

  double _toDouble(Map<String, dynamic> json, String key) {
    final value = json[key];
    if (value == null) return 0;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString()) ?? 0;
  }

  String _formatLcoe(double v) => '${v.toStringAsFixed(3)} DT/kWh';
  String _formatCurrency(double v) => '${_numberFormat.format(v.round())} DT';
  String _formatPayback(double v) => '${v.toStringAsFixed(1)} ans';
  String _formatCurrencyPerYear(double v) =>
      '${_numberFormat.format(v.round())} DT/an';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FA),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: Text(
          'Analyse financière',
          style: GoogleFonts.poppins(
            color: Colors.black87,
            fontWeight: FontWeight.w600,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.info_outline, color: Colors.black87),
            onPressed: () {},
          ),
        ],
      ),
      body: StreamBuilder<Map<String, dynamic>>(
        stream: _mqttService.financialStream,
        initialData: _savedFinancialData,
        builder: (context, snapshot) {
          final data = snapshot.data ?? _savedFinancialData;

          if (_loadingInitial && data == null) {
            return const Center(child: CircularProgressIndicator());
          }
          if (data == null) {
            return const Center(child: CircularProgressIndicator());
          }

          final lcoeSansSoiling = _toDouble(data, 'lcoe_sans_soiling');
          final van = _toDouble(data, 'van');
          final payback = _toDouble(data, 'payback');
          final economies = _toDouble(data, 'economies_annuelles');
          final capex = _toDouble(data, 'capex');
          final opex = _toDouble(data, 'opex');

          return SingleChildScrollView(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                GridView.count(
                  crossAxisCount: 2,
                  crossAxisSpacing: 16,
                  mainAxisSpacing: 16,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  childAspectRatio: 1.5,
                  children: [
                    _KpiCard(
                      title: 'LCOE',
                      value: lcoeSansSoiling.toStringAsFixed(3),
                      unit: 'DT/kWh',
                      icon: Icons.account_balance_wallet,
                      iconColor: Colors.blue,
                    ),
                    _KpiCard(
                      title: 'VAN (25 ans)',
                      value: _numberFormat.format(van.round()),
                      unit: 'DT',
                      icon: Icons.trending_up,
                      iconColor: Colors.green,
                    ),
                    _KpiCard(
                      title: 'Payback',
                      value: payback.toStringAsFixed(1),
                      unit: 'ans',
                      icon: Icons.timelapse,
                      iconColor: Colors.orange,
                    ),
                    _KpiCard(
                      title: 'Économies annuelles',
                      value: _numberFormat.format(economies.round()),
                      unit: 'DT/an',
                      icon: Icons.savings,
                      iconColor: Colors.purple,
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Card(
                  color: Colors.white,
                  elevation: 2,
                  shadowColor: Colors.black12,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Résumé',
                          style: GoogleFonts.poppins(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: Colors.black87,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'LCOE : ${_formatLcoe(lcoeSansSoiling)}',
                          style: GoogleFonts.poppins(
                            fontSize: 12,
                            color: Colors.black54,
                          ),
                        ),
                        Text(
                          'VAN : ${_formatCurrency(van)}',
                          style: GoogleFonts.poppins(
                            fontSize: 12,
                            color: Colors.black54,
                          ),
                        ),
                        Text(
                          'Payback : ${_formatPayback(payback)}',
                          style: GoogleFonts.poppins(
                            fontSize: 12,
                            color: Colors.black54,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  'Coûts',
                  style: GoogleFonts.poppins(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Colors.black87,
                  ),
                ),
                const SizedBox(height: 16),
                Card(
                  color: Colors.white,
                  elevation: 2,
                  shadowColor: Colors.black12,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      children: [
                        _CostRow(
                          title: 'CAPEX (Initial)',
                          amount: _formatCurrency(capex),
                        ),
                        const Divider(height: 32),
                        _CostRow(
                          title: 'OPEX (Annuel)',
                          amount: _formatCurrencyPerYear(opex),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _KpiCard extends StatelessWidget {
  final String title;
  final String value;
  final String unit;
  final IconData icon;
  final Color iconColor;

  const _KpiCard({
    required this.title,
    required this.value,
    required this.unit,
    required this.icon,
    required this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Colors.white,
      elevation: 2,
      shadowColor: Colors.black12,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(12.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Row(
              children: [
                Icon(icon, color: iconColor, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: GoogleFonts.poppins(
                      color: Colors.grey[700],
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const Spacer(),
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  value,
                  style: GoogleFonts.poppins(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Colors.black87,
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  unit,
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    color: Colors.grey[600],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _CostRow extends StatelessWidget {
  final String title;
  final String amount;

  const _CostRow({required this.title, required this.amount});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          title,
          style: GoogleFonts.poppins(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: Colors.grey[800],
          ),
        ),
        Text(
          amount,
          style: GoogleFonts.poppins(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: Colors.black87,
          ),
        ),
      ],
    );
  }
}
