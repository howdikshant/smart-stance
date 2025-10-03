import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/achievement.dart';
import '../models/posture_data.dart';
import 'database_service.dart';

class AchievementService {
  static const String _achievementsKey = 'achievements';
  static const String _streakKey = 'streak_data';

  // Initialize default achievements
  static List<Achievement> getDefaultAchievements() {
    return [
      Achievement(
        id: 'first_day',
        title: 'First Steps',
        description: 'Complete your first day of posture monitoring',
        iconPath: '🔥',
        targetValue: 1,
        currentValue: 0,
        isUnlocked: false,
        type: AchievementType.streak,
      ),
      Achievement(
        id: 'week_streak',
        title: 'Week Warrior',
        description: 'Maintain a 7-day monitoring streak',
        iconPath: '📅',
        targetValue: 7,
        currentValue: 0,
        isUnlocked: false,
        type: AchievementType.streak,
      ),
      Achievement(
        id: 'month_streak',
        title: 'Monthly Master',
        description: 'Maintain a 30-day monitoring streak',
        iconPath: '🏆',
        targetValue: 30,
        currentValue: 0,
        isUnlocked: false,
        type: AchievementType.streak,
      ),
      Achievement(
        id: 'hundred_readings',
        title: 'Data Collector',
        description: 'Record 100 posture readings',
        iconPath: '📊',
        targetValue: 100,
        currentValue: 0,
        isUnlocked: false,
        type: AchievementType.totalReadings,
      ),
      Achievement(
        id: 'thousand_readings',
        title: 'Data Master',
        description: 'Record 1,000 posture readings',
        iconPath: '📈',
        targetValue: 1000,
        currentValue: 0,
        isUnlocked: false,
        type: AchievementType.totalReadings,
      ),
      Achievement(
        id: 'eighty_percent',
        title: 'Posture Pro',
        description: 'Maintain 80% ideal posture for a day',
        iconPath: '✨',
        targetValue: 80,
        currentValue: 0,
        isUnlocked: false,
        type: AchievementType.idealPosture,
      ),
      Achievement(
        id: 'perfect_day',
        title: 'Perfect Posture',
        description: 'Achieve 100% ideal posture for a day',
        iconPath: '👑',
        targetValue: 100,
        currentValue: 0,
        isUnlocked: false,
        type: AchievementType.perfectDay,
      ),
      Achievement(
        id: 'consistency',
        title: 'Consistency King',
        description: 'Monitor posture for 5 consecutive days',
        iconPath: '⚡',
        targetValue: 5,
        currentValue: 0,
        isUnlocked: false,
        type: AchievementType.consistency,
      ),
      Achievement(
        id: 'improvement',
        title: 'Improvement Hero',
        description: 'Improve your posture percentage by 20%',
        iconPath: '🚀',
        targetValue: 20,
        currentValue: 0,
        isUnlocked: false,
        type: AchievementType.improvement,
      ),
    ];
  }

  // Load achievements from storage
  static Future<List<Achievement>> loadAchievements() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final achievementsJson = prefs.getString(_achievementsKey);
      
      if (achievementsJson != null) {
        final List<dynamic> data = json.decode(achievementsJson);
        return data.map((json) => _achievementFromJson(json)).toList();
      }
      
