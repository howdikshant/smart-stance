import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart' as fbp;
import '../utils/posture_classifier.dart';
import 'database_service.dart';
import '../models/posture_data.dart';

class BluetoothService extends ChangeNotifier {
  // Singleton pattern
  static final BluetoothService _instance = BluetoothService._internal();
  factory BluetoothService() => _instance;
  BluetoothService._internal();

  // BLE state
  bool isConnected = false;
  fbp.BluetoothDevice? connectedDevice;
  StreamSubscription? _notificationSubscription;
  double? x, y, z, battery;
  int batteryLevel = 0;
  String bleLog = "Not connected";
  bool isConnecting = false;
  String posture = 'Connect to view Posture';
  DateTime? lastUpdate;

  final fbp.Guid serviceUuid = fbp.Guid("12345678-1234-1234-1234-1234567890ab");
  final fbp.Guid characteristicUuid = fbp.Guid("abcd1234-5678-90ab-cdef-1234567890ab");

  DateTime? _lastGoodPostureTime;
  bool _alertSent = false;
  fbp.BluetoothCharacteristic? _controlChar;

  int _badPostureToastCount = 0;
  int get badPostureToastCount => _badPostureToastCount;
  void incrementBadPostureToastCount() {
    _badPostureToastCount++;
    notifyListeners();
  }

  // Stretch/Break reminder variables
  DateTime? _lastStretchReminder;
  DateTime? _lastBreakReminder;
  int _consecutiveBadPostureMinutes = 0;
  static const int _stretchReminderInterval = 30; // minutes
  static const int _breakReminderInterval = 45; // minutes
  static const int _badPostureThreshold = 10; // minutes

  Timer? _scanTimeoutTimer;

  // Connect to device
  Future<void> connectToDevice() async {
    if (isConnected && connectedDevice != null) return;
    isConnecting = true;
    bleLog = "Scanning...";
    notifyListeners();
    fbp.FlutterBluePlus.startScan(timeout: Duration(seconds: 10));
    _scanTimeoutTimer?.cancel();
    _scanTimeoutTimer = Timer(Duration(seconds: 10), () {
      if (!isConnected) {
        fbp.FlutterBluePlus.stopScan();
        isConnecting = false;
        bleLog = "Not connected";
        notifyListeners();
      }
    });
    fbp.FlutterBluePlus.scanResults.listen((results) async {
      for (fbp.ScanResult r in results) {
        if (r.device.name == "Uprite") {
          _scanTimeoutTimer?.cancel();
          bleLog = "Found device, connecting...";
          notifyListeners();
          fbp.FlutterBluePlus.stopScan();
          await r.device.connect();
          connectedDevice = r.device;
          isConnected = true;
          isConnecting = false;
          bleLog = "Connected";
          notifyListeners();
          // Listen for disconnects
          connectedDevice!.connectionState.listen((state) async {
            if (state == fbp.BluetoothConnectionState.disconnected) {
              isConnected = false;
              bleLog = "Connection lost. Reconnecting...";
              isConnecting = true;
              notifyListeners();
              try {
                await connectedDevice!.connect();
                isConnected = true;
                bleLog = "Reconnected!";
                isConnecting = false;
                notifyListeners();
              } catch (e) {
                bleLog = "Reconnect failed. Tap Connect to retry.";
                isConnecting = false;
                notifyListeners();
              }
            }
          });
          // Discover services and subscribe to notifications
          List<fbp.BluetoothService> services = await r.device.discoverServices();
          for (var service in services) {
            if (service.serviceUuid == serviceUuid) {
              for (var char in service.characteristics) {
                if (char.characteristicUuid == characteristicUuid) {
                  await char.setNotifyValue(true);
                  _controlChar = char;
                  _notificationSubscription = char.onValueReceived.listen((data) async {
                    String str = utf8.decode(data);
                    List<String> parts = str.split(',');
                    if (parts.length == 4) {
                      x = double.tryParse(parts[0]);
                      y = double.tryParse(parts[1]);
                      z = double.tryParse(parts[2]);
                      battery = double.tryParse(parts[3]);
                      batteryLevel = battery != null ? battery!.round() : 0;
                      bleLog = "Connected & Listening...";
                      isConnecting = false;
                      isConnected = true;
                      // Use PostureClassifier
                      String newPosture = (x != null && y != null && z != null)
                        ? classifyPosture(x!, y!, z!)
                        : 'Ideal';
                      // Posture alert logic
                      if (newPosture == 'Good' || newPosture == 'Ideal') {
                        _lastGoodPostureTime = DateTime.now();
                        _consecutiveBadPostureMinutes = 0;
                        if (_alertSent && _controlChar != null) {
                          _controlChar!.write([48]); // ASCII '0'
                          _alertSent = false;
                        }
                      } else {
                        if (_lastGoodPostureTime == null) {
                          _lastGoodPostureTime = DateTime.now();
                        }
                        
                        // Track consecutive bad posture time
                        final badPostureDuration = DateTime.now().difference(_lastGoodPostureTime!).inMinutes;
                        _consecutiveBadPostureMinutes = badPostureDuration;
                        
                        // Check for stretch/break reminders
                        _checkStretchBreakReminders();
                        
                        if (!_alertSent && DateTime.now().difference(_lastGoodPostureTime!).inSeconds > 10 && _controlChar != null) {
                          _controlChar!.write([49]); // ASCII '1'
                          _alertSent = true;
                        }
                      }
                      posture = newPosture;
                      lastUpdate = DateTime.now();
                      // Log the reading
                      if (x != null && y != null && z != null) {
                        final newPostureData = PostureData(
                          xAngle: x!,
                          yAngle: y!,
                          zAngle: z!,
                          posture: newPosture,
                          timestamp: lastUpdate!,
                        );
                        await DatabaseService.savePostureData(newPostureData);
                      }
                      notifyListeners();
                    }
                  });
                }
              }
            }
          }
        }
      }
    });
  }

