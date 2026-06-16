// lib/services/mqtt_service.dart
import 'dart:async';
import 'dart:convert';

import 'package:mqtt_client/mqtt_client.dart';
import 'package:mqtt_client/mqtt_server_client.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/plant_data_model.dart';
import 'database_helper.dart';

class MqttService {
  static const String brokerPreferenceKey = 'mqtt_broker';
  static const String portPreferenceKey = 'mqtt_port';

  String broker;
  int port;
  final String topic;
  final String financialTopic;
  final String clientId;

  MqttServerClient? _client;
  final StreamController<PlantDataModel> _controller =
      StreamController<PlantDataModel>.broadcast();
  final StreamController<Map<String, dynamic>> _financialDataController =
      StreamController<Map<String, dynamic>>.broadcast();
  final StreamController<MqttConnectionState> _connectionStateController =
      StreamController<MqttConnectionState>.broadcast();

  bool _disposed = false;
  int _reconnectAttempt = 0;
  String? _activeBroker;
  int? _activePort;

  MqttService({
    this.broker = 'broker.hivemq.com',
    this.port = 1883,
    this.topic = 'smart_solar_iot/live_data',
    this.financialTopic = 'smart_solar_iot/financial_report',
    String? clientId,
  }) : clientId =
           clientId ??
           'smart_solar_client_${DateTime.now().millisecondsSinceEpoch}' {
    _buildClient();
  }

  Stream<PlantDataModel> get dataStream => _controller.stream;
  Stream<Map<String, dynamic>> get financialStream =>
      _financialDataController.stream;
  Stream<MqttConnectionState> get connectionStateStream =>
      _connectionStateController.stream;

  /// Connects to the broker and subscribes. Retries with exponential backoff
  /// until disposed.
  Future<void> connect() async {
    if (_disposed) return;

    try {
      await _refreshClientConfiguration();
      _connectionStateController.add(MqttConnectionState.connecting);
      await _attemptConnect();
    } catch (_) {
      // start reconnect loop
      _scheduleReconnect();
    }
  }

  Future<void> _attemptConnect() async {
    final client = _client!;
    final connMsg = MqttConnectMessage()
        .withClientIdentifier(client.clientIdentifier!)
        .startClean();
    client.connectionMessage = connMsg;

    final status = await client.connect().timeout(const Duration(seconds: 10));
    // Debug: print connection state (may throw if null; connectionStatus should be set)
    try {
      print('MQTT Connection State: ${client.connectionStatus!.state}');
    } catch (e) {
      print('Unable to read connectionStatus: $e');
    }

    final connState = status?.state;
    if (connState == MqttConnectionState.connected) {
      _reconnectAttempt = 0;
      _connectionStateController.add(MqttConnectionState.connected);
      client.subscribe(topic, MqttQos.atMostOnce);
      if (financialTopic != topic) {
        client.subscribe(financialTopic, MqttQos.atMostOnce);
      }
      client.updates?.listen(
        (messages) async {
          // Detailed debug and processing
          try {
            if (messages == null) return;
            for (final recMess in messages) {
              final payload = recMess.payload as MqttPublishMessage;
              final payloadString = MqttPublishPayload.bytesToStringAsString(
                payload.payload.message,
              );
              final topicName = recMess.topic;

              // RAW payload debug
              print('RAW PAYLOAD RECEIVED: $payloadString');

              try {
                final decoded =
                    jsonDecode(payloadString) as Map<String, dynamic>;
                if (topicName == financialTopic) {
                  if (!_financialDataController.isClosed) {
                    _financialDataController.add(decoded);
                  }
                  await _persistFinancialPayload(decoded);
                  continue;
                }

                if (topicName == topic) {
                  final model = PlantDataModel.fromJson(decoded);
                  await _persistIncomingPayload(model);
                  if (!_controller.isClosed) _controller.add(model);
                }
              } catch (e) {
                // JSON parsing or model conversion error
                print('MQTT OR JSON ERROR: $e');
                if (!_controller.isClosed) _controller.addError(e);
              }
            }
          } catch (e) {
            print('MQTT processing error: $e');
            if (!_controller.isClosed) _controller.addError(e);
          }
        },
        onError: (e) {
          print('MQTT stream error: $e');
          if (!_controller.isClosed) _controller.addError(e);
        },
      );
    } else {
      _connectionStateController.add(MqttConnectionState.disconnected);
      client.disconnect();
      throw Exception('MQTT connection failed: ${connState ?? 'null'}');
    }
  }

  void _scheduleReconnect() {
    if (_disposed) return;
    _reconnectAttempt++;
    final maxDelay = 60; // seconds
    final backoff = (1 << (_reconnectAttempt.clamp(0, 6)))
        .toDouble() // exponential
        .clamp(1.0, maxDelay.toDouble())
        .toInt();
    final delaySeconds =
        backoff + (DateTime.now().millisecond % 3); // small jitter

    Future.delayed(Duration(seconds: delaySeconds), () async {
      if (_disposed) return;
      try {
        _connectionStateController.add(MqttConnectionState.connecting);
        await _attemptConnect();
      } catch (_) {
        _scheduleReconnect();
      }
    });
  }

  void _onMessage(List<MqttReceivedMessage<MqttMessage>>? messages) {
    if (messages == null) return;
    for (final recMess in messages) {
      try {
        final payload = recMess.payload as MqttPublishMessage;
        final messageString = MqttPublishPayload.bytesToStringAsString(
          payload.payload.message,
        );
        final topicName = recMess.topic;
        final decoded = jsonDecode(messageString) as Map<String, dynamic>;
        if (topicName == financialTopic) {
          if (!_financialDataController.isClosed) {
            _financialDataController.add(decoded);
          }
          _persistFinancialPayload(decoded);
          continue;
        }
        if (topicName == topic) {
          final model = PlantDataModel.fromJson(decoded);
          _persistIncomingPayload(model);
          if (!_controller.isClosed) _controller.add(model);
        }
      } catch (e) {
        if (!_controller.isClosed) _controller.addError(e);
      }
    }
  }