      return getDefaultAchievements();
    } catch (e) {
      print('Error loading achievements: $e');
      return getDefaultAchievements();
    }
  }

  // Save achievements to storage
  static Future<void> saveAchievements(List<Achievement> achievements) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final achievementsJson = json.encode(achievements.map((a) => _achievementToJson(a)).toList());
      await prefs.setString(_achievementsKey, achievementsJson);
    } catch (e) {
      print('Error saving achievements: $e');
    }
  }

  // Update achievements based on current data
  static Future<List<Achievement>> updateAchievements() async {
    final achievements = await loadAchievements();
    final data = await DatabaseService.getPostureProgress('all');
    
    if (data.isEmpty) return achievements;

    // Calculate statistics
    final totalReadings = data.length;
    final idealReadings = data.where((d) => d.posture == 'Ideal').length;
    final idealPercentage = totalReadings > 0 ? (idealReadings / totalReadings) * 100 : 0;
    
    // Calculate streak
    final streakData = await calculateStreak(data);
    
    // Group by day to check for perfect days
    final Map<String, List<PostureData>> dayGroups = {};
    for (var d in data) {
      final date = '${d.timestamp.year}-${d.timestamp.month.toString().padLeft(2, '0')}-${d.timestamp.day.toString().padLeft(2, '0')}';
      dayGroups.putIfAbsent(date, () => []).add(d);
    }
    
    int perfectDays = 0;
    int daysWith80Percent = 0;
    
    for (var dayData in dayGroups.values) {
      final dayIdeal = dayData.where((d) => d.posture == 'Ideal').length;
      final dayPercentage = dayData.isNotEmpty ? (dayIdeal / dayData.length) * 100 : 0;
      
      if (dayPercentage == 100) perfectDays++;
      if (dayPercentage >= 80) daysWith80Percent++;
    }

    // Update achievements
    final updatedAchievements = achievements.map((achievement) {
      switch (achievement.id) {
        case 'first_day':
          return achievement.copyWith(
            currentValue: streakData.totalDays > 0 ? 1 : 0,
            isUnlocked: streakData.totalDays > 0,
          );
        case 'week_streak':
          return achievement.copyWith(
            currentValue: streakData.currentStreak,
            isUnlocked: streakData.currentStreak >= 7,
          );
        case 'month_streak':
          return achievement.copyWith(
            currentValue: streakData.currentStreak,
            isUnlocked: streakData.currentStreak >= 30,
          );
        case 'hundred_readings':
          return achievement.copyWith(
            currentValue: totalReadings,
            isUnlocked: totalReadings >= 100,
          );
        case 'thousand_readings':
          return achievement.copyWith(
            currentValue: totalReadings,
            isUnlocked: totalReadings >= 1000,
          );
        case 'eighty_percent':
          return achievement.copyWith(
            currentValue: idealPercentage.round(),
            isUnlocked: idealPercentage >= 80,
          );
        case 'perfect_day':
          return achievement.copyWith(
            currentValue: perfectDays,
            isUnlocked: perfectDays > 0,
          );
        case 'consistency':
          return achievement.copyWith(
            currentValue: streakData.currentStreak,
            isUnlocked: streakData.currentStreak >= 5,
          );
        case 'improvement':
          // This would need historical data to calculate improvement
          return achievement;
        default:
          return achievement;
      }
    }).toList();

    await saveAchievements(updatedAchievements);
    return updatedAchievements;
  }

  // Calculate streak data
  static Future<StreakData> calculateStreak(List<PostureData> data) async {
    if (data.isEmpty) {
      return StreakData(currentStreak: 0, longestStreak: 0, totalDays: 0);
    }

    // Get unique days
    final days = data.map((d) => DateTime(d.timestamp.year, d.timestamp.month, d.timestamp.day)).toSet().toList();
    days.sort();

    int currentStreak = 1;
    int longestStreak = 1;
    DateTime? lastActiveDate;

    for (int i = days.length - 1; i > 0; i--) {
      final diff = days[i].difference(days[i - 1]).inDays;
      
      if (diff == 1) {
        currentStreak++;
        longestStreak = currentStreak > longestStreak ? currentStreak : longestStreak;
      } else {
        break;
      }
    }

    // Check if today is included
    final today = DateTime.now();
    final todayDate = DateTime(today.year, today.month, today.day);
    final yesterday = todayDate.subtract(const Duration(days: 1));
    
    if (days.contains(todayDate)) {
      lastActiveDate = todayDate;
    } else if (days.contains(yesterday)) {
      lastActiveDate = yesterday;
      currentStreak = 0; // Streak broken if not active today
    } else {
      currentStreak = 0; // Streak broken
    }

    return StreakData(
      currentStreak: currentStreak,
      longestStreak: longestStreak,
      totalDays: days.length,
      lastActiveDate: lastActiveDate,
    );
  }

  // Save streak data
  static Future<void> saveStreakData(StreakData streakData) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final streakJson = json.encode({
        'currentStreak': streakData.currentStreak,
        'longestStreak': streakData.longestStreak,
        'totalDays': streakData.totalDays,
        'lastActiveDate': streakData.lastActiveDate?.toIso8601String(),
      });
      await prefs.setString(_streakKey, streakJson);
    } catch (e) {
      print('Error saving streak data: $e');
    }
  }

  // Load streak data
  static Future<StreakData> loadStreakData() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final streakJson = prefs.getString(_streakKey);
      
      if (streakJson != null) {
        final data = json.decode(streakJson);
        return StreakData(
          currentStreak: data['currentStreak'] ?? 0,
          longestStreak: data['longestStreak'] ?? 0,
          totalDays: data['totalDays'] ?? 0,
          lastActiveDate: data['lastActiveDate'] != null 
              ? DateTime.parse(data['lastActiveDate']) 
              : null,
        );
      }
      
      return StreakData(currentStreak: 0, longestStreak: 0, totalDays: 0);
    } catch (e) {
      print('Error loading streak data: $e');
      return StreakData(currentStreak: 0, longestStreak: 0, totalDays: 0);
    }
  }

  // Helper methods for JSON conversion
  static Map<String, dynamic> _achievementToJson(Achievement achievement) {
    return {
      'id': achievement.id,
      'title': achievement.title,
      'description': achievement.description,
      'iconPath': achievement.iconPath,
      'targetValue': achievement.targetValue,
      'currentValue': achievement.currentValue,
      'isUnlocked': achievement.isUnlocked,
      'type': achievement.type.index,
    };
  }

  static Achievement _achievementFromJson(Map<String, dynamic> json) {
    return Achievement(
      id: json['id'],
      title: json['title'],
      description: json['description'],
      iconPath: json['iconPath'],
      targetValue: json['targetValue'],
      currentValue: json['currentValue'],
      isUnlocked: json['isUnlocked'],
      type: AchievementType.values[json['type']],
    );
  }
} 