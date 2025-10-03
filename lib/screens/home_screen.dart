import 'package:flutter/material.dart';
import 'dart:async';
import 'package:provider/provider.dart';
import 'package:smartstance_final/services/bluetooth_service.dart';
import '../services/database_service.dart';
import '../utils/posture_classifier.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart' as flutter_blue; // we avoiding tha namespace error with this one
import 'dart:convert';
import '../models/posture_data.dart';
import 'package:permission_handler/permission_handler.dart';
import 'progress_screen.dart';
import 'chatbot_screen.dart';
import 'settings_screen.dart';
import '../services/auth_service.dart';
import 'splash_screen.dart';
import 'package:overlay_support/overlay_support.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _selectedIndex = 0;

  static final List<Widget> _screens = <Widget>[
    _HomeContent(),
    ProgressScreen(),
    ChatbotScreen(),
    SettingsScreen(),
  ];

  void _onItemTapped(int index) {
    setState(() {
      _selectedIndex = index;
    });
  }

  @override
  Widget build(BuildContext context) {
    return OverlaySupport(
      child: Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        body: _screens[_selectedIndex],
        bottomNavigationBar: BottomNavigationBar(
          type: BottomNavigationBarType.fixed,
          currentIndex: _selectedIndex,
          onTap: _onItemTapped,
          selectedItemColor: const Color(0xFF2563EB),
          unselectedItemColor: const Color(0xFF64748B),
          items: const [
            BottomNavigationBarItem(
              icon: Icon(Icons.home),
              label: 'Home',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.show_chart),
              label: 'Progress',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.chat),
              label: 'Chatbot',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.settings),
              label: 'Settings',
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _logout() async {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Logout'),
        content: const Text('Are you sure you want to logout?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () async {
              await AuthService.logout();
              if (mounted) {
                Navigator.of(context).pushAndRemoveUntil(
                  MaterialPageRoute(builder: (context) => const SplashScreen()),
                  (route) => false,
                );
              }
            },
            child: const Text('Logout', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }
}

class _HomeContent extends StatefulWidget {
  const _HomeContent({Key? key}) : super(key: key);

  @override
  State<_HomeContent> createState() => _HomeContentState();
}

class _HomeContentState extends State<_HomeContent> {
  String? _userName;
  int _lastToastTimestamp = 0;
  int _badPostureAlertTime = 5; // default
  DateTime? _badPostureStart;
  String? _lastBadPosture;

  String get _salutation {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good morning';
    if (hour < 17) return 'Good afternoon';
    return 'Good evening';
  }

  @override
  void initState() {
    super.initState();
    _fetchUserName();
    _loadAlertTime();
  }

  Future<void> _loadAlertTime() async {
    final settings = await DatabaseService.getSettings();
    setState(() {
      _badPostureAlertTime = int.tryParse(settings?['alertTime']?.toString() ?? '5') ?? 5;
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final ble = Provider.of<BluetoothService>(context);
    ble.addListener(_onBleUpdate);
  }

  @override
  void dispose() {
    final ble = Provider.of<BluetoothService>(context, listen: false);
    ble.removeListener(_onBleUpdate);
    super.dispose();
  }

  Future<void> _fetchUserName() async {
    final user = await AuthService.getCurrentUser();
    setState(() {
      _userName = user != null ? user['name'] : null;
    });
  }

  void _onBleUpdate() {
    final ble = Provider.of<BluetoothService>(context, listen: false);
    final badPostures = [
      "Bent Forward", "Bent Backward", "Bent Right Side", "Bent Left Side"
    ];
    final posture = ble.currentPosture;
    final now = DateTime.now();
    
    if (badPostures.contains(posture)) {
      if (_lastBadPosture != posture) {
        _badPostureStart = now;
        _lastBadPosture = posture;
      }
      if (_badPostureStart != null) {
        final seconds = now.difference(_badPostureStart!).inSeconds;
        if (seconds >= _badPostureAlertTime &&
            now.millisecondsSinceEpoch - _lastToastTimestamp > 4000) {
          showSimpleNotification(
            Text('You are in a $posture posture since $seconds seconds'),
            background: Colors.red,
            autoDismiss: true,
            duration: Duration(seconds: 4),
          );
          ble.incrementBadPostureToastCount();
          _lastToastTimestamp = now.millisecondsSinceEpoch;
        }
      }
    } else {
      _badPostureStart = null;
      _lastBadPosture = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final ble = Provider.of<BluetoothService>(context);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    'SmartStance',
                    style: TextStyle(
                      fontSize: MediaQuery.of(context).size.width < 400 ? 24 : 32,
                      fontWeight: FontWeight.bold,
                      color: Theme.of(context).textTheme.bodyLarge?.color,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.1),
                        blurRadius: 4,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(6.0),
                    child: Image.asset(
                      'assets/iiit_logo.jpg',
                      width: 28,
                      height: 28,
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
              ],
            ),
            if (_userName != null)
              Padding(
                padding: const EdgeInsets.only(top: 8.0, bottom: 16.0),
                child: Text(
                  '$_salutation, $_userName!',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w500,
                    color: Theme.of(context).textTheme.bodyLarge?.color,
                  ),
                ),
              ),
            // Connection Status Card
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.1),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.bluetooth,
                        color: ble.connected ? const Color(0xFF10B981) : const Color(0xFF6B7280),
                        size: 24,
                      ),
                      const SizedBox(width: 12),
                      Text(
                        ble.connected ? 'Connected' : 'Disconnected',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          color: ble.connected ? const Color(0xFF10B981) : const Color(0xFF6B7280),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: ble.connecting
                          ? null
                          : (ble.connected ? ble.disconnectFromDevice : ble.connectToDevice),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: ble.connected ? const Color(0xFFEF4444) : const Color(0xFF2563EB),
                      ),
                      child: Text(ble.connected ? 'Disconnect' : 'Connect Device'),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            // Current Posture Card
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.1),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      const Icon(Icons.accessibility_new, color: Color(0xFF2563EB), size: 24),
                      const SizedBox(width: 12),
                      Text(
                        ble.connected ? 'Current Posture' : 'Connect the Device',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF1E293B),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  if (!ble.connected)
                    Image.asset('assets/device_new.png', height: 90)
                  else
                    Image.asset(_getPostureImage(ble.currentPosture), height: 90),
                  const SizedBox(height: 8),
                  Text(
                    ble.connected ? ble.currentPosture : '',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: ble.currentPosture == 'Ideal' ? const Color(0xFF10B981) : const Color(0xFFEF4444),
                    ),
                  ),
                  if (ble.connected && ble.lastDataUpdate != null) ...[
                    const SizedBox(height: 16),
                    Text(
                      'Updated: ${ble.lastDataUpdate!.hour.toString().padLeft(2, '0')}:${ble.lastDataUpdate!.minute.toString().padLeft(2, '0')}:${ble.lastDataUpdate!.second.toString().padLeft(2, '0')}',
                      style: TextStyle(
                        fontSize: 14,
                        color: Theme.of(context).textTheme.bodyMedium?.color?.withOpacity(0.7),
                      ),
                    ),
                  ],
                  // Stretch/Break Suggestion
                  if (ble.connected && ble.getStretchBreakSuggestion().isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: const Color(0xFFDBEAFE),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFF2563EB).withOpacity(0.3)),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.fitness_center,
                            size: 16,
                            color: const Color(0xFF2563EB),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              ble.getStretchBreakSuggestion(),
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: Color(0xFF1E40AF),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 20),
            // Sensor Readings Card
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.1),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Sensor Readings',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF1E293B),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _buildAngleReading('X-Axis', ble.x?.toDouble() ?? 0),
                      _buildAngleReading('Y-Axis', ble.y?.toDouble() ?? 0),
                      _buildAngleReading('Z-Axis', ble.z?.toDouble() ?? 0),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            // Device Status Card
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.1),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Device Status',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF1E293B),
                    ),
                  ),
                  const SizedBox(height: 16),
                  _buildStatusRow('Battery Level', ble.connected ? '${ble.currentBattery}%' : 'N/A'),
                  _buildStatusRow('Signal Strength', ble.connected ? 'Strong' : 'N/A'),
                  _buildStatusRow('Data Collection', ble.connected ? 'Every 5 seconds' : 'Stopped'),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAngleReading(String label, double value) {
    return Column(
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 14,
            color: Color(0xFF64748B),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          '${value.toStringAsFixed(1)}°',
          style: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: Color(0xFF2563EB),
          ),
        ),
      ],
    );
  }

  Widget _buildStatusRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 16,
              color: Color(0xFF475569),
            ),
          ),
          Text(
            value,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: Color(0xFF1E293B),
            ),
          ),
        ],
      ),
    );
  }

  String _getPostureImage(String posture) {
    switch (posture) {
      case 'Ideal':
        return 'assets/ideal.png';
      case 'Bent Forward':
        return 'assets/bent_forward.png';
      case 'Bent Backward':
        return 'assets/bent_back.png';
      case 'Bent Right Side':
        return 'assets/right_bent.png';
      case 'Bent Left Side':
        return 'assets/benth_left.png';
      case 'Twisted Clockwise':
        return 'assets/clwise_bent.png';
      case 'Twisted Anticlockwise':
        return 'assets/anticlkwise_bent.png';
      default:
        return 'assets/ideal.png';
    }
  }
}