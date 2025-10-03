import 'dart:math';

// Posture classification ranges (x, y, z) - Non-overlapping ranges:
// Ideal:         x: 150 to 350,   y: -250 to -100, z: -1.5 to 1.5
// Forward:       x: 0 to 150,     y: -300 to -100, z: -2 to 1
// Backward:      x: 350 to 500,   y: -200 to 0,    z: -1 to 2
// Right side:    x: 150 to 350,   y: -100 to 0,    z: -2 to 1
// Left side:     x: -300 to 0,    y: -200 to 0,    z: -2 to 1

// Posture classification using distance-based approach with known posture coordinates
// Using existing posture names from the project

String classifyPosture(double x, double y, double z) {
  final knownPostures = {
    "Ideal": [300.0, -150.0, 0.0],
    "Bent Forward": [136.0, -150.0, -0.5],
    "Bent Backward": [340.0, -126.0, 0.4],
    "Bent Right Side": [180.0, -125.0, -0.1],
    "Bent Left Side": [-110.0, -114.0, -0.5],
  };

  String bestMatch = "Ideal";
  double minDistance = double.infinity;

  for (var entry in knownPostures.entries) {
    final p = entry.value;
    final dist = (x - p[0]) * (x - p[0]) + (y - p[1]) * (y - p[1]) + (z - p[2]) * (z - p[2]);
    if (dist < minDistance) {
      minDistance = dist;
      bestMatch = entry.key;
    }
  }

  return bestMatch;
}

int getPostureScore(Map<String, double> data) {
  final x = data['xAngle']!;
  final y = data['yAngle']!;
  final z = data['zAngle']!;
  final xDeviation = x.abs();
  final yDeviation = y.abs();
  final zDeviation = z.abs();
  const maxDeviation = 90.0; // Increased from 45 to be less sensitive
  final totalDeviation = xDeviation + yDeviation + zDeviation;
  final score = (100 - (totalDeviation / maxDeviation) * 100).clamp(0, 100);
  return score.round();
}

String getPostureRecommendation(String posture) {
  const recommendations = {
    'Ideal': 'Great job! Keep maintaining this posture.',
    'Bent Forward': 'Sit up straight and avoid bending forward.',
    'Bent Backward': 'Lean forward a bit to avoid bending backward.',
    'Bent Right Side': 'Try to keep your torso centered and avoid leaning right.',
    'Bent Left Side': 'Try to keep your torso centered and avoid leaning left.',
  };
  return recommendations[posture] ?? recommendations['Ideal']!;
}