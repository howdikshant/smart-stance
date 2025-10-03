import 'dart:async';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:flutter_background_service_android/flutter_background_service_android.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/posture_data.dart';
import '../utils/posture_classifier.dart';
import 'database_service.dart';

Future<void> initializeBleBackgroundService() async {
  final service = FlutterBackgroundService();
  await service.configure(
    androidConfiguration: AndroidConfiguration(
      onStart: bleBackgroundServiceEntryPoint,
      autoStart: true,
      isForegroundMode: true,
      notificationChannelId: 'smartstance_bg',
      initialNotificationTitle: 'SmartStance Running',
      initialNotificationContent: 'Logging posture data in background',
      foregroundServiceNotificationId: 888,
    ),
    iosConfiguration: IosConfiguration(
      autoStart: true,
      onForeground: bleBackgroundServiceEntryPoint,
      onBackground: (_) async => true,
    ),
  );
  await service.startService();
}

void bleBackgroundServiceEntryPoint(ServiceInstance service) async {
  // This runs in a background isolate!
  const serviceUuid = '12345678-1234-1234-1234-1234567890ab';
  const characteristicUuid = 'abcd1234-5678-90ab-cdef-1234567890ab';
  BluetoothDevice? connectedDevice;
  StreamSubscription? notificationSub;
  StreamSubscription? scanSub;

  Future<void> scanAndLog() async {
    try {
      // Start scan
      await FlutterBluePlus.startScan(
        withNames: ['Uprite'],
        timeout: const Duration(seconds: 5),
      );
      // Listen for scan results
      scanSub = FlutterBluePlus.onScanResults.listen((results) async {
        for (var r in results) {
          if (r.device.platformName == 'Uprite') {
            await FlutterBluePlus.stopScan();
            connectedDevice = r.device;
            await connectedDevice!.connect();
            final services = await connectedDevice!.discoverServices();
            for (var service in services) {
              if (service.serviceUuid.toString() == serviceUuid) {
                for (var char in service.characteristics) {
                  if (char.characteristicUuid.toString() == characteristicUuid) {
                    await char.setNotifyValue(true);
                    notificationSub = char.onValueReceived.listen((data) async {
                      final str = String.fromCharCodes(data);
                      final parts = str.split(',');
                      if (parts.length == 4) {
                        final x = int.tryParse(parts[0]) ?? 0;
                        final y = int.tryParse(parts[1]) ?? 0;
                        final z = int.tryParse(parts[2]) ?? 0;
                        final posture = classifyPosture(x.toDouble(), y.toDouble(), z.toDouble());
                        final newPosture = PostureData(
                          xAngle: x.toDouble(),
                          yAngle: y.toDouble(),
                          zAngle: z.toDouble(),
                          posture: posture,
                          timestamp: DateTime.now(),
                        );
                        await DatabaseService.savePostureData(newPosture);
                      }
                    });
                    // Wait for a single notification, then disconnect
                    await Future.delayed(const Duration(seconds: 10));
                    await notificationSub?.cancel();
                    await connectedDevice!.disconnect();
                    await scanSub?.cancel();
                    return;
                  }
                }
              }
            }
          }
        }
      });
      // Wait for scan to complete
      await FlutterBluePlus.isScanning.where((val) => val == false).first;
      await scanSub?.cancel();
    } catch (e) {
      // Handle errors gracefully
      await notificationSub?.cancel();
      await scanSub?.cancel();
      if (connectedDevice != null) {
        await connectedDevice!.disconnect();
      }
    }
  }

  // Run every 5 minutes
  Timer.periodic(const Duration(minutes: 5), (timer) async {
    await scanAndLog();
  });
  // Run once immediately on start
  await scanAndLog();
} 