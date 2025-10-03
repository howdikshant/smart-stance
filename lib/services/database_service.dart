import 'dart:io';
import 'dart:convert';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:share_plus/share_plus.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../models/posture_data.dart';
import 'auth_service.dart';
import 'package:smartstance_final/services/bluetooth_service.dart';

class DatabaseService {
  static const String _dataFolderName = 'posture_data';
  static const String _settingsKey = 'app_settings';

  static Future<String> get _localPath async {
    final directory = await getApplicationDocumentsDirectory();
    return directory.path;
  }

  static Future<Directory> get _dataDirectory async {
    final path = await _localPath;
    final dataDir = Directory('$path/$_dataFolderName');
    if (!await dataDir.exists()) {
      await dataDir.create(recursive: true);
    }
    return dataDir;
  }

  static Future<void> initialize() async {
    await _dataDirectory;
  }

  static Future<void> savePostureData(PostureData data) async {
    try {
      final currentUser = await AuthService.getCurrentUser();
      if (currentUser == null) return;

      final dataDir = await _dataDirectory;
      final today = DateTime.now().toIso8601String().split('T')[0];
      final fileName = '$today.csv';
      final file = File('${dataDir.path}/$fileName');
      
      // Check if file exists, if not create with header
      if (!await file.exists()) {
        await file.writeAsString('userId,timestamp,xAngle,yAngle,zAngle,posture\n');
      }

      final csvRow = '${currentUser['id']},"${data.timestamp.toIso8601String()}",${data.xAngle},${data.yAngle},${data.zAngle},"${data.posture}"\n';
      await file.writeAsString(csvRow, mode: FileMode.append);
    } catch (error) {
      print('Error saving posture data: $error');
    }
  }

  static Future<List<PostureData>> getPostureProgress(String period) async {
    try {
      final currentUser = await AuthService.getCurrentUser();
      if (currentUser == null) return [];

      final dataDir = await _dataDirectory;
      final allData = <PostureData>[];
      final today = DateTime.now();
      
      List<String> filesToRead = [];
      
      switch (period) {
        case 'today':
          filesToRead = ['${today.toIso8601String().split('T')[0]}.csv'];
          break;
        case '3hours':
          filesToRead = ['${today.toIso8601String().split('T')[0]}.csv'];
          break;
        case 'week':
          for (int i = 0; i < 7; i++) {
            final date = today.subtract(Duration(days: i));
            filesToRead.add('${date.toIso8601String().split('T')[0]}.csv');
          }
          break;
      }

      for (final fileName in filesToRead) {
        final file = File('${dataDir.path}/$fileName');
        if (await file.exists()) {
          final contents = await file.readAsString();
          final lines = contents.split('\n').skip(1); // Skip header
          
          for (final line in lines) {
            if (line.trim().isNotEmpty) {
              final parts = _parseCSVLine(line);
              if (parts.length >= 6 && parts[0] == currentUser['id']) {
                allData.add(PostureData(
                  xAngle: double.parse(parts[2]),
                  yAngle: double.parse(parts[3]),
                  zAngle: double.parse(parts[4]),
                  posture: parts[5],
                  timestamp: DateTime.parse(parts[1]),
                ));
              }
            }
          }
        }
      }

      return allData;
    } catch (error) {
      print('Error getting posture progress: $error');
      return [];
    }
  }

