import 'package:flutter/material.dart';
import 'package:mqtt_client/mqtt_client.dart';
import 'package:mqtt_client/mqtt_server_client.dart';
import 'package:google_fonts/google_fonts.dart';
import 'dart:math';
import '../widgets/glass_container.dart';

class ControlScreen extends StatefulWidget {
  const ControlScreen({super.key});

  @override
  State<ControlScreen> createState() => _ControlScreenState();
}

class _ControlScreenState extends State<ControlScreen> {
  late MqttServerClient client;
  bool isConnected = false;
  bool isConnecting = false;
  String statusMessage = 'Déconnecté';

  @override
  void initState() {
    super.initState();
    _setupMqttClient();
  }

  Future<void> _setupMqttClient() async {
    setState(() {
      isConnecting = true;
      statusMessage = 'Connexion en cours...';
    });

    final clientId = 'lcoe_client_${Random().nextInt(10000)}';
    client = MqttServerClient('test.mosquitto.org', clientId);
    client.port = 1883;
    client.keepAlivePeriod = 20;
    client.onDisconnected = onDisconnected;
    client.onConnected = onConnected;

    final connMess = MqttConnectMessage()
        .withClientIdentifier(clientId)
        .startClean()
        .withWillQos(MqttQos.atLeastOnce);
    client.connectionMessage = connMess;

    try {
      await client.connect();
    } catch (e) {
      if (mounted) {
        setState(() {
          isConnected = false;
          isConnecting = false;
          statusMessage = 'Erreur de connexion';
        });
      }
      client.disconnect();
    }
  }

  void onConnected() {
    if (mounted) {
      setState(() {
        isConnected = true;
        isConnecting = false;
        statusMessage = 'Robot en attente';
      });
    }
  }

  void onDisconnected() {
    if (mounted) {
      setState(() {
        isConnected = false;
        isConnecting = false;
        statusMessage = 'Déconnecté';
      });
    }
  }

  void _publishCleanCommand() {
    if (!isConnected) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Veuillez patienter, connexion en cours...', style: GoogleFonts.poppins()),
        ),
      );
      _setupMqttClient();
      return;
    }

    const topic = 'lcoe/control/cleaning';
    final builder = MqttClientPayloadBuilder();
    builder.addString('CLEAN');

    try {
      client.publishMessage(topic, MqttQos.exactlyOnce, builder.payload!);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Commande "NETTOYAGE" envoyée avec succès !', style: GoogleFonts.poppins()),
          backgroundColor: const Color(0xFF8A2BE2),
        ),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Erreur lors de l\'envoi de la commande : $e', style: GoogleFonts.poppins()),
          backgroundColor: Colors.redAccent,
        ),
      );
    }
  }

  @override
  void dispose() {
    client.disconnect();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent, // Le fond global est géré par main.dart
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        title: Text(
          'Contrôle Robot',
          style: GoogleFonts.poppins(
            fontWeight: FontWeight.bold,
            color: Colors.black87,
          ),
        ),
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              GlassContainer(
                onTap: isConnecting ? null : _publishCleanCommand,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF8A2BE2).withValues(alpha: 0.3), // Ombre portée violette douce
                    blurRadius: 25,
                    spreadRadius: 2,
                  )
                ],
                padding: const EdgeInsets.all(50),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isConnecting ? Icons.hourglass_empty : Icons.power_settings_new_rounded,
                      color: const Color(0xFF8A2BE2),
                      size: 64,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      isConnecting ? 'CONNEXION...' : 'DÉMARRER LE\nNETTOYAGE',
                      style: GoogleFonts.poppins(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: const Color(0xFF8A2BE2),
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 40),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  'Statut : $statusMessage',
                  style: GoogleFonts.poppins(
                    fontSize: 16,
                    color: Colors.black87,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
