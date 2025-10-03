import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';

class BleXyzScreen extends StatefulWidget {
  @override
  State<BleXyzScreen> createState() => _BleXyzScreenState();
}

class _BleXyzScreenState extends State<BleXyzScreen> {
  String log = "Scanning...";
  int? x, y, z, battery;

  final serviceUuid = Guid("12345678-1234-1234-1234-1234567890ab");
  final characteristicUuid = Guid("abcd1234-5678-90ab-cdef-1234567890ab");

  @override
  void initState() {
    super.initState();
    requestPermissions().then((_) => scanAndConnect());
  }

  Future<void> requestPermissions() async {
    await [
      Permission.bluetooth,
      Permission.bluetoothScan,
      Permission.bluetoothConnect,
      Permission.location,
    ].request();
  }

  void scanAndConnect() async {
    FlutterBluePlus.startScan(timeout: Duration(seconds: 5));

    FlutterBluePlus.scanResults.listen((results) async {
      for (ScanResult r in results) {
        if (r.device.name == "Uprite") {
          setState(() => log = "Found device, connecting...");
          FlutterBluePlus.stopScan();

          await r.device.connect();
          List<BluetoothService> services = await r.device.discoverServices();

          for (var service in services) {
            if (service.serviceUuid == serviceUuid) {
              for (var char in service.characteristics) {
                if (char.characteristicUuid == characteristicUuid) {
                  await char.setNotifyValue(true);
                  char.onValueReceived.listen((data) {
                    String str = utf8.decode(data);
                    List<String> parts = str.split(',');
                    if (parts.length == 4) {
                      setState(() {
                        x = int.tryParse(parts[0]);
                        y = int.tryParse(parts[1]);
                        z = int.tryParse(parts[2]);
                        battery = int.tryParse(parts[3]);
                      });
                    }
                  });
                  setState(() => log = "Connected & Listening...");
                }
              }
            }
          }
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text("ESP32 BLE XYZ Receiver")),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(log),
            SizedBox(height: 20),
            if (x != null && y != null && z != null && battery != null)
              Column(
                children: [
                  Text("X: $x", style: TextStyle(fontSize: 20)),
                  Text("Y: $y", style: TextStyle(fontSize: 20)),
                  Text("Z: $z", style: TextStyle(fontSize: 20)),
                  Text("Battery: $battery%", style: TextStyle(fontSize: 20)),
                ],
              )
            else
              Text("Waiting for data...", style: TextStyle(fontSize: 18)),
          ],
        ),
      ),
    );
  }
} 