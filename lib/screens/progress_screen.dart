import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import '../services/database_service.dart';
import '../services/achievement_service.dart';
import '../models/posture_data.dart';
import '../models/achievement.dart';
import 'package:intl/intl.dart';

class _PostureTimelineSegment {
  final DateTime start;
  final DateTime end;
  final String posture;
  _PostureTimelineSegment({required this.start, required this.end, required this.posture});
}

class ProgressScreen extends StatefulWidget {
  const ProgressScreen({super.key});

  @override
  State<ProgressScreen> createState() => _ProgressScreenState();
}

class _ProgressScreenState extends State<ProgressScreen> {
  String _selectedPeriod = 'today';
  List<FlSpot> _lineChartData = [];
  List<PieChartSectionData> _pieChartData = [];
  List<PostureData> _postureData = [];
  List<Achievement> _achievements = [];
  StreakData? _streakData;
  Map<String, int> _postureCounts = {
    'Ideal': 0,
    'Bent Forward': 0,
    'Bent Backward': 0,
    'Bent Right Side': 0,
    'Bent Left Side': 0,
    'Twisted Clockwise': 0,
    'Twisted Anticlockwise': 0,
  };

  // Map posture to color (reuse from pie chart)
  final Map<String, Color> _postureColors = const {
    'Ideal': Color(0xFF10B981),
    'Bent Forward': Color(0xFFF59E0B),
    'Bent Backward': Color(0xFF6366F1),
    'Bent Right Side': Color(0xFF38BDF8),
    'Bent Left Side': Color(0xFFEF4444),
    'Twisted Clockwise': Color(0xFF8B5CF6),
    'Twisted Anticlockwise': Color(0xFFFB7185),
  };

  // Process posture data into timeline segments (>=30s duration)
  List<_PostureTimelineSegment> _getTimelineSegments(List<PostureData> data) {
    if (data.isEmpty) return [];
    final List<_PostureTimelineSegment> segments = [];
    PostureData prev = data.first;
    DateTime segStart = prev.timestamp;
    for (int i = 1; i < data.length; i++) {
      final curr = data[i];
      if (curr.posture != prev.posture) {
        final duration = curr.timestamp.difference(segStart).inSeconds;
        if (duration >= 30) {
          segments.add(_PostureTimelineSegment(start: segStart, end: curr.timestamp, posture: prev.posture));
        }
        segStart = curr.timestamp;
      }
      prev = curr;
    }
    // Last segment
    final lastDuration = data.last.timestamp.difference(segStart).inSeconds;
    if (lastDuration >= 30) {
      segments.add(_PostureTimelineSegment(start: segStart, end: data.last.timestamp, posture: data.last.posture));
    }
    return segments;
  }