  Future<void> _persistIncomingPayload(PlantDataModel data) async {
    try {
      await DatabaseHelper.instance.insertTelemetry(data);

      final normalizedAnomaly = data.anomalyClass.trim().toLowerCase();
      if (normalizedAnomaly.isNotEmpty && normalizedAnomaly != 'normal') {
        await DatabaseHelper.instance.insertAlert(
          alertType: 'anomaly',
          title: 'Anomalie détectée',
          description: 'Classe: ${data.anomalyClass}',
          severity: _severityFromZone(data.zone),
          eventTime: data.originalTime.isNotEmpty
              ? data.originalTime
              : data.timestamp,
          zone: data.zone,
          anomalyClass: data.anomalyClass,
        );
      }

      final zone = data.zone.trim().toUpperCase();
      if (zone == 'ROUGE' || zone == 'ORANGE') {
        await DatabaseHelper.instance.insertAlert(
          alertType: 'decision',
          title: 'Alerte soiling / décision',
          description: data.decision.isNotEmpty
              ? data.decision
              : 'Niveau ${data.zone} détecté',
          severity: _severityFromZone(zone),
          eventTime: data.originalTime.isNotEmpty
              ? data.originalTime
              : data.timestamp,
          zone: data.zone,
          anomalyClass: data.anomalyClass,
        );
      }
    } catch (e) {
      print('SQLite persistence error: $e');
    }
  }

  Future<void> _persistFinancialPayload(Map<String, dynamic> data) async {
    try {
      await DatabaseHelper.instance.saveLatestFinancialReport(data);
    } catch (e) {
      print('SQLite financial persistence error: $e');
    }
  }

  String _severityFromZone(String zoneRaw) {
    final zone = zoneRaw.trim().toUpperCase();
    if (zone == 'ROUGE') return 'high';
    if (zone == 'ORANGE') return 'medium';
    return 'low';
  }

  void _onConnected() {
    if (!_connectionStateController.isClosed) {
      _connectionStateController.add(MqttConnectionState.connected);
    }
  }

  void _onDisconnected() {
    if (_disposed) return;
    if (!_connectionStateController.isClosed) {
      _connectionStateController.add(MqttConnectionState.disconnected);
    }
    // try to reconnect
    _scheduleReconnect();
  }

  void _onSubscribed(String topic) {
    // subscribed
  }

  /// Publish a JSON payload to the given topic. Ensures connection when possible.
  Future<void> publish(
    String topic,
    Map<String, dynamic> payloadJson, {
    MqttQos qos = MqttQos.atLeastOnce,
  }) async {
    final builder = MqttClientPayloadBuilder();
    builder.addString(jsonEncode(payloadJson));
    try {
      if (_client?.connectionStatus?.state != MqttConnectionState.connected) {
        await connect();
      }
      final bytes = builder.payload;
      if (bytes == null) {
        throw Exception('Empty payload');
      }
      _client?.publishMessage(topic, qos, bytes);
      print('Published to $topic: ${jsonEncode(payloadJson)}');
    } catch (e) {
      print('MQTT publish error: $e');
      rethrow;
    }
  }

  /// Convenience helper to start the cleaning robot
  Future<void> publishStartCleaning() async {
    const cmdTopic = 'smart_solar_iot/commands/robot';
    final payload = {'action': 'start_cleaning', 'triggered_by': 'manual_app'};
    await publish(cmdTopic, payload, qos: MqttQos.atLeastOnce);
  }

  Future<void> disconnect() async {
    await _disconnectClient(markDisposed: true);
  }

  Future<void> reconnect() async {
    _disposed = false;
    _reconnectAttempt = 0;
    await _disconnectClient(markDisposed: false);
    await _refreshClientConfiguration(forceRebuild: true);
    await connect();
  }

  Future<void> dispose() async {
    _disposed = true;
    await _disconnectClient(markDisposed: true);
    await _controller.close();
    await _financialDataController.close();
    await _connectionStateController.close();
  }

  Future<void> _loadBrokerConfigFromPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    final configuredBroker =
        prefs.getString(brokerPreferenceKey)?.trim();
    final configuredPort = prefs.getInt(portPreferenceKey);

    broker = (configuredBroker == null || configuredBroker.isEmpty)
        ? 'broker.hivemq.com'
        : configuredBroker;
    port = (configuredPort == null || configuredPort <= 0)
        ? 1883
        : configuredPort;
  }

  Future<void> _refreshClientConfiguration({bool forceRebuild = false}) async {
    await _loadBrokerConfigFromPreferences();
    final shouldRebuild =
        forceRebuild ||
        _client == null ||
        _activeBroker != broker ||
        _activePort != port;

    if (!shouldRebuild) return;
    try {
      _client?.disconnect();
    } catch (_) {}
    _buildClient();
  }

  void _buildClient() {
    _client = MqttServerClient(broker, clientId)
      ..port = port
      ..keepAlivePeriod = 20
      ..logging(on: false)
      ..autoReconnect = false
      ..onConnected = _onConnected
      ..onDisconnected = _onDisconnected
      ..onSubscribed = _onSubscribed;
    _activeBroker = broker;
    _activePort = port;
  }

  Future<void> _disconnectClient({required bool markDisposed}) async {
    if (markDisposed) {
      _disposed = true;
    }
    try {
      _client?.disconnect();
      if (!_connectionStateController.isClosed) {
        _connectionStateController.add(MqttConnectionState.disconnected);
      }
    } catch (_) {}
  }
}
