class ChatbotService {
  static final Map<String, String> _responses = {
    // Posture-related responses
    'posture': 'Good posture involves keeping your head directly over your shoulders, shoulders back and relaxed, and maintaining the natural curves of your spine. Regular breaks and exercises can help maintain proper alignment.',
    
    'neck pain': 'Neck pain is often caused by forward head posture, where your head juts forward from your shoulders. This puts extra strain on your neck muscles. Try chin tucks, neck stretches, and ensure your computer screen is at eye level.',
    
    'back pain': 'Back pain can result from poor posture, weak core muscles, or prolonged sitting. Strengthen your core, take regular breaks to stand and stretch, and ensure your workspace is ergonomically set up.',
    
    'exercises': 'Great posture exercises include: 1) Chin tucks - pull your chin back like making a double chin, 2) Wall angels - stand against a wall and move your arms up and down, 3) Cat-cow stretches, 4) Planks for core strength.',
    
    'sitting': 'When sitting: Keep your feet flat on the floor, your back against the chair, shoulders relaxed, and take breaks every 30-45 minutes. Your computer screen should be at eye level to prevent neck strain.',
    
    'forward head': 'Forward head posture occurs when your head moves forward from its neutral position. This is common with computer work. Strengthen your deep neck flexors with chin tucks and stretch your chest muscles.',
    
    'rounded shoulders': 'Rounded shoulders happen when your shoulders roll forward, often from hunching over devices. Strengthen your upper back muscles with rows and reverse flies, and stretch your chest muscles.',
    
    'hunched back': 'A hunched back or excessive thoracic kyphosis can develop from poor posture habits. Focus on thoracic extension exercises, strengthen your upper back, and be mindful of your posture throughout the day.',
    
    // Health and wellness
    'sleep': 'Good sleep posture is important too! Sleep on your back or side with proper pillow support. Avoid sleeping on your stomach as it can strain your neck and back.',
    
    'ergonomics': 'Proper ergonomics can prevent many posture problems. Ensure your monitor is at eye level, feet flat on the floor, and your keyboard and mouse are at elbow height. Consider a standing desk for variety.',
    
    'stress': 'Stress can contribute to muscle tension and poor posture. Practice relaxation techniques, deep breathing, and regular physical activity to manage stress and maintain better posture.',
    
    'stretching': 'Regular stretching is crucial for maintaining flexibility and good posture. Focus on chest stretches, hip flexor stretches, and neck stretches. Hold each stretch for 30 seconds and breathe deeply.',
    
    // New topics
    'hydration': 'Staying hydrated helps your muscles and joints function optimally. Aim to drink water regularly throughout the day, especially if you are working at a desk for long periods.',
    
    'eye strain': 'To reduce eye strain, follow the 20-20-20 rule: every 20 minutes, look at something 20 feet away for 20 seconds. Adjust your screen brightness and position to reduce glare.',
    
    'standing desk': 'Standing desks can help reduce the risks of prolonged sitting. Alternate between sitting and standing, and ensure your desk and monitor are at the correct height.',
    
    'breaks': 'Taking regular breaks improves both posture and productivity. Stand up, stretch, and move around every 30-45 minutes to keep your body and mind fresh.',
    
    'productivity': 'Good posture and regular movement can boost your productivity and focus. Organize your workspace and take short breaks to stay energized.',
    
    'motivation': 'Remember, small consistent changes lead to big results! Celebrate your progress and keep going—you are doing great!',
    
    'device use': 'Limit prolonged use of phones and tablets. Hold devices at eye level and take frequent breaks to avoid tech neck and hand strain.',
    
    'reminder': 'Set posture reminders on your phone or computer to check your alignment throughout the day. Consistency is key!',
    
    'nutrition': 'A balanced diet supports muscle and bone health. Include plenty of fruits, vegetables, lean proteins, and calcium-rich foods in your meals.',
    
    'encouragement': 'You are making positive changes for your health! Keep up the good work and remember to be kind to yourself on your journey.',
    
    'default': 'I\'m here to help with posture, health, and wellness questions! I can provide advice on exercises, ergonomics, common posture problems, healthy habits, and more. What would you like to know about?'
  };

  static Future<String> getResponse(String userMessage) async {
    final lowercaseMessage = userMessage.toLowerCase();
    
    // Find the best matching response
    for (final entry in _responses.entries) {
      if (entry.key != 'default' && lowercaseMessage.contains(entry.key)) {
        return entry.value;
      }
    }
    
    // Check for specific question patterns
    if (lowercaseMessage.contains('exercise') || lowercaseMessage.contains('workout')) {
      return _responses['exercises']!;
    }
    
    if (lowercaseMessage.contains('pain') && lowercaseMessage.contains('neck')) {
      return _responses['neck pain']!;
    }
    
    if (lowercaseMessage.contains('pain') && lowercaseMessage.contains('back')) {
      return _responses['back pain']!;
    }
    
    if (lowercaseMessage.contains('sit') || lowercaseMessage.contains('desk')) {
      return _responses['sitting']!;
    }
    
    if (lowercaseMessage.contains('stretch')) {
      return _responses['stretching']!;
    }
    
    if (lowercaseMessage.contains('drink') || lowercaseMessage.contains('water') || lowercaseMessage.contains('hydration')) {
      return _responses['hydration']!;
    }
    
    if (lowercaseMessage.contains('eye') || lowercaseMessage.contains('strain')) {
      return _responses['eye strain']!;
    }
    
    if (lowercaseMessage.contains('stand') || lowercaseMessage.contains('standing desk')) {
      return _responses['standing desk']!;
    }
    
    if (lowercaseMessage.contains('break') || lowercaseMessage.contains('rest')) {
      return _responses['breaks']!;
    }
    
    if (lowercaseMessage.contains('productivity') || lowercaseMessage.contains('focus')) {
      return _responses['productivity']!;
    }
    
    if (lowercaseMessage.contains('motivation') || lowercaseMessage.contains('encourage')) {
      return _responses['motivation']!;
    }
    
    if (lowercaseMessage.contains('phone') || lowercaseMessage.contains('tablet') || lowercaseMessage.contains('device')) {
      return _responses['device use']!;
    }
    
    if (lowercaseMessage.contains('remind')) {
      return _responses['reminder']!;
    }
    
    if (lowercaseMessage.contains('food') || lowercaseMessage.contains('diet') || lowercaseMessage.contains('nutrition')) {
      return _responses['nutrition']!;
    }
    
    if (lowercaseMessage.contains('encourage') || lowercaseMessage.contains('support')) {
      return _responses['encouragement']!;
    }
    
    // Default response
    return _responses['default']!;
  }
}