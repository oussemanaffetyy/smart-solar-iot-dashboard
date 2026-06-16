import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lcoe/core/location_helper.dart';
import 'package:lcoe/services/mqtt_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  String _currentCity = 'Chargement...';
  final MqttService _mqttService = MqttService();

  @override
  void initState() {
    super.initState();
    _loadCity();
  }

  Future<void> _loadCity() async {
    final city = await LocationHelper.getCity();
    setState(() {
      _currentCity = city;
    });
  }

  Future<void> _showEditCityDialog() async {
    final TextEditingController cityController = TextEditingController(
      text: _currentCity,
    );

    await showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Changer de ville'),
          content: TextField(
            controller: cityController,
            decoration: const InputDecoration(
              hintText: 'Entrez le nom de la ville',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Annuler'),
            ),
            ElevatedButton(
              onPressed: () async {
                final newCity = cityController.text.trim();
                if (newCity.isNotEmpty) {
                  await LocationHelper.setCity(newCity);
                  if (mounted) {
                    Navigator.pop(context);
                    _loadCity();
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Ville enregistrée. Veuillez rafraîchir le tableau de bord.',
                        ),
                      ),
                    );
                  }
                }
              },
              child: const Text('Enregistrer'),
            ),
          ],
        );
      },
    );
  }

  void _showDevSnackBar() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Fonctionnalité en cours de développement'),
      ),
    );
  }

  Future<void> _showMqttConfigurationDialog() async {
    final prefs = await SharedPreferences.getInstance();
    final brokerController = TextEditingController(
      text: prefs.getString(MqttService.brokerPreferenceKey) ??
          'broker.hivemq.com',
    );
    final portController = TextEditingController(
      text: (prefs.getInt(MqttService.portPreferenceKey) ?? 1883).toString(),
    );

    if (!mounted) return;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return Padding(
          padding: EdgeInsets.only(
            left: 16,
            right: 16,
            top: 20,
            bottom: MediaQuery.of(context).viewInsets.bottom + 16,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Configuration MQTT',
                style: GoogleFonts.poppins(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: Colors.black87,
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: brokerController,
                decoration: InputDecoration(
                  labelText: 'Broker URL',
                  hintText: 'broker.hivemq.com',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: portController,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'Port',
                  hintText: '1883',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () async {
                    final broker = brokerController.text.trim().isEmpty
                        ? 'broker.hivemq.com'
                        : brokerController.text.trim();
                    final parsedPort = int.tryParse(portController.text.trim());
                    final port = (parsedPort == null || parsedPort <= 0)
                        ? 1883
                        : parsedPort;

                    await prefs.setString(MqttService.brokerPreferenceKey, broker);
                    await prefs.setInt(MqttService.portPreferenceKey, port);

                    if (!context.mounted) return;
                    Navigator.pop(context);
                    try {
                      await _mqttService.reconnect();
                      if (!mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('MQTT reconnecté: $broker:$port'),
                        ),
                      );
                    } catch (e) {
                      if (!mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('Erreur de reconnexion MQTT: $e'),
                        ),
                      );
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF2563EB),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  child: Text(
                    'Save & Reconnect',
                    style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FA),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: Text(
          'Paramètres',
          style: GoogleFonts.poppins(
            color: Colors.black87,
            fontWeight: FontWeight.w600,
          ),
        ),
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
            child: Column(
              children: [
                _SettingsTile(
                  icon: Icons.info_outline,
                  title: 'Informations de la centrale',
                  onTap: _showDevSnackBar,
                ),
                const Divider(height: 1),
                _SettingsTile(
                  icon: Icons.location_on,
                  title: 'Ville actuelle',
                  trailingText: _currentCity,
                  onTap: _showEditCityDialog,
                ),
                const Divider(height: 1),
                _SettingsTile(
                  icon: Icons.tune,
                  title: 'Seuils & Préférences',
                  onTap: _showDevSnackBar,
                ),
                const Divider(height: 1),
                _SettingsTile(
                  icon: Icons.sensors,
                  title: 'Capteurs & Connexion',
                  onTap: _showMqttConfigurationDialog,
                ),
                const Divider(height: 1),
                _SettingsTile(
                  icon: Icons.straighten,
                  title: 'Unités',
                  onTap: _showDevSnackBar,
                ),
                const Divider(height: 1),
                _SettingsTile(
                  icon: Icons.language,
                  title: 'Langue',
                  trailingText: 'Français',
                  onTap: _showDevSnackBar,
                ),
                const Divider(height: 1),
                _SettingsTile(
                  icon: Icons.help_outline,
                  title: 'À propos',
                  onTap: _showDevSnackBar,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          // Card(
          //   color: Colors.white,
          //   elevation: 2,
          //   shadowColor: Colors.black12,
          //   shape: RoundedRectangleBorder(
          //     borderRadius: BorderRadius.circular(16),
          //   ),
          //   child: ListTile(
          //     leading: const Icon(Icons.logout, color: Colors.red),
          //     title: Text(
          //       'Déconnexion',
          //       style: GoogleFonts.poppins(
          //         color: Colors.red,
          //         fontWeight: FontWeight.w500,
          //       ),
          //     ),
          //     onTap: () {},
          //   ),
          // ),
        ],
      ),
    );
  }
}

class _SettingsTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? trailingText;
  final VoidCallback onTap;

  const _SettingsTile({
    required this.icon,
    required this.title,
    this.trailingText,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon, color: Colors.blue[800]),
      title: Text(
        title,
        style: GoogleFonts.poppins(
          fontWeight: FontWeight.w500,
        ),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (trailingText != null) ...[
            Text(
              trailingText!,
              style: GoogleFonts.poppins(
                color: Colors.grey[600],
              ),
            ),
            const SizedBox(width: 4),
          ],
          const Icon(Icons.chevron_right, color: Colors.grey),
        ],
      ),
      onTap: onTap,
    );
  }
}
