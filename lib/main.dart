import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:home_widget/home_widget.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';
import 'services/widget_update_service.dart';
import 'theme/app_theme.dart';

@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    WidgetsFlutterBinding.ensureInitialized();
    final service = WidgetUpdateService();
    await service.updateAllWidgets();
    return Future.value(true);
  });
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (!kIsWeb) {
    try {
      Workmanager().initialize(
        callbackDispatcher,
      );

      Workmanager().registerPeriodicTask(
        'widget-update-task',
        'widgetUpdate',
        frequency: const Duration(minutes: 15),
      );
    } catch (_) {}
  }

  runApp(const WidgetBoardApp());
}

class WidgetBoardApp extends StatefulWidget {
  const WidgetBoardApp({super.key});

  @override
  State<WidgetBoardApp> createState() => _WidgetBoardAppState();
}

class _WidgetBoardAppState extends State<WidgetBoardApp> {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    if (!kIsWeb) {
      _handleInitialUri();
      _listenForUri();
    }
  }

  void _handleInitialUri() async {
    try {
      final uri = await HomeWidget.initiallyLaunchedFromHomeWidget();
      if (uri != null) {
        _navigateFromUri(uri);
      }
    } catch (_) {}
  }

  void _listenForUri() {
    try {
      HomeWidget.widgetClicked.listen((uri) {
        if (uri != null) {
          _navigateFromUri(uri);
        }
      });
    } catch (_) {}
  }

  void _navigateFromUri(Uri uri) {
    if (uri.scheme == 'widgetboard') {
      if (uri.host == 'weather') {
        _navigatorKey.currentState?.push(
          MaterialPageRoute(builder: (context) => const WeatherDetailsScreen()),
        );
      } else if (uri.host == 'tasks') {
        _navigatorKey.currentState?.push(
          MaterialPageRoute(builder: (context) => const TaskListScreen()),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: _navigatorKey,
      title: 'WidgetBoard Dashboard',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme,
      home: const DashboardScreen(),
    );
  }
}

class DashboardBackground extends StatelessWidget {
  final Widget child;

  const DashboardBackground({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [AppTheme.darkBgStart, Color(0xFF13192B), AppTheme.darkBgEnd],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
      ),
      child: Stack(
        children: [
          // Ambient Glow 1
          Positioned(
            top: -60,
            right: -60,
            child: Container(
              width: 240,
              height: 240,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: AppTheme.primaryCyan.withValues(alpha: 0.12),
                    blurRadius: 90,
                    spreadRadius: 40,
                  ),
                ],
              ),
            ),
          ),
          // Ambient Glow 2
          Positioned(
            bottom: 100,
            left: -80,
            child: Container(
              width: 280,
              height: 280,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: AppTheme.accentPurple.withValues(alpha: 0.12),
                    blurRadius: 100,
                    spreadRadius: 50,
                  ),
                ],
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen>
    with SingleTickerProviderStateMixin {
  final WidgetUpdateService _updateService = WidgetUpdateService();
  bool _isUpdating = false;
  late AnimationController _rotationController;

  String _weatherTemp = '--°C';
  String _locationName = 'Hyderabad, IN';
  int _pendingTasks = 0;
  String _lastSyncedTime = 'Never';

  @override
  void initState() {
    super.initState();
    _rotationController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 1),
    );
    _loadOverviewStats();
  }

  @override
  void dispose() {
    _rotationController.dispose();
    super.dispose();
  }

  Future<void> _loadOverviewStats() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedTasksStr = prefs.getString(WidgetUpdateService.taskStorageKey);
      if (savedTasksStr != null && savedTasksStr.isNotEmpty) {
        final List<dynamic> tasks = json.decode(savedTasksStr);
        setState(() {
          _pendingTasks = tasks.where((t) => t['completed'] == false).length;
        });
      }

      final loc = await _updateService.getCurrentLocation();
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
        if (mounted) {
          setState(() {
            _weatherTemp = '$temp°C';
            _locationName = city;
          });
        }
      }
    } catch (_) {}
  }

  Future<void> _refreshWidgets() async {
    setState(() {
      _isUpdating = true;
    });
    _rotationController.repeat();

    await _updateService.updateAllWidgets();
    await _loadOverviewStats();

    if (mounted) {
      _rotationController.stop();
      _rotationController.reset();
      setState(() {
        _isUpdating = false;
        final now = DateTime.now();
        _lastSyncedTime =
            '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: const [
              Icon(Icons.check_circle_rounded, color: AppTheme.accentEmerald),
              SizedBox(width: 12),
              Text(
                'Home screen widgets updated & synced!',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
            ],
          ),
          backgroundColor: const Color(0xFF1E293B),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: AppTheme.accentEmerald.withValues(alpha: 0.4)),
          ),
          margin: const EdgeInsets.all(16),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                gradient: AppTheme.primaryGradient,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.widgets_rounded, color: Colors.white, size: 20),
            ),
            const SizedBox(width: 10),
            const Text('WidgetBoard Hub'),
          ],
        ),
        actions: [
          IconButton(
            icon: RotationTransition(
              turns: _rotationController,
              child: const Icon(Icons.sync_rounded, color: AppTheme.primaryCyan),
            ),
            onPressed: _isUpdating ? null : _refreshWidgets,
            tooltip: 'Sync All Home Widgets',
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: DashboardBackground(
        child: SafeArea(
          child: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Live Status Banner
                GlassCard(
                  padding: const EdgeInsets.all(16),
                  backgroundColor: const Color(0xFF131C2E).withValues(alpha: 0.7),
                  child: Row(
                    children: [
                      const PulseIndicator(color: AppTheme.accentEmerald, size: 12),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Background Sync Active',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                            ),
                            Text(
                              kIsWeb
                                  ? 'Web Mode • Home Widgets active on Android/iOS'
                                  : 'Workmanager 15m periodic • Last synced: $_lastSyncedTime',
                              style: const TextStyle(
                                color: Colors.white60,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      GradientBadge(
                        label: 'LIVE',
                        icon: Icons.flash_on_rounded,
                        gradient: LinearGradient(
                          colors: [
                            AppTheme.accentEmerald,
                            AppTheme.accentEmerald.withValues(alpha: 0.8),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),

                // Quick Overview Metrics
                const Text(
                  'Overview & Stats',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                    letterSpacing: 0.3,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: GlassCard(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: const [
                                Icon(Icons.wb_sunny_rounded, color: AppTheme.primaryCyan, size: 28),
                                Icon(Icons.location_on_rounded, color: AppTheme.primaryCyan, size: 16),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Text(
                              _weatherTemp,
                              style: const TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                            Text(
                              _locationName,
                              style: const TextStyle(color: Colors.white60, fontSize: 12),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: GlassCard(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: const [
                                Icon(Icons.checklist_rtl_rounded, color: AppTheme.accentOrange, size: 28),
                                Icon(Icons.pending_actions_rounded, color: AppTheme.accentOrange, size: 16),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Text(
                              '$_pendingTasks Tasks',
                              style: const TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                            const Text(
                              'Pending Tasks',
                              style: TextStyle(color: Colors.white60, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 28),

                // Widgets Preview Section
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: const [
                    Text(
                      'Home Screen Widgets',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                        letterSpacing: 0.3,
                      ),
                    ),
                    Text(
                      'Deep-link ready',
                      style: TextStyle(color: AppTheme.primaryCyan, fontSize: 12),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // Weather Widget Card
                GlassCard(
                  borderGradient: AppTheme.cardBorderGradient,
                  onTap: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const WeatherDetailsScreen(),
                      ),
                    );
                    _loadOverviewStats();
                  },
                  child: Row(
                    children: [
                      Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(
                          gradient: AppTheme.weatherGradient,
                          borderRadius: BorderRadius.circular(18),
                          boxShadow: [
                            BoxShadow(
                              color: AppTheme.primaryCyan.withValues(alpha: 0.3),
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.cloud_sync_rounded,
                          color: Colors.white,
                          size: 34,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: const [
                                Text(
                                  'Weather Widget',
                                  style: TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                  ),
                                ),
                                SizedBox(width: 6),
                                Icon(Icons.open_in_new_rounded, size: 14, color: Colors.white60),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Location: $_locationName',
                              style: const TextStyle(color: Colors.white70, fontSize: 13),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 8),
                            const GradientBadge(
                              label: 'widgetboard://weather',
                              icon: Icons.link_rounded,
                              gradient: LinearGradient(
                                colors: [Color(0xFF0284C7), Color(0xFF38BDF8)],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Icon(
                        Icons.chevron_right_rounded,
                        color: Colors.white54,
                        size: 28,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // Task Counter Widget Card
                GlassCard(
                  borderGradient: const LinearGradient(
                    colors: [
                      Color(0x66F97316),
                      Color(0x1FFBBF24),
                      Color(0x40A855F7),
                    ],
                  ),
                  onTap: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const TaskListScreen(),
                      ),
                    );
                    _loadOverviewStats();
                  },
                  child: Row(
                    children: [
                      Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(
                          gradient: AppTheme.taskGradient,
                          borderRadius: BorderRadius.circular(18),
                          boxShadow: [
                            BoxShadow(
                              color: AppTheme.accentOrange.withValues(alpha: 0.3),
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.task_alt_rounded,
                          color: Colors.white,
                          size: 34,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: const [
                                Text(
                                  'Task Counter Widget',
                                  style: TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                  ),
                                ),
                                SizedBox(width: 6),
                                Icon(Icons.open_in_new_rounded, size: 14, color: Colors.white60),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Track & sync $_pendingTasks pending items',
                              style: const TextStyle(color: Colors.white70, fontSize: 13),
                            ),
                            const SizedBox(height: 8),
                            const GradientBadge(
                              label: 'widgetboard://tasks',
                              icon: Icons.link_rounded,
                              gradient: LinearGradient(
                                colors: [Color(0xFFEA580C), Color(0xFFF97316)],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Icon(
                        Icons.chevron_right_rounded,
                        color: Colors.white54,
                        size: 28,
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 32),

                // Manual Action Button
                Container(
                  width: double.infinity,
                  height: 54,
                  decoration: BoxDecoration(
                    gradient: AppTheme.primaryGradient,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: AppTheme.primaryCyan.withValues(alpha: 0.35),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.transparent,
                      shadowColor: Colors.transparent,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    onPressed: _isUpdating ? null : _refreshWidgets,
                    icon: _isUpdating
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.bolt_rounded, color: Colors.white),
                    label: Text(
                      _isUpdating
                          ? 'Updating Android Widgets...'
                          : 'Sync Android Home Screen Widgets',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                        letterSpacing: 0.4,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class WeatherDetailsScreen extends StatefulWidget {
  const WeatherDetailsScreen({super.key});

  @override
  State<WeatherDetailsScreen> createState() => _WeatherDetailsScreenState();
}

class _WeatherDetailsScreenState extends State<WeatherDetailsScreen> {
  final WidgetUpdateService _updateService = WidgetUpdateService();
  bool _isLoading = true;
  String _temperature = '--°C';
  String _locationName = 'Hyderabad, IN';
  double _lat = 17.3850;
  double _lon = 78.4867;
  String _windSpeed = '-- km/h';
  String _weatherCode = '--';
  String _lastUpdated = '--';

  static const List<Map<String, dynamic>> presetCities = [
    {'name': 'Kakinada, IN', 'lat': 16.9891, 'lon': 82.2475},
    {'name': 'Vizag (Visakhapatnam), IN', 'lat': 17.6868, 'lon': 83.2185},
    {'name': 'Rajahmundry, IN', 'lat': 17.0005, 'lon': 81.8040},
    {'name': 'Delhi, IN', 'lat': 28.6139, 'lon': 77.2090},
    {'name': 'Yangon, Myanmar', 'lat': 16.8661, 'lon': 96.1951},
    {'name': 'Mandalay, Myanmar', 'lat': 21.9588, 'lon': 96.0891},
    {'name': 'Hyderabad, IN', 'lat': 17.3850, 'lon': 78.4867},
    {'name': 'London, UK', 'lat': 51.5074, 'lon': -0.1278},
    {'name': 'New York, US', 'lat': 40.7128, 'lon': -74.0060},
    {'name': 'Tokyo, JP', 'lat': 35.6762, 'lon': 139.6503},
  ];

  @override
  void initState() {
    super.initState();
    _fetchWeatherData();
  }

  Future<void> _fetchWeatherData({double? customLat, double? customLon, String? customName}) async {
    setState(() {
      _isLoading = true;
    });
    try {
      if (customLat != null && customLon != null && customName != null) {
        await _updateService.setLocation(customName, customLat, customLon);
        _lat = customLat;
        _lon = customLon;
        _locationName = customName;
      } else {
        final loc = await _updateService.getCurrentLocation();
        _lat = loc['lat'];
        _lon = loc['lon'];
        _locationName = loc['city'];
      }

      final uri = Uri.parse(
        'https://api.open-meteo.com/v1/forecast?latitude=$_lat&longitude=$_lon&current_weather=true',
      );
      final response = await http.get(uri);
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final cw = data['current_weather'];
        final temp = cw['temperature'];
        final wind = cw['windspeed'];
        final code = cw['weathercode'];

        await _updateService.updateWeatherWidget();

        if (mounted) {
          setState(() {
            _temperature = '$temp°C';
            _windSpeed = '$wind km/h';
            _weatherCode = '$code';
            _lastUpdated = DateTime.now().toLocal().toString().split('.').first;
            _isLoading = false;
          });
        }
      } else {
        if (mounted) {
          setState(() {
            _isLoading = false;
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _autoDetectLocation() async {
    setState(() {
      _isLoading = true;
    });
    final loc = await _updateService.detectLiveLocation();
    await _fetchWeatherData(
      customLat: loc['lat'],
      customLon: loc['lon'],
      customName: loc['city'],
    );
  }

  void _showCityPickerSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return _CitySearchModal(
          presetCities: presetCities,
          currentLocationName: _locationName,
          onSelectLocation: (name, lat, lon) {
            Navigator.pop(context);
            _fetchWeatherData(
              customLat: lat,
              customLon: lon,
              customName: name,
            );
          },
          onAutoDetect: () {
            Navigator.pop(context);
            _autoDetectLocation();
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: const Text('Weather Analytics'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit_location_alt_rounded, color: AppTheme.primaryCyan),
            onPressed: _showCityPickerSheet,
            tooltip: 'Change Location',
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: DashboardBackground(
        child: SafeArea(
          child: _isLoading
              ? const Center(
                  child: CircularProgressIndicator(color: AppTheme.primaryCyan),
                )
              : RefreshIndicator(
                  onRefresh: () => _fetchWeatherData(),
                  color: AppTheme.primaryCyan,
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(20.0),
                    child: Column(
                      children: [
                        // Atmospheric Weather Hero Card
                        GlassCard(
                          padding: const EdgeInsets.all(28.0),
                          borderGradient: AppTheme.cardBorderGradient,
                          child: Column(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(20),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: AppTheme.primaryCyan.withValues(alpha: 0.15),
                                  boxShadow: [
                                    BoxShadow(
                                      color: AppTheme.primaryCyan.withValues(alpha: 0.3),
                                      blurRadius: 30,
                                      spreadRadius: 5,
                                    ),
                                  ],
                                ),
                                child: const Icon(
                                  Icons.wb_sunny_rounded,
                                  size: 72,
                                  color: Colors.amberAccent,
                                ),
                              ),
                              const SizedBox(height: 16),
                              Text(
                                _temperature,
                                style: const TextStyle(
                                  fontSize: 56,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                  letterSpacing: -1,
                                ),
                              ),
                              GestureDetector(
                                onTap: _showCityPickerSheet,
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    const Icon(Icons.location_on_rounded,
                                        color: AppTheme.primaryCyan, size: 18),
                                    const SizedBox(width: 4),
                                    Text(
                                      _locationName,
                                      style: const TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w600,
                                        color: Colors.white70,
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    const Icon(Icons.tune_rounded,
                                        color: AppTheme.primaryCyan, size: 16),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Coordinates: ${_lat.toStringAsFixed(4)}°N, ${_lon.toStringAsFixed(4)}°E',
                                style: const TextStyle(color: Colors.white38, fontSize: 11),
                              ),
                              const SizedBox(height: 24),
                              const Divider(color: Colors.white12),
                              const SizedBox(height: 16),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceAround,
                                children: [
                                  Column(
                                    children: [
                                      const Icon(Icons.air_rounded,
                                          color: AppTheme.primaryCyan, size: 28),
                                      const SizedBox(height: 6),
                                      Text(
                                        _windSpeed,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 16,
                                        ),
                                      ),
                                      const Text(
                                        'Wind Speed',
                                        style: TextStyle(
                                          color: Colors.white54,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
                                  Column(
                                    children: [
                                      const Icon(Icons.thermostat_rounded,
                                          color: AppTheme.accentPurple, size: 28),
                                      const SizedBox(height: 6),
                                      Text(
                                        'Code: $_weatherCode',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 16,
                                        ),
                                      ),
                                      const Text(
                                        'WMO Code',
                                        style: TextStyle(
                                          color: Colors.white54,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 20),
                        GlassCard(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 14,
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                children: const [
                                  Icon(Icons.schedule_rounded,
                                      size: 18, color: Colors.white60),
                                  SizedBox(width: 8),
                                  Text(
                                    'Widget Sync Time',
                                    style: TextStyle(color: Colors.white60),
                                  ),
                                ],
                              ),
                              Text(
                                _lastUpdated,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 24),
                        Container(
                          width: double.infinity,
                          height: 52,
                          decoration: BoxDecoration(
                            gradient: AppTheme.weatherGradient,
                            borderRadius: BorderRadius.circular(16),
                            boxShadow: [
                              BoxShadow(
                                color: AppTheme.primaryCyan.withValues(alpha: 0.3),
                                blurRadius: 14,
                                offset: const Offset(0, 5),
                              ),
                            ],
                          ),
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.transparent,
                              shadowColor: Colors.transparent,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                            onPressed: () => _fetchWeatherData(),
                            icon: const Icon(Icons.refresh_rounded, color: Colors.white),
                            label: const Text(
                              'Refresh Weather & Update Widget',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}

class TaskListScreen extends StatefulWidget {
  const TaskListScreen({super.key});

  @override
  State<TaskListScreen> createState() => _TaskListScreenState();
}

class _TaskListScreenState extends State<TaskListScreen> {
  List<dynamic> _tasks = [];
  bool _isLoading = true;
  String _filter = 'All';

  @override
  void initState() {
    super.initState();
    _loadTasks();
  }

  Future<void> _loadTasks() async {
    setState(() {
      _isLoading = true;
    });
    final prefs = await SharedPreferences.getInstance();
    final savedTasksStr = prefs.getString(WidgetUpdateService.taskStorageKey);

    if (savedTasksStr != null && savedTasksStr.isNotEmpty) {
      _tasks = json.decode(savedTasksStr);
    } else {
      final String jsonString = await rootBundle.loadString('assets/tasks.json');
      final Map<String, dynamic> data = json.decode(jsonString);
      _tasks = data['tasks'] ?? [];
      await prefs.setString(
        WidgetUpdateService.taskStorageKey,
        json.encode(_tasks),
      );
    }

    await WidgetUpdateService().updateTaskWidget();

    if (mounted) {
      setState(() {
        _isLoading = false;
      });
    }
  }

  Future<void> _toggleTask(int index) async {
    setState(() {
      _tasks[index]['completed'] = !(_tasks[index]['completed'] as bool);
    });

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      WidgetUpdateService.taskStorageKey,
      json.encode(_tasks),
    );

    await WidgetUpdateService().updateTaskWidget();
  }

  Future<void> _addNewTask(String title) async {
    if (title.trim().isEmpty) return;
    final newTask = {
      'id': DateTime.now().millisecondsSinceEpoch.toString(),
      'title': title.trim(),
      'completed': false,
    };
    setState(() {
      _tasks.add(newTask);
    });

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      WidgetUpdateService.taskStorageKey,
      json.encode(_tasks),
    );

    await WidgetUpdateService().updateTaskWidget();
  }

  void _showAddTaskSheet() {
    final controller = TextEditingController();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom,
          ),
          child: GlassCard(
            borderRadius: 24,
            backgroundColor: const Color(0xFF151C2C),
            padding: const EdgeInsets.all(24),
            margin: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Create New Task',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, color: Colors.white60),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: controller,
                  autofocus: true,
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    hintText: 'What needs to be done?',
                    hintStyle: const TextStyle(color: Colors.white38),
                    filled: true,
                    fillColor: Colors.white.withValues(alpha: 0.08),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                    prefixIcon: const Icon(Icons.task_rounded, color: AppTheme.accentOrange),
                  ),
                ),
                const SizedBox(height: 20),
                Container(
                  width: double.infinity,
                  height: 48,
                  decoration: BoxDecoration(
                    gradient: AppTheme.taskGradient,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.transparent,
                      shadowColor: Colors.transparent,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: () {
                      _addNewTask(controller.text);
                      Navigator.pop(context);
                    },
                    child: const Text(
                      'Add Task & Sync Widget',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final pendingCount = _tasks.where((t) => t['completed'] == false).length;
    final totalCount = _tasks.length;
    final double completionProgress =
        totalCount == 0 ? 0.0 : (totalCount - pendingCount) / totalCount;

    List<dynamic> filteredTasks = _tasks;
    if (_filter == 'Pending') {
      filteredTasks = _tasks.where((t) => t['completed'] == false).toList();
    } else if (_filter == 'Completed') {
      filteredTasks = _tasks.where((t) => t['completed'] == true).toList();
    }

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: const Text('Task Manager'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: DashboardBackground(
        child: SafeArea(
          child: _isLoading
              ? const Center(
                  child: CircularProgressIndicator(color: AppTheme.accentOrange),
                )
              : Column(
                  children: [
                    // Task Overview Header Card
                    GlassCard(
                      margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                      padding: const EdgeInsets.all(20),
                      borderGradient: const LinearGradient(
                        colors: [Color(0x66F97316), Color(0x33FBBF24)],
                      ),
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Pending Widget Count',
                                    style: TextStyle(
                                      color: Colors.white60,
                                      fontSize: 13,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '$pendingCount Tasks Left',
                                    style: const TextStyle(
                                      fontSize: 22,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.white,
                                    ),
                                  ),
                                ],
                              ),
                              GradientBadge(
                                label: '${(completionProgress * 100).toInt()}% Done',
                                icon: Icons.pie_chart_rounded,
                                gradient: AppTheme.taskGradient,
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: LinearProgressIndicator(
                              value: completionProgress,
                              minHeight: 8,
                              backgroundColor: Colors.white10,
                              valueColor: const AlwaysStoppedAnimation<Color>(
                                AppTheme.accentOrange,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Filter Tabs
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                      child: Row(
                        children: ['All', 'Pending', 'Completed'].map((filterName) {
                          final isSelected = _filter == filterName;
                          return Expanded(
                            child: GestureDetector(
                              onTap: () {
                                setState(() {
                                  _filter = filterName;
                                });
                              },
                              child: Container(
                                margin: const EdgeInsets.symmetric(horizontal: 4),
                                padding: const EdgeInsets.symmetric(vertical: 8),
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? AppTheme.accentOrange.withValues(alpha: 0.2)
                                      : Colors.white.withValues(alpha: 0.04),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: isSelected
                                        ? AppTheme.accentOrange
                                        : Colors.white10,
                                  ),
                                ),
                                child: Center(
                                  child: Text(
                                    filterName,
                                    style: TextStyle(
                                      fontWeight:
                                          isSelected ? FontWeight.bold : FontWeight.normal,
                                      color: isSelected ? AppTheme.accentOrange : Colors.white60,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),

                    // Task List View
                    Expanded(
                      child: filteredTasks.isEmpty
                          ? Center(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: const [
                                  Icon(Icons.task_alt_rounded,
                                      size: 56, color: Colors.white24),
                                  SizedBox(height: 12),
                                  Text(
                                    'No tasks found in this section',
                                    style: TextStyle(color: Colors.white38),
                                  ),
                                ],
                              ),
                            )
                          : ListView.builder(
                              physics: const BouncingScrollPhysics(),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 20,
                                vertical: 10,
                              ),
                              itemCount: filteredTasks.length,
                              itemBuilder: (context, index) {
                                final task = filteredTasks[index];
                                final originalIndex = _tasks.indexOf(task);
                                final isCompleted = task['completed'] == true;

                                return GlassCard(
                                  margin: const EdgeInsets.only(bottom: 12),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 12,
                                  ),
                                  child: Row(
                                    children: [
                                      GestureDetector(
                                        onTap: () => _toggleTask(originalIndex),
                                        child: AnimatedContainer(
                                          duration: const Duration(milliseconds: 200),
                                          width: 26,
                                          height: 26,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: isCompleted
                                                ? AppTheme.accentOrange
                                                : Colors.transparent,
                                            border: Border.all(
                                              color: isCompleted
                                                  ? AppTheme.accentOrange
                                                  : Colors.white38,
                                              width: 2,
                                            ),
                                          ),
                                          child: isCompleted
                                              ? const Icon(
                                                  Icons.check_rounded,
                                                  size: 18,
                                                  color: Colors.white,
                                                )
                                              : null,
                                        ),
                                      ),
                                      const SizedBox(width: 14),
                                      Expanded(
                                        child: Text(
                                          task['title'] ?? '',
                                          style: TextStyle(
                                            fontSize: 15,
                                            decoration: isCompleted
                                                ? TextDecoration.lineThrough
                                                : TextDecoration.none,
                                            decorationColor: AppTheme.accentOrange,
                                            color: isCompleted
                                                ? Colors.white38
                                                : Colors.white,
                                          ),
                                        ),
                                      ),
                                      IconButton(
                                        icon: const Icon(
                                          Icons.delete_outline_rounded,
                                          color: Colors.white38,
                                          size: 20,
                                        ),
                                        onPressed: () async {
                                          setState(() {
                                            _tasks.removeAt(originalIndex);
                                          });
                                          final prefs =
                                              await SharedPreferences.getInstance();
                                          await prefs.setString(
                                            WidgetUpdateService.taskStorageKey,
                                            json.encode(_tasks),
                                          );
                                          await WidgetUpdateService()
                                              .updateTaskWidget();
                                        },
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showAddTaskSheet,
        backgroundColor: AppTheme.accentOrange,
        icon: const Icon(Icons.add_rounded, color: Colors.white),
        label: const Text(
          'Add Task',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }
}

class _CitySearchModal extends StatefulWidget {
  final List<Map<String, dynamic>> presetCities;
  final String currentLocationName;
  final Function(String name, double lat, double lon) onSelectLocation;
  final VoidCallback onAutoDetect;

  const _CitySearchModal({
    required this.presetCities,
    required this.currentLocationName,
    required this.onSelectLocation,
    required this.onAutoDetect,
  });

  @override
  State<_CitySearchModal> createState() => _CitySearchModalState();
}

class _CitySearchModalState extends State<_CitySearchModal> {
  final TextEditingController _searchController = TextEditingController();
  List<Map<String, dynamic>> _searchResults = [];
  bool _isSearching = false;

  Future<void> _searchCity(String query) async {
    if (query.trim().isEmpty) {
      setState(() {
        _searchResults = [];
        _isSearching = false;
      });
      return;
    }

    setState(() {
      _isSearching = true;
    });

    try {
      final uri = Uri.parse(
        'https://geocoding-api.open-meteo.com/v1/search?name=${Uri.encodeComponent(query)}&count=8&language=en&format=json',
      );
      final response = await http.get(uri);
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final results = data['results'] as List<dynamic>?;
        if (results != null) {
          final List<Map<String, dynamic>> parsed = results.map((item) {
            final name = item['name'] ?? '';
            final admin1 = item['admin1'] ?? '';
            final country = item['country_code'] ?? item['country'] ?? '';
            final lat = (item['latitude'] as num).toDouble();
            final lon = (item['longitude'] as num).toDouble();
            
            String label = name;
            if (admin1.isNotEmpty && admin1 != name) label += ', $admin1';
            if (country.isNotEmpty) label += ', $country';

            return {
              'name': label,
              'lat': lat,
              'lon': lon,
            };
          }).toList();

          if (mounted) {
            setState(() {
              _searchResults = parsed;
              _isSearching = false;
            });
          }
          return;
        }
      }
    } catch (_) {}

    if (mounted) {
      setState(() {
        _searchResults = [];
        _isSearching = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Container(
        height: MediaQuery.of(context).size.height * 0.75,
        decoration: const BoxDecoration(
          color: Color(0xFF151C2C),
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Select Location',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded, color: Colors.white60),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Live Search Bar
            TextField(
              controller: _searchController,
              style: const TextStyle(color: Colors.white),
              onChanged: (val) => _searchCity(val),
              decoration: InputDecoration(
                hintText: 'Search city (e.g. Kakinada, Vizag, Delhi)...',
                hintStyle: const TextStyle(color: Colors.white38),
                prefixIcon: const Icon(Icons.search_rounded, color: AppTheme.primaryCyan),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear_rounded, color: Colors.white54),
                        onPressed: () {
                          _searchController.clear();
                          _searchCity('');
                        },
                      )
                    : null,
                filled: true,
                fillColor: Colors.white.withValues(alpha: 0.07),
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: AppTheme.primaryCyan),
                ),
              ),
            ),
            const SizedBox(height: 12),

            // Auto-detect button
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                minimumSize: const Size.fromHeight(46),
                backgroundColor: AppTheme.primaryCyan.withValues(alpha: 0.15),
                side: const BorderSide(color: AppTheme.primaryCyan),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onPressed: widget.onAutoDetect,
              icon: const Icon(Icons.my_location_rounded, color: AppTheme.primaryCyan, size: 20),
              label: const Text(
                'Auto-Detect Live Location (IP)',
                style: TextStyle(color: AppTheme.primaryCyan, fontWeight: FontWeight.bold),
              ),
            ),
            const SizedBox(height: 16),

            Text(
              _searchController.text.isNotEmpty
                  ? 'Search Results'
                  : 'Popular Andhra Pradesh & Global Cities',
              style: const TextStyle(color: Colors.white60, fontSize: 13, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),

            Expanded(
              child: _isSearching
                  ? const Center(
                      child: CircularProgressIndicator(color: AppTheme.primaryCyan),
                    )
                  : (_searchController.text.isNotEmpty && _searchResults.isEmpty)
                      ? const Center(
                          child: Text(
                            'No cities found matching your search.',
                            style: TextStyle(color: Colors.white38),
                          ),
                        )
                      : ListView.builder(
                          physics: const BouncingScrollPhysics(),
                          itemCount: _searchController.text.isNotEmpty
                              ? _searchResults.length
                              : widget.presetCities.length,
                          itemBuilder: (context, index) {
                            final city = _searchController.text.isNotEmpty
                                ? _searchResults[index]
                                : widget.presetCities[index];

                            final isSelected = city['name'] == widget.currentLocationName;

                            return Container(
                              margin: const EdgeInsets.only(bottom: 6),
                              child: ListTile(
                                dense: true,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                tileColor: isSelected
                                    ? AppTheme.primaryCyan.withValues(alpha: 0.15)
                                    : Colors.white.withValues(alpha: 0.04),
                                leading: Icon(
                                  Icons.location_city_rounded,
                                  color: isSelected ? AppTheme.primaryCyan : Colors.white60,
                                ),
                                title: Text(
                                  city['name'],
                                  style: TextStyle(
                                    color: isSelected ? AppTheme.primaryCyan : Colors.white,
                                    fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                                  ),
                                ),
                                subtitle: Text(
                                  '${city['lat']}°N, ${city['lon']}°E',
                                  style: const TextStyle(color: Colors.white38, fontSize: 11),
                                ),
                                trailing: isSelected
                                    ? const Icon(Icons.check_circle_rounded,
                                        color: AppTheme.primaryCyan, size: 20)
                                    : const Icon(Icons.chevron_right_rounded,
                                        color: Colors.white24, size: 18),
                                onTap: () => widget.onSelectLocation(
                                  city['name'],
                                  city['lat'],
                                  city['lon'],
                                ),
                              ),
                            );
                          },
                        ),
            ),
          ],
        ),
      ),
    );
  }
}