  static Future<void> exportToPDF(String period) async {
    try {
      final currentUser = await AuthService.getCurrentUser();
      if (currentUser == null) return;

      final data = await getPostureProgress(period);
      // Generate statistics
      final totalReadings = data.length;
      final postureStats = <String, int>{
        'Ideal': 0,
        'Bent Forward': 0,
        'Bent Backward': 0,
        'Bent Right Side': 0,
        'Bent Left Side': 0,
        'Twisted Clockwise': 0,
        'Twisted Anticlockwise': 0,
      };
      for (final record in data) {
        if (postureStats.containsKey(record.posture)) {
          postureStats[record.posture] = postureStats[record.posture]! + 1;
        }
      }
      final idealPosturePercentage = totalReadings > 0 
          ? ((postureStats['Ideal']! / totalReadings) * 100).toStringAsFixed(1)
          : '0';

      // --- Dynamic Insights and Recommendations ---
      String getBestPeriod() {
        if (data.isEmpty) return 'No data';
        if (period == 'week') {
          // Group by weekday
          final Map<int, List<PostureData>> dayGroups = {};
          for (var d in data) {
            int weekday = d.timestamp.weekday; // 1=Mon, 7=Sun
            dayGroups.putIfAbsent(weekday, () => []).add(d);
          }
          int maxDay = 1;
          double maxPercent = 0;
          for (int i = 1; i <= 7; i++) {
            final group = dayGroups[i] ?? [];
            int good = group.where((e) => e.posture == 'Good' || e.posture == 'Ideal').length;
            double percent = group.isNotEmpty ? (good / group.length) * 100 : 0;
            if (percent > maxPercent) {
              maxPercent = percent;
              maxDay = i;
            }
          }
          const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
          return '${days[maxDay - 1]} (${maxPercent.toStringAsFixed(0)}%)';
        } else {
          // Group by hour
          final Map<int, List<PostureData>> hourGroups = {};
          for (var d in data) {
            int hour = d.timestamp.hour;
            hourGroups.putIfAbsent(hour, () => []).add(d);
          }
          int maxHour = 0;
          double maxPercent = 0;
          for (final entry in hourGroups.entries) {
            int good = entry.value.where((e) => e.posture == 'Good' || e.posture == 'Ideal').length;
            double percent = entry.value.isNotEmpty ? (good / entry.value.length) * 100 : 0;
            if (percent > maxPercent) {
              maxPercent = percent;
              maxHour = entry.key;
            }
          }
          String periodStr = maxHour < 12 ? 'AM' : 'PM';
          int displayHour = maxHour % 12 == 0 ? 12 : maxHour % 12;
          return '$displayHour:00 $periodStr (${maxPercent.toStringAsFixed(0)}%)';
        }
      }
      String getMostFrequentNonIdealPosture() {
        final filtered = Map.of(postureStats)..remove('Ideal');
        String? maxPosture;
        int maxCount = 0;
        filtered.forEach((posture, count) {
          if (count > maxCount) {
            maxCount = count;
            maxPosture = posture;
          }
        });
        if (maxPosture != null && maxCount > 0) {
          return '$maxPosture ($maxCount times)';
        }
        return 'No major issues detected';
      }
      String getMonitoringStreak() {
        if (data.isEmpty) return '0 days';
        final days = data.map((d) => DateTime(d.timestamp.year, d.timestamp.month, d.timestamp.day)).toSet().toList();
        days.sort();
        int streak = 1;
        for (int i = days.length - 1; i > 0; i--) {
          if (days[i].difference(days[i - 1]).inDays == 1) {
            streak++;
          } else {
            break;
          }
        }
        return '$streak days active';
      }
      String generateRecommendation() {
        if (data.isEmpty) return 'Keep monitoring your posture for more insights!';
        String mostFrequent = getMostFrequentNonIdealPosture();
        if (mostFrequent.contains('No major issues')) {
          return 'Great job! You maintained good posture most of the time. Keep it up!';
        }
        // Find the hour/day with most non-ideal postures
        Map<int, int> hourCounts = {};
        for (var d in data) {
          if (d.posture != 'Good' && d.posture != 'Ideal') {
            hourCounts[d.timestamp.hour] = (hourCounts[d.timestamp.hour] ?? 0) + 1;
          }
        }
        int? worstHour;
        int maxCount = 0;
        hourCounts.forEach((h, c) {
          if (c > maxCount) {
            maxCount = c;
            worstHour = h;
          }
        });
        String timeAdvice = '';
        if (worstHour != null) {
          String periodStr = worstHour! < 12 ? 'AM' : 'PM';
          int displayHour = worstHour! % 12 == 0 ? 12 : worstHour! % 12;
          timeAdvice = 'Pay extra attention to your posture around $displayHour:00 $periodStr.';
        }
        String postureAdvice = '';
        if (mostFrequent.contains('Forward Head')) {
          postureAdvice = 'Try to keep your head aligned with your spine. Take regular breaks from screens.';
        } else if (mostFrequent.contains('Rounded Shoulders')) {
          postureAdvice = 'Open up your chest and roll your shoulders back periodically.';
        } else if (mostFrequent.contains('Deep Slouch')) {
          postureAdvice = 'Sit back in your chair and use lumbar support if possible.';
        } else if (mostFrequent.contains('Leaning Left') || mostFrequent.contains('Leaning Right')) {
          postureAdvice = 'Balance your weight evenly on both sides when sitting.';
        } else if (mostFrequent.contains('Slight Slouch')) {
          postureAdvice = 'Try to sit upright and avoid slumping.';
        } else if (mostFrequent.contains('Reclined Sitting')) {
          postureAdvice = 'Sit upright with your feet flat on the floor.';
        } else if (mostFrequent.contains('Perching')) {
          postureAdvice = 'Sit fully back in your chair for better support.';
        }
        return '$mostFrequent\n$postureAdvice${timeAdvice.isNotEmpty ? '\n$timeAdvice' : ''}';
      }
      // --- End Dynamic Insights ---

      // Create PDF
      final pdf = pw.Document();
      final mainPage = pw.Page(
        pageFormat: PdfPageFormat.a4,
        build: (pw.Context context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              // Header
              pw.Container(
                padding: const pw.EdgeInsets.only(bottom: 20),
                decoration: const pw.BoxDecoration(
                  border: pw.Border(bottom: pw.BorderSide(width: 2)),
                ),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.center,
                  children: [
                    pw.Text(
                      'SmartStance Posture Report',
                      style: pw.TextStyle(fontSize: 28, fontWeight: pw.FontWeight.bold),
                    ),
                    pw.SizedBox(height: 10),
                    pw.Text(
                      'Generated on ${DateTime.now().toLocal().toString().split(' ')[0]}',
                      style: const pw.TextStyle(fontSize: 16),
                    ),
                    pw.Text(
                      'Period: ${period == '3hours' ? 'Last 3 Hours' : period == 'today' ? 'Today' : 'This Week'}',
                      style: const pw.TextStyle(fontSize: 16),
                    ),
                  ],
                ),
              ),
              pw.SizedBox(height: 30),
              // Summary Statistics
              pw.Text(
                'Summary Statistics',
                style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold),
              ),
              pw.SizedBox(height: 15),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
                children: [
                  pw.Column(
                    children: [
                      pw.Text(
                        totalReadings.toString(),
                        style: pw.TextStyle(fontSize: 24, fontWeight: pw.FontWeight.bold),
                      ),
                      pw.Text('Total Readings'),
                    ],
                  ),
                  pw.Column(
                    children: [
                      pw.Text(
                        '$idealPosturePercentage%',
                        style: pw.TextStyle(fontSize: 24, fontWeight: pw.FontWeight.bold),
                      ),
                      pw.Text('Ideal Posture'),
                    ],
                  ),
                ],
              ),
              pw.SizedBox(height: 15),
              pw.Text(
                'Bad Posture Alerts Shown: ${BluetoothService().badPostureToastCount}',
                style: pw.TextStyle(fontSize: 16),
              ),
              pw.SizedBox(height: 30),
              // Posture Breakdown
              pw.Text(
                'Posture Breakdown',
                style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold),
              ),
              pw.SizedBox(height: 15),
              ...postureStats.entries.map((entry) {
                final percentage = totalReadings > 0 
                    ? ((entry.value / totalReadings) * 100).toStringAsFixed(1)
                    : '0';
                return pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(vertical: 5),
                  child: pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    children: [
                      pw.Text(entry.key),
                      pw.Text('${entry.value} readings ($percentage%)'),
                    ],
                  ),
                );
              }).toList(),
              pw.SizedBox(height: 30),
              // Insights
              pw.Text(
                'Insights',
                style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold),
              ),
              pw.SizedBox(height: 15),
              pw.Text('Best Period: ${getBestPeriod()}'),
              pw.Text('Areas to Improve: ${getMostFrequentNonIdealPosture()}'),
              pw.Text('Monitoring Streak: ${getMonitoringStreak()}'),
              pw.SizedBox(height: 30),
              // Recommendations
              pw.Text(
                'Personalized Recommendations',
                style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold),
              ),
              pw.SizedBox(height: 15),
              pw.Text(generateRecommendation()),
            ],
          );
        },
      );
      pdf.addPage(mainPage);

      // If the data is large (e.g., more than 2 pages worth), add a second page with extra recommendations
      if (totalReadings > 100) {
        pdf.addPage(
          pw.Page(
            pageFormat: PdfPageFormat.a4,
            build: (pw.Context context) {
              return pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text('More Recommendations', style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold)),
                  pw.SizedBox(height: 15),
                  pw.Bullet(text: 'Take regular breaks: Stand up and stretch every 30-45 minutes.'),
                  pw.Bullet(text: 'Set up ergonomic workspace: Adjust your chair, desk, and monitor height.'),
                  pw.Bullet(text: 'Strengthen your core: Do exercises like planks and bridges.'),
                  pw.Bullet(text: 'Practice mindful posture: Check your posture throughout the day.'),
                  pw.Bullet(text: 'Stay hydrated: Drink water regularly to keep muscles healthy.'),
                  pw.Bullet(text: 'Consider consulting a physiotherapist for personalized advice.'),
                  pw.Bullet(text: 'Try posture reminder apps or devices for extra support.'),
                  pw.Bullet(text: 'Share your progress with friends or family for motivation.'),
                  pw.SizedBox(height: 20),
                  pw.Text('Thank you for using SmartStance!', style: pw.TextStyle(fontSize: 16)),
                ],
              );
            },
          ),
        );
      }
      
      // Always add a second page with comprehensive recommendations
      pdf.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          build: (pw.Context context) {
            return pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text('Comprehensive Recommendations', style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold)),
                pw.SizedBox(height: 15),
                
                // Stretch Recommendations
                pw.Text('Stretch & Break Recommendations:', style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
                pw.SizedBox(height: 8),
                pw.Bullet(text: 'Take a 5-minute break every 45 minutes of work'),
                pw.Bullet(text: 'Do neck stretches: gently tilt head side to side and forward/back'),
                pw.Bullet(text: 'Shoulder rolls: roll shoulders forward and backward 10 times'),
                pw.Bullet(text: 'Stand up and walk around for 2-3 minutes'),
                pw.Bullet(text: 'Eye exercises: look away from screen every 20 minutes'),
                pw.SizedBox(height: 15),
                
                // Ergonomic Setup
                pw.Text('Ergonomic Workspace Setup:', style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
                pw.SizedBox(height: 8),
                pw.Bullet(text: 'Chair: Feet flat on floor, knees at 90 degrees'),
                pw.Bullet(text: 'Monitor: Top of screen at eye level, arm\'s length away'),
                pw.Bullet(text: 'Keyboard: Elbows at 90 degrees, wrists straight'),
                pw.Bullet(text: 'Mouse: Close to keyboard, avoid reaching'),
                pw.Bullet(text: 'Lighting: Reduce glare, use natural light when possible'),
                pw.SizedBox(height: 15),
                
                // Exercise Recommendations
                pw.Text('Strengthening Exercises:', style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
                pw.SizedBox(height: 8),
                pw.Bullet(text: 'Core exercises: Planks, bridges, bird dogs'),
                pw.Bullet(text: 'Upper back: Rows, wall angels, band pull-aparts'),
                pw.Bullet(text: 'Neck: Chin tucks, neck isometrics'),
                pw.Bullet(text: 'Shoulders: Scapular squeezes, wall slides'),
                pw.SizedBox(height: 15),
                
                // Lifestyle Tips
                pw.Text('Lifestyle & Prevention:', style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
                pw.SizedBox(height: 8),
                pw.Bullet(text: 'Stay hydrated: Drink 8 glasses of water daily'),
                pw.Bullet(text: 'Regular exercise: 150 minutes of moderate activity weekly'),
                pw.Bullet(text: 'Sleep: 7-9 hours of quality sleep'),
                pw.Bullet(text: 'Stress management: Practice mindfulness or meditation'),
                pw.Bullet(text: 'Regular check-ups: Visit healthcare provider annually'),
                pw.SizedBox(height: 20),
                
                pw.Text('Remember: Small changes lead to big improvements in posture and overall health!', 
                  style: pw.TextStyle(fontSize: 14, fontStyle: pw.FontStyle.italic)),
                pw.SizedBox(height: 10),
                pw.Text('Thank you for using SmartStance!', style: pw.TextStyle(fontSize: 16)),
              ],
            );
          },
        ),
      );
      // Save and share PDF
      final output = await getTemporaryDirectory();
      final file = File('${output.path}/SmartStance_Report.pdf');
      await file.writeAsBytes(await pdf.save());
      await Share.shareXFiles([XFile(file.path)], text: 'SmartStance Posture Report');
    } catch (error) {
      print('Error exporting to PDF: $error');
      throw error;
    }
  }

  static Future<void> exportAllData() async {
    try {
      final currentUser = await AuthService.getCurrentUser();
      if (currentUser == null) return;

      final dataDir = await _dataDirectory;
      final files = await dataDir.list().where((entity) => entity.path.endsWith('.csv')).toList();
      
      if (files.isEmpty) {
        throw Exception('No data found to export');
      }

      // Create combined export file
      final output = await getTemporaryDirectory();
      final exportFile = File('${output.path}/SmartStance_AllData.csv');
      String combinedContent = 'userId,timestamp,xAngle,yAngle,zAngle,posture,date\n';
      
      for (final file in files) {
        final fileName = file.path.split('/').last;
        final date = fileName.replaceAll('.csv', '');
        final contents = await File(file.path).readAsString();
        final lines = contents.split('\n').skip(1); // Skip header
        
        for (final line in lines) {
          if (line.trim().isNotEmpty) {
            final parts = _parseCSVLine(line);
            if (parts.isNotEmpty && parts[0] == currentUser['id']) {
              combinedContent += '${line.trim()},$date\n';
            }
          }
        }
      }

      await exportFile.writeAsString(combinedContent);
      await Share.shareXFiles([XFile(exportFile.path)], text: 'SmartStance All Data Export');
    } catch (error) {
      print('Error exporting all data: $error');
      throw error;
    }
  }

  static Future<void> saveSettings(Map<String, dynamic> settings) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_settingsKey, json.encode(settings));
    } catch (error) {
      print('Error saving settings: $error');
    }
  }

  static Future<Map<String, dynamic>?> getSettings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final settingsJson = prefs.getString(_settingsKey);
      if (settingsJson != null) {
        return json.decode(settingsJson) as Map<String, dynamic>;
      }
      return null;
    } catch (error) {
      print('Error getting settings: $error');
      return null;
    }
  }

  static List<String> _parseCSVLine(String line) {
    final result = <String>[];
    String current = '';
    bool inQuotes = false;
    
    for (int i = 0; i < line.length; i++) {
      final char = line[i];
      
      if (char == '"' && (i == 0 || line[i - 1] == ',')) {
        inQuotes = true;
      } else if (char == '"' && inQuotes && (i == line.length - 1 || line[i + 1] == ',')) {
        inQuotes = false;
      } else if (char == ',' && !inQuotes) {
        result.add(current);
        current = '';
      } else {
        current += char;
      }
    }
    
    result.add(current);
    return result;
  }
}