  // Widget for posture timeline chart
  Widget _buildPostureTimelineChart() {
    if (_selectedPeriod != 'today' || _postureData.isEmpty) return const SizedBox.shrink();
    final segments = _getTimelineSegments(_postureData);
    if (segments.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: Center(child: Text('No posture kept for more than 30s')),
      );
    }
    // Find min/max time for X axis
    final minTime = segments.first.start;
    final maxTime = segments.last.end;
    final totalSeconds = maxTime.difference(minTime).inSeconds;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Posture Timeline',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: Color(0xFF1E293B)),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 36,
          width: double.infinity,
          child: Row(
            children: segments.map((seg) {
              final segSeconds = seg.end.difference(seg.start).inSeconds;
              final widthFrac = totalSeconds > 0 ? segSeconds / totalSeconds : 0;
              return Flexible(
                flex: (widthFrac * 1000).toInt().clamp(1, 1000),
                child: Container(
                  height: 36,
                  color: _postureColors[seg.posture] ?? Colors.grey,
                  child: Tooltip(
                    message:
                        '${seg.posture}\n${DateFormat.Hm().format(seg.start)} - ${DateFormat.Hm().format(seg.end)} (${(seg.end.difference(seg.start).inSeconds / 60).toStringAsFixed(1)} min)',
                  ),
                ),
              );
            }).toList(growable: false) as List<Widget>,
          ),
        ),
        const SizedBox(height: 8),
        // Timeline axis
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(DateFormat.Hm().format(minTime), style: const TextStyle(fontSize: 12, color: Color(0xFF64748B))),
            Text(DateFormat.Hm().format(maxTime), style: const TextStyle(fontSize: 12, color: Color(0xFF64748B))),
          ],
        ),
        const SizedBox(height: 8),
        // Legend
        Wrap(
          spacing: 12,
          runSpacing: 4,
          children: _postureColors.entries.map((e) => _buildLegendItem(e.key, e.value)).toList(),
        ),
        const SizedBox(height: 16),
      ],
    );
  }

  @override
  void initState() {
    super.initState();
    _loadProgressData();
  }

  Future<void> _loadProgressData() async {
    final data = await DatabaseService.getPostureProgress(_selectedPeriod);
    _postureData = _filterDataForPeriod(data);
    _generateLineChartData();
    _generatePieChartData();
    
    // Load achievements and streak data
    _achievements = await AchievementService.updateAchievements();
    _streakData = await AchievementService.loadStreakData();
    
    setState(() {});
  }

  List<PostureData> _filterDataForPeriod(List<PostureData> data) {
    final now = DateTime.now();
    if (_selectedPeriod == '3hours') {
      final threeHoursAgo = now.subtract(const Duration(hours: 3));
      return data.where((d) => d.timestamp.isAfter(threeHoursAgo)).toList();
    } else if (_selectedPeriod == 'today') {
      return data.where((d) => d.timestamp.day == now.day && d.timestamp.month == now.month && d.timestamp.year == now.year).toList();
    } else if (_selectedPeriod == 'week') {
      final weekAgo = now.subtract(const Duration(days: 6));
      return data.where((d) => d.timestamp.isAfter(weekAgo)).toList();
    }
    return data;
  }

  void _generateLineChartData() {
    _lineChartData.clear();
    if (_postureData.isEmpty) return;
    if (_selectedPeriod == 'today' || _selectedPeriod == '3hours') {
      // Group by hour
      final Map<int, List<PostureData>> hourGroups = {};
      for (var d in _postureData) {
        int hour = d.timestamp.hour;
        hourGroups.putIfAbsent(hour, () => []).add(d);
      }
      final sortedHours = hourGroups.keys.toList()..sort();
      for (var hour in sortedHours) {
        final group = hourGroups[hour]!;
        // Calculate % of good posture in this hour
        int good = group.where((e) => e.posture == 'Ideal').length;
        double percent = group.isNotEmpty ? (good / group.length) * 100 : 0;
        _lineChartData.add(FlSpot(hour.toDouble(), percent));
      }
    } else if (_selectedPeriod == 'week') {
      // Group by weekday
      final Map<int, List<PostureData>> dayGroups = {};
      for (var d in _postureData) {
        int weekday = d.timestamp.weekday; // 1=Mon, 7=Sun
        dayGroups.putIfAbsent(weekday, () => []).add(d);
      }
      for (int i = 1; i <= 7; i++) {
        final group = dayGroups[i] ?? [];
        int good = group.where((e) => e.posture == 'Ideal').length;
        double percent = group.isNotEmpty ? (good / group.length) * 100 : 0;
        _lineChartData.add(FlSpot(i.toDouble(), percent));
      }
    }
  }

  void _generatePieChartData() {
    _postureCounts = {
      'Ideal': 0,
      'Bent Forward': 0,
      'Bent Backward': 0,
      'Bent Right Side': 0,
      'Bent Left Side': 0,
      'Twisted Clockwise': 0,
      'Twisted Anticlockwise': 0,
    };
    for (var d in _postureData) {
      if (_postureCounts.containsKey(d.posture)) {
        _postureCounts[d.posture] = _postureCounts[d.posture]! + 1;
      }
    }
    int total = _postureCounts.values.fold(0, (a, b) => a + b);
    _pieChartData = _postureCounts.entries.map((entry) {
      final percent = total > 0 ? (entry.value / total) * 100 : 0.0;
      return PieChartSectionData(
        color: _postureColors[entry.key]!,
        value: percent,
        title: percent > 0 ? '${percent.toStringAsFixed(0)}%' : '',
        radius: 38,
        titleStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.white),
      );
    }).toList();
  }

  Future<void> _exportToPDF() async {
    try {
      await DatabaseService.exportToPDF(_selectedPeriod);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('PDF report has been downloaded to your device'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Failed to generate PDF report'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  String _getXAxisLabel() {
    switch (_selectedPeriod) {
      case 'today':
      case '3hours':
        return 'Hour of Day';
      case 'week':
        return 'Day of Week';
      default:
        return 'Time';
    }
  }

  String _getYAxisLabel() {
    return '% Good Posture';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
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
                      'Progress',
                      style: TextStyle(
                        fontSize: MediaQuery.of(context).size.width < 400 ? 24 : 28,
                        fontWeight: FontWeight.bold,
                        color: Theme.of(context).textTheme.bodyLarge?.color,
                      ),
                    ),
                  ),
                  ElevatedButton.icon(
                    onPressed: _exportToPDF,
                    icon: const Icon(Icons.download, size: 20),
                    label: const Text('Report'),
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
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
              const SizedBox(height: 24),
              // Period Selection
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    _buildPeriodButton('3hours', '3 Hours'),
                    _buildPeriodButton('today', 'Today'),
                    _buildPeriodButton('week', 'Week'),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              // Statistics Cards
              Row(
                children: [
                  Expanded(
                    child: _buildStatCard(
                      Icons.accessibility_new,
                      _postureData.length.toString(),
                      'Total Readings',
                      const Color(0xFF2563EB),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _buildStatCard(
                      Icons.check_circle,
                      _getIdealPosturePercentage(),
                      'Ideal Posture',
                      const Color(0xFF10B981),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              // Line Chart
              Container(
                padding: const EdgeInsets.all(16),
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
                      'Posture Trend',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF1E293B),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Y-Axis: ${_getYAxisLabel()}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xFF64748B),
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                        Text(
                          'X-Axis: ${_getXAxisLabel()}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xFF64748B),
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    SizedBox(
                      height: 180,
                      child: _lineChartData.isEmpty
                          ? const Center(child: Text('No data'))
                          : LineChart(
                              LineChartData(
                                gridData: FlGridData(show: true, drawVerticalLine: true, horizontalInterval: 20, verticalInterval: 1),
                                titlesData: FlTitlesData(
                                  leftTitles: AxisTitles(
                                    sideTitles: SideTitles(
                                      showTitles: true,
                                      reservedSize: 40,
                                      getTitlesWidget: (value, meta) {
                                        return Text(
                                          '${value.toInt()}%',
                                          style: const TextStyle(fontSize: 12),
                                        );
                                      },
                                    ),
                                  ),
                                  bottomTitles: AxisTitles(
                                    sideTitles: SideTitles(
                                      showTitles: true,
                                      getTitlesWidget: (value, meta) {
                                        if (_selectedPeriod == 'week') {
                                          const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
                                          if (value.toInt() >= 1 && value.toInt() <= 7) {
                                            return Text(days[value.toInt() - 1]);
                                          }
                                        } else {
                                          return Text('${value.toInt()}');
                                        }
                                        return const Text('');
                                      },
                                    ),
                                  ),
                                  rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                                  topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                                ),
                                borderData: FlBorderData(show: true),
                                lineBarsData: [
                                  LineChartBarData(
                                    spots: _lineChartData,
                                    isCurved: true,
                                    color: const Color(0xFF2563EB),
                                    barWidth: 3,
                                    dotData: const FlDotData(show: true),
                                  ),
                                ],
                              ),
                            ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              // Pie Chart
              Container(
                padding: const EdgeInsets.all(16),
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
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    const Text(
                      'Posture Distribution',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF1E293B),
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Time spent in each posture type',
                      style: TextStyle(
                        fontSize: 12,
                        color: Color(0xFF64748B),
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      height: 140,
                      child: _pieChartData.isEmpty
                          ? const Center(child: Text('No data'))
                          : PieChart(
                              PieChartData(
                                sections: _pieChartData,
                                centerSpaceRadius: 28,
                                sectionsSpace: 2,
                              ),
                            ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 16,
                      runSpacing: 4,
                      children: [
                        _buildLegendItem('Ideal', const Color(0xFF10B981)),
                        _buildLegendItem('Bent Forward', const Color(0xFFF59E0B)),
                        _buildLegendItem('Bent Backward', const Color(0xFF6366F1)),
                        _buildLegendItem('Bent Right Side', const Color(0xFF38BDF8)),
                        _buildLegendItem('Bent Left Side', const Color(0xFFEF4444)),
                        _buildLegendItem('Twisted Clockwise', const Color(0xFF8B5CF6)),
                        _buildLegendItem('Twisted Anticlockwise', const Color(0xFFFB7185)),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              // Insights
              Container(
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
                    Text(
                      _selectedPeriod == '3hours' ? 'Recent Insights' :
                      _selectedPeriod == 'today' ? 'Daily Insights' : 'Weekly Insights',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF1E293B),
                      ),
                    ),
                    const SizedBox(height: 16),
                    _buildInsightRow(
                      'Best Period',
                      _getBestPeriod(),
                    ),
                    _buildInsightRow(
                      'Areas to Improve',
                      _getMostFrequentNonIdealPosture(),
                    ),
                    _buildInsightRow('Monitoring Streak', _getMonitoringStreak()),
                    const SizedBox(height: 16),
                    _buildRecommendationSection(),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              // Streaks & Achievements
              Container(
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
                    Row(
                      children: [
                        const Icon(Icons.emoji_events, color: Color(0xFFF59E0B), size: 24),
                        const SizedBox(width: 8),
                        const Text(
                          'Streaks & Achievements',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF1E293B),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    // Current Streak
                    if (_streakData != null) ...[
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF3C7),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFF59E0B).withOpacity(0.3)),
                        ),
                        child: Row(
                          children: [
                            const Text('🔥', style: TextStyle(fontSize: 24)),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${_streakData!.currentStreak} Day Streak',
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF92400E),
                                    ),
                                  ),
                                  Text(
                                    'Longest: ${_streakData!.longestStreak} days • Total: ${_streakData!.totalDays} days',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: Color(0xFF92400E),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                    // Achievements Grid
                    const Text(
                      'Achievements',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF1E293B),
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      height: 400, // Fixed height to prevent overflow
                      child: GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          crossAxisSpacing: 8,
                          mainAxisSpacing: 8,
                          childAspectRatio: 1.1, // Slightly more compact
                        ),
                        itemCount: _achievements.length,
                        itemBuilder: (context, index) {
                          final achievement = _achievements[index];
                          return _buildAchievementCard(achievement);
                        },
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 40), // Extra bottom padding to prevent overflow
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPeriodButton(String period, String label) {
    final isSelected = _selectedPeriod == period;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          setState(() {
            _selectedPeriod = period;
          });
          _loadProgressData();
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: isSelected ? const Color(0xFF2563EB) : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: isSelected ? Colors.white : Theme.of(context).textTheme.bodyMedium?.color?.withOpacity(0.7),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStatCard(IconData icon, String value, String label, Color color) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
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
          Icon(icon, color: color, size: 24),
          const SizedBox(height: 8),
          Text(
            value,
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: Color(0xFF1E293B),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              color: Color(0xFF64748B),
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildLegendItem(String label, Color color) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            label,
            style: const TextStyle(
              fontSize: 14,
              color: Color(0xFF1E293B),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInsightRow(String title, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            title,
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

  String _getMostFrequentNonIdealPosture() {
    final filtered = Map.of(_postureCounts)..remove('Ideal');
    String? maxPosture;
    int maxCount = 0;
    filtered.forEach((posture, count) {
      if (count > maxCount) {
        maxCount = count;
        maxPosture = posture;
      }
    });
    if (maxPosture != null && maxCount > 0) {
      return '$maxPosture (${maxCount} times)';
    }
    return 'No issues';
  }

  String _getBestPeriod() {
    if (_lineChartData.isEmpty) return 'No data';
    if (_selectedPeriod == 'week') {
      // Find the day with the highest % good posture
      final days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
      int maxIndex = 0;
      double maxValue = 0;
      for (int i = 0; i < _lineChartData.length; i++) {
        if (_lineChartData[i].y > maxValue) {
          maxValue = _lineChartData[i].y;
          maxIndex = i;
        }
      }
      return '${days[maxIndex]} (${maxValue.toStringAsFixed(0)}%)';
    } else {
      // Find the hour with the highest % good posture
      int maxIndex = 0;
      double maxValue = 0;
      for (int i = 0; i < _lineChartData.length; i++) {
        if (_lineChartData[i].y > maxValue) {
          maxValue = _lineChartData[i].y;
          maxIndex = i;
        }
      }
      int hour = _lineChartData[maxIndex].x.toInt();
      String period = hour < 12 ? 'AM' : 'PM';
      int displayHour = hour % 12 == 0 ? 12 : hour % 12;
      return '$displayHour:00 $period (${maxValue.toStringAsFixed(0)}%)';
    }
  }

  String _getMonitoringStreak() {
    if (_postureData.isEmpty) return '0 days';
    // Get unique days with data
    final days = _postureData.map((d) => DateTime(d.timestamp.year, d.timestamp.month, d.timestamp.day)).toSet().toList();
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

  String _getIdealPosturePercentage() {
    if (_postureData.isEmpty) return '0%';
    final idealCount = _postureData.where((d) => d.posture == 'Ideal').length;
    final percentage = (idealCount / _postureData.length) * 100;
    return '${percentage.toStringAsFixed(0)}%';
  }

  Widget _buildRecommendationSection() {
    String rec = _generateRecommendation();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Personalized Recommendation',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: Color(0xFF2563EB),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          rec,
          style: const TextStyle(
            fontSize: 14,
            color: Color(0xFF475569),
          ),
        ),
      ],
    );
  }

  String _generateRecommendation() {
    if (_postureData.isEmpty) return 'Keep monitoring your posture for more insights!';
    String mostFrequent = _getMostFrequentNonIdealPosture();
    if (mostFrequent.contains('No major issues')) {
      return 'Great job! You maintained good posture most of the time. Keep it up!';
    }
    // Find the hour/day with most non-ideal postures
    Map<int, int> hourCounts = {};
    for (var d in _postureData) {
      if (d.posture != 'Ideal') {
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
      String period = worstHour! < 12 ? 'AM' : 'PM';
      int displayHour = worstHour! % 12 == 0 ? 12 : worstHour! % 12;
      timeAdvice = 'Pay extra attention to your posture around $displayHour:00 $period.';
    }
    String postureAdvice = '';
    if (mostFrequent.contains('Bent Forward')) {
      postureAdvice = 'Try to keep your head aligned with your spine. Take regular breaks from screens.';
    } else if (mostFrequent.contains('Bent Backward')) {
      postureAdvice = 'Sit back in your chair and use lumbar support if possible.';
    } else if (mostFrequent.contains('Bent Right Side')) {
      postureAdvice = 'Open up your chest and roll your shoulders back periodically.';
    } else if (mostFrequent.contains('Bent Left Side')) {
      postureAdvice = 'Balance your weight evenly on both sides when sitting.';
    } else if (mostFrequent.contains('Twisted Clockwise')) {
      postureAdvice = 'Try to sit upright and avoid slumping.';
    } else if (mostFrequent.contains('Twisted Anticlockwise')) {
      postureAdvice = 'Sit fully back in your chair for better support.';
    }
    return '$mostFrequent\n$postureAdvice${timeAdvice.isNotEmpty ? '\n$timeAdvice' : ''}';
  }

  Widget _buildAchievementCard(Achievement achievement) {
    final isUnlocked = achievement.isUnlocked;
    final progress = achievement.progressPercentage;
    
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: isUnlocked ? const Color(0xFFFEF3C7) : Colors.grey.shade100,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isUnlocked 
              ? const Color(0xFFF59E0B).withOpacity(0.5)
              : Colors.grey.shade300,
          width: isUnlocked ? 2 : 1,
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          // Achievement Icon
          Text(
            achievement.iconPath,
            style: TextStyle(
              fontSize: 24,
              color: isUnlocked ? const Color(0xFFF59E0B) : Colors.grey.shade400,
            ),
          ),
          const SizedBox(height: 4),
          // Achievement Title
          Text(
            achievement.title,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: isUnlocked ? const Color(0xFF92400E) : Colors.grey.shade600,
            ),
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 2),
          // Progress Bar
          if (!isUnlocked) ...[
            const SizedBox(height: 4),
            LinearProgressIndicator(
              value: progress,
              backgroundColor: Colors.grey.shade300,
              valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFFF59E0B)),
            ),
            const SizedBox(height: 2),
            Text(
              '${achievement.currentValue}/${achievement.targetValue}',
              style: TextStyle(
                fontSize: 8,
                color: Colors.grey.shade600,
              ),
            ),
          ] else ...[
            const SizedBox(height: 2),
            const Icon(
              Icons.check_circle,
              color: Color(0xFF10B981),
              size: 12,
            ),
          ],
        ],
      ),
    );
  }
}