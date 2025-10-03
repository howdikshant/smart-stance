class PostureData {
  final double xAngle;
  final double yAngle;
  final double zAngle;
  final String posture;
  final DateTime timestamp;

  PostureData({
    required this.xAngle,
    required this.yAngle,
    required this.zAngle,
    required this.posture,
    required this.timestamp,
  });

  Map<String, dynamic> toJson() {
    return {
      'xAngle': xAngle,
      'yAngle': yAngle,
      'zAngle': zAngle,
      'posture': posture,
      'timestamp': timestamp.toIso8601String(),
    };
  }

  factory PostureData.fromJson(Map<String, dynamic> json) {
    return PostureData(
      xAngle: json['xAngle'].toDouble(),
      yAngle: json['yAngle'].toDouble(),
      zAngle: json['zAngle'].toDouble(),
      posture: json['posture'],
      timestamp: DateTime.parse(json['timestamp']),
    );
  }
}