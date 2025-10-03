class Achievement {
  final String id;
  final String title;
  final String description;
  final String iconPath;
  final int targetValue;
  final int currentValue;
  final bool isUnlocked;
  final AchievementType type;

  Achievement({
    required this.id,
    required this.title,
    required this.description,
    required this.iconPath,
    required this.targetValue,
    required this.currentValue,
    required this.isUnlocked,
    required this.type,
  });

  double get progressPercentage => targetValue > 0 ? (currentValue / targetValue).clamp(0.0, 1.0) : 0.0;

  Achievement copyWith({
    String? id,
    String? title,
    String? description,
    String? iconPath,
    int? targetValue,
    int? currentValue,
    bool? isUnlocked,
    AchievementType? type,
  }) {
    return Achievement(
      id: id ?? this.id,
      title: title ?? this.title,
      description: description ?? this.description,
      iconPath: iconPath ?? this.iconPath,
      targetValue: targetValue ?? this.targetValue,
      currentValue: currentValue ?? this.currentValue,
      isUnlocked: isUnlocked ?? this.isUnlocked,
      type: type ?? this.type,
    );
  }
}

enum AchievementType {
  streak,
  totalReadings,
  idealPosture,
  perfectDay,
  consistency,
  improvement,
}

class StreakData {
  final int currentStreak;
  final int longestStreak;
  final int totalDays;
  final DateTime? lastActiveDate;

  StreakData({
    required this.currentStreak,
    required this.longestStreak,
    required this.totalDays,
    this.lastActiveDate,
  });
} 