  // Disconnect from device
  Future<void> disconnectFromDevice() async {
    if (connectedDevice != null) {
      await _notificationSubscription?.cancel();
      await connectedDevice!.disconnect();
    }
    isConnected = false;
    connectedDevice = null;
    x = null;
    y = null;
    z = null;
    battery = null;
    batteryLevel = 0;
    posture = 'Connect to view Posture';
    lastUpdate = null;
    bleLog = "Not connected";
    isConnecting = false;
    _lastGoodPostureTime = null;
    _alertSent = false;
    _controlChar = null;
    _scanTimeoutTimer?.cancel();
    notifyListeners();
  }

  // For UI: get current posture as a displayable string
  String get currentPosture => posture;
  int get currentBattery => batteryLevel;
  String get status => bleLog;
  bool get connecting => isConnecting;
  bool get connected => isConnected;
  DateTime? get lastDataUpdate => lastUpdate;

  // Check for stretch/break reminders
  void _checkStretchBreakReminders() {
    final now = DateTime.now();
    
    // Stretch reminder (every 30 minutes of bad posture)
    if (_consecutiveBadPostureMinutes >= _stretchReminderInterval &&
        (_lastStretchReminder == null || 
         now.difference(_lastStretchReminder!).inMinutes >= _stretchReminderInterval)) {
      _showStretchReminder();
      _lastStretchReminder = now;
    }
    
    // Break reminder (every 45 minutes or after 10 minutes of bad posture)
    if ((_consecutiveBadPostureMinutes >= _breakReminderInterval ||
         _consecutiveBadPostureMinutes >= _badPostureThreshold) &&
        (_lastBreakReminder == null || 
         now.difference(_lastBreakReminder!).inMinutes >= _breakReminderInterval)) {
      _showBreakReminder();
      _lastBreakReminder = now;
    }
  }

  // Show stretch reminder
  void _showStretchReminder() {
    // This will be handled by the UI layer using overlay_support
    // The UI can listen to this event and show a toast
    print('Stretch reminder: Time to stretch!');
  }

  // Show break reminder
  void _showBreakReminder() {
    // This will be handled by the UI layer using overlay_support
    // The UI can listen to this event and show a toast
    print('Break reminder: Time for a break!');
  }

  // Get stretch/break suggestion
  String getStretchBreakSuggestion() {
    if (_consecutiveBadPostureMinutes >= _breakReminderInterval) {
      return 'Take a 5-minute break and walk around!';
    } else if (_consecutiveBadPostureMinutes >= _stretchReminderInterval) {
      return 'Time for some neck and shoulder stretches!';
    } else if (_consecutiveBadPostureMinutes >= _badPostureThreshold) {
      return 'Consider taking a short break soon.';
    }
    return '';
  }
}