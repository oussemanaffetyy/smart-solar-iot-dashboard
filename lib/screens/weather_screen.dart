import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../widgets/glass_container.dart';

class WeatherScreen extends StatelessWidget {
  const WeatherScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent, // Le fond global est géré par main.dart
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        title: Text(
          'Météo',
          style: GoogleFonts.poppins(
            fontWeight: FontWeight.bold,
            color: Colors.black87,
          ),
        ),
      ),
      body: Padding(
        padding: const EdgeInsets.only(left: 16.0, right: 16.0, top: 16.0, bottom: 100.0),
        child: Column(
          children: [
            _buildGlassWeatherTile(
              title: 'Température',
              value: '28°C',
              icon: Icons.thermostat_rounded,
              iconColor: Colors.redAccent,
              subtitle: 'Ciel dégagé',
            ),
            const SizedBox(height: 16),
            _buildGlassWeatherTile(
              title: 'Vent',
              value: '12 km/h',
              icon: Icons.air_rounded,
              iconColor: Colors.blueAccent,
              subtitle: 'Direction Nord-Est',
            ),
            const SizedBox(height: 16),
            _buildGlassWeatherTile(
              title: 'Irradiance solaire',
              value: '850 W/m²',
              icon: Icons.wb_sunny_rounded,
              iconColor: Colors.orangeAccent,
              subtitle: 'Ensoleillement optimal',
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGlassWeatherTile({
    required String title,
    required String value,
    required IconData icon,
    required Color iconColor,
    required String subtitle,
  }) {
    return GlassContainer(
      padding: const EdgeInsets.all(20),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: iconColor, size: 32),
          ),
          const SizedBox(width: 20),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: GoogleFonts.poppins(
                    fontSize: 14,
                    color: Colors.black54,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  style: GoogleFonts.poppins(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: Colors.black87,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: GoogleFonts.poppins(
                    fontSize: 13,
                    color: Colors.black54,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
