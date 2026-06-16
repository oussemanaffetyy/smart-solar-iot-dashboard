import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../models/plant_data_model.dart';

class DatabaseHelper {
  DatabaseHelper._internal();

  static final DatabaseHelper instance = DatabaseHelper._internal();
  Database? _database;

  Future<Database> get database async {
    if (_database != null) {
      return _database!;
    }
    _database = await _initDatabase();
    return _database!;
  }

  Future<Database> _initDatabase() async {
    final appDocDir = await getApplicationDocumentsDirectory();
    final dbPath = p.join(appDocDir.path, 'smart_solar_iot.db');

    return openDatabase(
      dbPath,
      version: 2,
      onCreate: (db, version) async {
        await _createTables(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute('''
            CREATE TABLE IF NOT EXISTS app_config (
              config_key TEXT PRIMARY KEY,
              config_value TEXT NOT NULL,
              updated_at TEXT DEFAULT CURRENT_TIMESTAMP
            )
          ''');
        }
      },
    );
  }

  Future<void> _createTables(Database db) async {
    await db.execute('''
      CREATE TABLE telemetry_data (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        timestamp TEXT NOT NULL,
        original_time TEXT,
        energy_wh REAL,
        energy_pred_wh REAL,
        pr_iec REAL,
        soiling_pct REAL,
        temp_c REAL,
        wind_ms REAL,
        rain_mm REAL,
        zone TEXT,
        decision TEXT,
        anomaly_class TEXT,
        inserted_at TEXT DEFAULT CURRENT_TIMESTAMP,
        UNIQUE(timestamp, original_time, energy_wh, energy_pred_wh, pr_iec, temp_c, wind_ms, zone, anomaly_class)
      )
    ''');

    await db.execute('''
      CREATE TABLE alert_events (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        alert_type TEXT NOT NULL,
        title TEXT NOT NULL,
        description TEXT NOT NULL,
        severity TEXT NOT NULL,
        event_time TEXT NOT NULL,
        zone TEXT,
        anomaly_class TEXT,
        inserted_at TEXT DEFAULT CURRENT_TIMESTAMP,
        UNIQUE(alert_type, title, description, event_time)
      )
    ''');

    await db.execute('''
      CREATE TABLE app_config (
        config_key TEXT PRIMARY KEY,
        config_value TEXT NOT NULL,
        updated_at TEXT DEFAULT CURRENT_TIMESTAMP
      )
    ''');
  }

  Future<int> insertTelemetry(PlantDataModel data) async {
    final db = await database;
    return db.insert('telemetry_data', {
      'timestamp': data.timestamp,
      'original_time': data.originalTime,
      'energy_wh': data.energyWh,
      'energy_pred_wh': data.energyPredWh,
      'pr_iec': data.prIec,
      'soiling_pct': data.soilingPct,
      'temp_c': data.tempC,
      'wind_ms': data.windMs,
      'rain_mm': data.rainMm,
      'zone': data.zone,
      'decision': data.decision,
      'anomaly_class': data.anomalyClass,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
  }

  Future<int> insertAlert({
    required String alertType,
    required String title,
    required String description,
    required String severity,
    required String eventTime,
    String? zone,
    String? anomalyClass,
  }) async {
    final db = await database;
    return db.insert('alert_events', {
      'alert_type': alertType,
      'title': title,
      'description': description,
      'severity': severity,
      'event_time': eventTime,
      'zone': zone,
      'anomaly_class': anomalyClass,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
  }

  Future<List<Map<String, dynamic>>> getTelemetryHistory({int limit = 500}) async {
    final db = await database;
    return db.query(
      'telemetry_data',
      orderBy: "COALESCE(NULLIF(original_time, ''), timestamp) DESC",
      limit: limit,
    );
  }

  Future<List<Map<String, dynamic>>> getAlertEvents({int limit = 300}) async {
    final db = await database;
    return db.query(
      'alert_events',
      orderBy: 'event_time DESC',
      limit: limit,
    );
  }

  Future<List<Map<String, dynamic>>> getAnomalies() async {
    final db = await database;
    return db.query(
      'telemetry_data',
      where: "LOWER(COALESCE(anomaly_class, '')) != ?",
      whereArgs: ['normal'],
      orderBy: "COALESCE(NULLIF(original_time, ''), timestamp) DESC",
    );
  }

  Future<int> getTotalAnomaliesCount() async {
    final db = await database;
    final result = await db.rawQuery(
      "SELECT COUNT(*) AS c FROM telemetry_data WHERE LOWER(COALESCE(anomaly_class, '')) != 'normal'",
    );
    return (result.first['c'] as int?) ?? 0;
  }

  Future<int> getTodayAnomaliesCount() async {
    final db = await database;
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day);
    final end = start.add(const Duration(days: 1));
    final result = await db.rawQuery(
      '''
      SELECT COUNT(*) AS c
      FROM telemetry_data
      WHERE LOWER(COALESCE(anomaly_class, '')) != 'normal'
        AND COALESCE(NULLIF(original_time, ''), timestamp) >= ?
        AND COALESCE(NULLIF(original_time, ''), timestamp) < ?
      ''',
      [start.toIso8601String(), end.toIso8601String()],
    );
    return (result.first['c'] as int?) ?? 0;
  }

  Future<int> getThisWeekAnomaliesCount() async {
    final db = await database;
    final now = DateTime.now();
    final start = DateTime(
      now.year,
      now.month,
      now.day,
    ).subtract(Duration(days: now.weekday - 1));
    final end = start.add(const Duration(days: 7));
    final result = await db.rawQuery(
      '''
      SELECT COUNT(*) AS c
      FROM telemetry_data
      WHERE LOWER(COALESCE(anomaly_class, '')) != 'normal'
        AND COALESCE(NULLIF(original_time, ''), timestamp) >= ?
        AND COALESCE(NULLIF(original_time, ''), timestamp) < ?
      ''',
      [start.toIso8601String(), end.toIso8601String()],
    );
    return (result.first['c'] as int?) ?? 0;
  }

  Future<void> clearAnomalies() async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete(
        'telemetry_data',
        where: "LOWER(COALESCE(anomaly_class, '')) != ?",
        whereArgs: ['normal'],
      );
      await txn.delete(
        'alert_events',
        where: "alert_type = ?",
        whereArgs: ['anomaly'],
      );
    });
  }

  Future<void> clearAllData() async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('telemetry_data');
      await txn.delete('alert_events');
      await txn.delete('app_config');
    });
  }

  Future<void> setConfigValue(String key, String value) async {
    final db = await database;
    await db.insert(
      'app_config',
      {
        'config_key': key,
        'config_value': value,
        'updated_at': DateTime.now().toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<String?> getConfigValue(String key) async {
    final db = await database;
    final rows = await db.query(
      'app_config',
      columns: ['config_value'],
      where: 'config_key = ?',
      whereArgs: [key],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.first['config_value']?.toString();
  }

  Future<void> saveLatestFinancialReport(Map<String, dynamic> data) async {
    await setConfigValue('latest_financial_report', jsonEncode(data));
  }

  Future<Map<String, dynamic>?> getLatestFinancialReport() async {
    final raw = await getConfigValue('latest_financial_report');
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return decoded;
      }
      if (decoded is Map) {
        return decoded.map((k, v) => MapEntry(k.toString(), v));
      }
      return null;
    } catch (_) {
      return null;
    }
  }
}
