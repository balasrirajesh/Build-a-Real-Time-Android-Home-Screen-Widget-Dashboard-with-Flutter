import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class WidgetUpdateService {
  static const String taskStorageKey = 'user_tasks_list';
  static const String locationNameKey = 'user_location_name';
  static const String locationLatKey = 'user_location_lat';
  static const String locationLonKey = 'user_location_lon';

  // Default primary location: Hyderabad, India
  static const String defaultCity = 'Hyderabad, IN';
  static const double defaultLat = 17.3850;
  static const double defaultLon = 78.4867;

  Future<Map<String, dynamic>> getCurrentLocation() async {
    final prefs = await SharedPreferences.getInstance();
    final savedName = prefs.getString(locationNameKey);
    final savedLat = prefs.getDouble(locationLatKey);
    final savedLon = prefs.getDouble(locationLonKey);

    if (savedName != null && savedLat != null && savedLon != null) {
      return {'city': savedName, 'lat': savedLat, 'lon': savedLon};
    }

    return await detectLiveLocation();
  }

  Future<Map<String, dynamic>> detectLiveLocation() async {
    final prefs = await SharedPreferences.getInstance();
    try {
      final uri = Uri.parse('http://ip-api.com/json/');
      final response = await http.get(uri).timeout(const Duration(seconds: 5));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['status'] == 'success') {
          final city = '${data['city']}, ${data['countryCode']}';
          final double lat = (data['lat'] as num).toDouble();
          final double lon = (data['lon'] as num).toDouble();

          await prefs.setString(locationNameKey, city);
          await prefs.setDouble(locationLatKey, lat);
          await prefs.setDouble(locationLonKey, lon);

          return {'city': city, 'lat': lat, 'lon': lon};
        }
      }
    } catch (_) {}

    // Default location fallback: Hyderabad, India
    await prefs.setString(locationNameKey, defaultCity);
    await prefs.setDouble(locationLatKey, defaultLat);
    await prefs.setDouble(locationLonKey, defaultLon);

    return {'city': defaultCity, 'lat': defaultLat, 'lon': defaultLon};
  }

  Future<void> setLocation(String city, double lat, double lon) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(locationNameKey, city);
    await prefs.setDouble(locationLatKey, lat);
    await prefs.setDouble(locationLonKey, lon);
    await updateWeatherWidget();
  }

  Future<void> updateWeatherWidget() async {
    try {
      final loc = await getCurrentLocation();
      final double lat = loc['lat'];
      final double lon = loc['lon'];
      final String city = loc['city'];

      final uri = Uri.parse(
        'https://api.open-meteo.com/v1/forecast?latitude=$lat&longitude=$lon&current_weather=true',
      );
      final response = await http.get(uri);
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final temp = data['current_weather']['temperature'];

        if (!kIsWeb) {
          await HomeWidget.saveWidgetData<String>('temperature', '$temp°C');
          await HomeWidget.saveWidgetData<String>('location', city);
          await HomeWidget.updateWidget(
            name: 'WeatherWidgetProvider',
            iOSName: 'WeatherWidgetProvider',
          );
        }
      }
    } catch (e) {
      // Handle potential network or parsing errors
    }
  }

  Future<void> updateTaskWidget() async {
    try {
      List<dynamic> tasks = [];
      final prefs = await SharedPreferences.getInstance();
      final savedTasksStr = prefs.getString(taskStorageKey);

      if (savedTasksStr != null && savedTasksStr.isNotEmpty) {
        tasks = json.decode(savedTasksStr);
      }

      int pendingCount = 0;
      for (var task in tasks) {
        if (task['completed'] == false) {
          pendingCount++;
        }
      }

      if (!kIsWeb) {
        await HomeWidget.saveWidgetData<String>(
          'pending_task_count',
          '$pendingCount',
        );
        await HomeWidget.updateWidget(
          name: 'TaskWidgetProvider',
          iOSName: 'TaskWidgetProvider',
        );
      }
    } catch (e) {
      // Handle errors
    }
  }

  Future<void> updateAllWidgets() async {
    await updateWeatherWidget();
    await updateTaskWidget();
  }
}
