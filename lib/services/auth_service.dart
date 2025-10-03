import 'dart:io';
import 'dart:convert';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AuthService {
  static const String _usersFileName = 'users.csv';
  static const String _currentUserKey = 'current_user';

  static Future<String> get _localPath async {
    final directory = await getApplicationDocumentsDirectory();
    return directory.path;
  }

  static Future<File> get _usersFile async {
    final path = await _localPath;
    return File('$path/$_usersFileName');
  }

  static Future<void> _initializeUsersFile() async {
    final file = await _usersFile;
    if (!await file.exists()) {
      await file.writeAsString('id,name,email,password,createdAt,signInStatus\n');
    }
  }

  static Future<bool> signup(String name, String email, String password) async {
    try {
      await _initializeUsersFile();
      
      // Check if user already exists
      final existingUser = await _findUserByEmail(email);
      if (existingUser != null) {
        return false;
      }

      final user = {
        'id': DateTime.now().millisecondsSinceEpoch.toString(),
        'name': name,
        'email': email.toLowerCase(),
        'password': password, // In production, this should be hashed
        'createdAt': DateTime.now().toIso8601String(),
      };

      // Set all users' signInStatus to 0, new user to 1
      await _setAllUsersSignInStatus(0);
      user['signInStatus'] = '1';

      final file = await _usersFile;
      final csvRow = '${user['id']},"${user['name']}","${user['email']}","${user['password']}","${user['createdAt']}",${user['signInStatus']}\n';
      await file.writeAsString(csvRow, mode: FileMode.append);

      // Set as current user
      await setCurrentUser(user);
      
      return true;
    } catch (error) {
      print('Error during signup: $error');
      return false;
    }
  }

  static Future<bool> login(String email, String password) async {
    try {
      final user = await _findUserByEmail(email.toLowerCase());
      if (user != null && user['password'] == password) {
        await _setAllUsersSignInStatus(0);
        await _setUserSignInStatus(user['id']!, 1);
        user['signInStatus'] = '1';
        await setCurrentUser(user);
        return true;
      }
      return false;
    } catch (error) {
      print('Error during login: $error');
      return false;
    }
  }

  static Future<Map<String, String>?> _findUserByEmail(String email) async {
    try {
      await _initializeUsersFile();
      final file = await _usersFile;
      final contents = await file.readAsString();
      final lines = contents.split('\n').skip(1); // Skip header
      
      for (final line in lines) {
        if (line.trim().isNotEmpty) {
          final parts = _parseCSVLine(line);
          if (parts.length >= 6 && parts[2].toLowerCase() == email.toLowerCase()) {
            return {
              'id': parts[0],
              'name': parts[1],
              'email': parts[2],
              'password': parts[3],
              'createdAt': parts[4],
              'signInStatus': parts[5],
            };
          }
        }
      }
      return null;
    } catch (error) {
      print('Error finding user: $error');
      return null;
    }
  }

  static Future<Map<String, String>?> getCurrentUser() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final userJson = prefs.getString(_currentUserKey);
      if (userJson != null) {
        final userMap = json.decode(userJson) as Map<String, dynamic>;
        return userMap.map((key, value) => MapEntry(key, value.toString()));
      }
      return null;
    } catch (error) {
      print('Error getting current user: $error');
      return null;
    }
  }

  static Future<void> setCurrentUser(Map<String, String> user) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_currentUserKey, json.encode(user));
    } catch (error) {
      print('Error setting current user: $error');
    }
  }

  static Future<bool> isAuthenticated() async {
    final user = await getCurrentUser();
    return user != null;
  }

  static Future<void> logout() async {
    try {
      final user = await getCurrentUser();
      if (user != null) {
        await _setUserSignInStatus(user['id']!, 0);
      }
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_currentUserKey);
    } catch (error) {
      print('Error during logout: $error');
    }
  }

  // Set signInStatus for all users
  static Future<void> _setAllUsersSignInStatus(int status) async {
    await _initializeUsersFile();
    final file = await _usersFile;
    final contents = await file.readAsString();
    final lines = contents.split('\n');
    if (lines.length <= 1) return;
    final header = lines[0];
    final updated = <String>[header];
    for (int i = 1; i < lines.length; i++) {
      final line = lines[i];
      if (line.trim().isEmpty) continue;
      final parts = _parseCSVLine(line);
      if (parts.length < 6) continue;
      parts[5] = status.toString();
      updated.add(parts.join(','));
    }
    await file.writeAsString(updated.join('\n') + '\n');
  }

  // Set signInStatus for a specific user by id
  static Future<void> _setUserSignInStatus(String userId, int status) async {
    await _initializeUsersFile();
    final file = await _usersFile;
    final contents = await file.readAsString();
    final lines = contents.split('\n');
    if (lines.length <= 1) return;
    final header = lines[0];
    final updated = <String>[header];
    for (int i = 1; i < lines.length; i++) {
      final line = lines[i];
      if (line.trim().isEmpty) continue;
      final parts = _parseCSVLine(line);
      if (parts.length < 6) continue;
      if (parts[0] == userId) {
        parts[5] = status.toString();
      }
      updated.add(parts.join(','));
    }
    await file.writeAsString(updated.join('\n') + '\n');
  }

  // Get user with signInStatus == 1
  static Future<Map<String, String>?> getSignedInUser() async {
    await _initializeUsersFile();
    final file = await _usersFile;
    final contents = await file.readAsString();
    final lines = contents.split('\n').skip(1); // skip header
    for (final line in lines) {
      if (line.trim().isEmpty) continue;
      final parts = _parseCSVLine(line);
      if (parts.length >= 6 && parts[5] == '1') {
        return {
          'id': parts[0],
          'name': parts[1],
          'email': parts[2],
          'password': parts[3],
          'createdAt': parts[4],
          'signInStatus': parts[5],
        };
      }
    }
    return null;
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