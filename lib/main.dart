import 'package:flutter/material.dart';
import 'package:pedometer/pedometer.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:permission_handler/permission_handler.dart';
import 'dart:async';
import 'package:intl/intl.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

// Foreground Task Handler
@pragma('vm:entry-point')
void startCallback() {
  FlutterForegroundTask.setTaskHandler(StepTaskHandler());
}

class StepTaskHandler extends TaskHandler {
  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {
    // Background task started
  }

  @override
  void onRepeatEvent(DateTime timestamp) {
    // This runs periodically in background
    FlutterForegroundTask.updateService(
      notificationTitle: 'স্টেপ ট্র্যাকিং চলছে',
      notificationText: 'ব্যাকগ্রাউন্ডে স্টেপ কাউন্ট হচ্ছে',
    );
  }

  @override
  Future<void> onDestroy(DateTime timestamp) async {
    // Background task stopped
  }
}

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  FlutterForegroundTask.initCommunicationPort();
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Steps Tracker',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        primarySwatch: Colors.blue,
        scaffoldBackgroundColor: const Color(0xFF0A0E21),
        fontFamily: 'Poppins',
      ),
      home: const StepsTrackerHome(),
    );
  }
}

class StepsTrackerHome extends StatefulWidget {
  const StepsTrackerHome({Key? key}) : super(key: key);

  @override
  State<StepsTrackerHome> createState() => _StepsTrackerHomeState();
}

class _StepsTrackerHomeState extends State<StepsTrackerHome>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {

  late Stream<StepCount> _stepCountStream;
  StreamSubscription<StepCount>? _stepSubscription;
  int _steps = 0;
  int _todaySteps = 0;
  int _initialSteps = 0;
  bool _isTracking = true;
  String _status = 'শুরু করুন...';
  double _distanceKm = 0.0;
  int _calories = 0;
  String _lastUpdateTime = '';
  Timer? _saveTimer;
  bool _hasPermission = false;

  late AnimationController _animationController;
  late Animation<double> _scaleAnimation;
  late Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    _initializeAnimations();
    _loadPreferences();
    _initializeStepTracking();
    _initForegroundTask();

    // Auto-save every 15 seconds for better real-time experience
    _saveTimer = Timer.periodic(const Duration(seconds: 15), (timer) {
      if (_isTracking) {
        _savePreferences();
      }
    });
  }

  Future<void> _initForegroundTask() async {
    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: 'step_tracker_channel',
        channelName: 'Step Tracker',
        channelDescription: 'This notification appears when step tracking is running.',
        channelImportance: NotificationChannelImportance.LOW,
        priority: NotificationPriority.LOW,
      ),
      iosNotificationOptions: const IOSNotificationOptions(
        showNotification: true,
        playSound: false,
      ),
      foregroundTaskOptions: ForegroundTaskOptions(
        eventAction: ForegroundTaskEventAction.repeat(5000),
        autoRunOnBoot: true,
        autoRunOnMyPackageReplaced: true,
        allowWakeLock: true,
        allowWifiLock: true,
      ),
    );
  }

  Future<void> _startForegroundService() async {
    if (await FlutterForegroundTask.isRunningService) {
      return;
    }

    // Start foreground service
    await FlutterForegroundTask.startService(
      serviceId: 256,
      notificationTitle: 'স্টেপ ট্র্যাকিং চলছে',
      notificationText: 'আপনার স্টেপ গণনা হচ্ছে...',
      notificationIcon: null,
      notificationButtons: [
        const NotificationButton(id: 'btn_stop', text: 'বন্ধ করুন'),
      ],
      callback: startCallback,
    );

    // Enable WakeLock to keep tracking even when screen is off
    WakelockPlus.enable();
  }

  Future<void> _stopForegroundService() async {
    await FlutterForegroundTask.stopService();
    WakelockPlus.disable();
  }

  void _initializeAnimations() {
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 2000),
      vsync: this,
    )..repeat(reverse: true);

    _scaleAnimation = Tween<double>(begin: 0.98, end: 1.02).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeInOut),
    );

    _pulseAnimation = Tween<double>(begin: 1.0, end: 1.1).animate(
      CurvedAnimation(
        parent: _animationController,
        curve: const Interval(0.0, 0.5, curve: Curves.easeInOut),
      ),
    );
  }

  Future<void> _loadPreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      String savedDate = prefs.getString('lastDate') ?? '';
      String today = DateFormat('yyyy-MM-dd').format(DateTime.now());

      setState(() {
        _isTracking = prefs.getBool('isTracking') ?? true;

        // নতুন দিন হলে reset করি
        if (savedDate != today) {
          _todaySteps = 0;
          _initialSteps = 0;
          _distanceKm = 0.0;
          _calories = 0;
          prefs.setString('lastDate', today);
          prefs.setInt('todaySteps', 0);
          prefs.setInt('initialSteps', 0);
        } else {
          _initialSteps = prefs.getInt('initialSteps') ?? 0;
          _todaySteps = prefs.getInt('todaySteps') ?? 0;
          _distanceKm = prefs.getDouble('distanceKm') ?? 0.0;
          _calories = prefs.getInt('calories') ?? 0;
        }
      });

      debugPrint('Data loaded: Steps=$_todaySteps, Initial=$_initialSteps');
    } catch (e) {
      debugPrint('Load Preferences Error: $e');
    }
  }

  Future<void> _savePreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('isTracking', _isTracking);
      await prefs.setInt('todaySteps', _todaySteps);
      await prefs.setInt('initialSteps', _initialSteps);
      await prefs.setDouble('distanceKm', _distanceKm);
      await prefs.setInt('calories', _calories);
      await prefs.setString('lastDate', DateFormat('yyyy-MM-dd').format(DateTime.now()));
      await prefs.setString('lastUpdateTime', _lastUpdateTime);
    } catch (e) {
      debugPrint('Save Preferences Error: $e');
    }
  }

  Future<void> _initializeStepTracking() async {
    await _checkPermissions();
    if (_hasPermission) {
      _startStepListening();
    }
  }

  Future<void> _checkPermissions() async {
    try {
      // Check current permissions
      var activityStatus = await Permission.activityRecognition.status;
      var sensorStatus = await Permission.sensors.status;

      debugPrint('Current Permissions - Activity: $activityStatus, Sensor: $sensorStatus');

      // Request permissions if not granted
      if (!activityStatus.isGranted || !sensorStatus.isGranted) {
        Map<Permission, PermissionStatus> statuses = await [
          Permission.activityRecognition,
          Permission.sensors,
          Permission.locationWhenInUse,
        ].request();

        debugPrint('Permission Request Result: $statuses');

        activityStatus = statuses[Permission.activityRecognition]!;
        sensorStatus = statuses[Permission.sensors]!;
      }

      if (activityStatus.isGranted && sensorStatus.isGranted) {
        setState(() {
          _hasPermission = true;
          _status = 'Permission granted - Starting tracking...';
        });
      } else {
        setState(() {
          _hasPermission = false;
          _status = 'Permission required - Please enable in settings';
        });
        _showPermissionDialog();
      }
    } catch (e) {
      debugPrint('Permission Check Error: $e');
      setState(() {
        _status = 'Permission error: $e';
      });
    }
  }

  void _showPermissionDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1D1E33),
        title: const Text(
          'Permission Required',
          style: TextStyle(color: Colors.white, fontSize: 20),
        ),
        content: const Text(
          'Step tracking requires activity recognition permission. '
              'Please enable it in settings for accurate step counting.',
          style: TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Later'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              openAppSettings();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.blue,
            ),
            child: const Text('Open Settings'),
          ),
        ],
      ),
    );
  }

  void _startStepListening() {
    try {
      // Cancel existing subscription
      _stepSubscription?.cancel();

      // Initialize pedometer streams
      _stepCountStream = Pedometer.stepCountStream;

      _stepSubscription = _stepCountStream.listen(
        _onStepCount,
        onError: _onStepCountError,
        cancelOnError: false,
      );

      // Start foreground service for background tracking
      _startForegroundService();

      setState(() {
        _status = 'লাইভ ট্র্যাকিং শুরু...';
      });

      debugPrint('Step listening started successfully');

    } catch (e) {
      debugPrint('Start Listening Error: $e');
      setState(() {
        _status = 'Sensor unavailable: $e';
      });

      // Retry after 3 seconds
      Future.delayed(const Duration(seconds: 3), () {
        if (mounted && _isTracking) {
          _startStepListening();
        }
      });
    }
  }

  void _onStepCount(StepCount event) {
    if (!mounted || !_isTracking || !_hasPermission) return;

    final int newSteps = event.steps;

    // Calculate steps since app start if initial not set
    if (_initialSteps == 0) {
      setState(() {
        _initialSteps = newSteps;
        _steps = newSteps;
        _todaySteps = 0;
        _status = 'ট্র্যাকিং শুরু হয়েছে';
      });
      _savePreferences();
      return;
    }

    // Calculate actual steps taken
    final int actualSteps = newSteps - _initialSteps;

    // Only update if steps increased (avoid negative values)
    if (actualSteps >= _todaySteps) {
      final int stepDifference = actualSteps - _todaySteps;

      // Validate step change (reasonable increment)
      if (stepDifference >= 0 && stepDifference <= 50) {
        setState(() {
          _steps = newSteps;
          _todaySteps = actualSteps;
          _distanceKm = (_todaySteps * 0.762) / 1000;
          _calories = (_todaySteps * 0.04).round();
          _status = 'সক্রিয় - ${_todaySteps} steps';
          _lastUpdateTime = DateFormat('hh:mm:ss a').format(DateTime.now());
        });

        // Update notification with current step count
        FlutterForegroundTask.updateService(
          notificationTitle: 'স্টেপ ট্র্যাকিং চলছে',
          notificationText: '$_todaySteps স্টেপ | ${_distanceKm.toStringAsFixed(2)} কিমি | $_calories ক্যালরি',
        );

        // Trigger pulse animation on step increase
        if (stepDifference > 0) {
          _animationController.forward(from: 0.0);
        }

        debugPrint('Step Update: +$stepDifference = $_todaySteps total');
      }
    }
  }

  void _onStepCountError(error) {
    debugPrint('Step Count Stream Error: $error');

    setState(() {
      _status = 'Sensor error - Retrying...';
    });

    // Auto-retry after 5 seconds
    Future.delayed(const Duration(seconds: 5), () {
      if (mounted && _isTracking && _hasPermission) {
        debugPrint('Retrying step listening after error...');
        _startStepListening();
      }
    });
  }

  void _toggleTracking() {
    setState(() {
      _isTracking = !_isTracking;
      _status = _isTracking ? 'ট্র্যাকিং চালু' : 'ট্র্যাকিং বন্ধ';
    });

    if (_isTracking) {
      _startStepListening();
    } else {
      _stepSubscription?.pause();
      _stopForegroundService();
    }

    _savePreferences();
  }

  void _resetSteps() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1D1E33),
        title: const Text(
          'রিসেট করবেন?',
          style: TextStyle(color: Colors.white),
        ),
        content: const Text(
          'আজকের সব data মুছে যাবে। নিশ্চিত?',
          style: TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('না'),
          ),
          TextButton(
            onPressed: () {
              setState(() {
                _initialSteps = _steps;
                _todaySteps = 0;
                _distanceKm = 0.0;
                _calories = 0;
                _status = 'রিসেট করা হয়েছে';
              });
              _savePreferences();
              Navigator.pop(context);
            },
            child: const Text('হ্যাঁ', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }

  void _manualStepAdd() {
    setState(() {
      _todaySteps += 1;
      _distanceKm = (_todaySteps * 0.762) / 1000;
      _calories = (_todaySteps * 0.04).round();
      _lastUpdateTime = DateFormat('hh:mm:ss a').format(DateTime.now());
      _status = 'ম্যানুয়ালি যোগ করা হয়েছে';
    });
    _savePreferences();
    _animationController.forward(from: 0.0);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);

    switch (state) {
      case AppLifecycleState.paused:
        _savePreferences();
        debugPrint('App paused - Data saved');
        break;
      case AppLifecycleState.resumed:
        _loadPreferences();
        if (_isTracking && _hasPermission) {
          _startStepListening();
        }
        debugPrint('App resumed - Data loaded');
        break;
      case AppLifecycleState.inactive:
      case AppLifecycleState.detached:
      case AppLifecycleState.hidden:
        _savePreferences();
        break;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _animationController.dispose();
    // Don't cancel subscription on dispose - keep tracking in background
    // _stepSubscription?.cancel();
    _saveTimer?.cancel();
    _savePreferences();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    double progress = _todaySteps / 10000;
    if (progress > 1.0) progress = 1.0;

    return Scaffold(
      body: SafeArea(
        child: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF0A0E21), Color(0xFF1D1E33)],
            ),
          ),
          child: Column(
            children: [
              _buildAppBar(),
              Expanded(
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  child: Padding(
                    padding: const EdgeInsets.all(20.0),
                    child: Column(
                      children: [
                        _buildMainCounter(progress),
                        const SizedBox(height: 20),

                        // Status and manual control
                        _buildStatusSection(),
                        const SizedBox(height: 20),

                        _buildStatsGrid(),
                        const SizedBox(height: 25),
                        _buildControlButtons(),
                        // const SizedBox(height: 20),
                        // _buildBackgroundInfo(),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAppBar() {
    return Padding(
      padding: const EdgeInsets.all(20.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Steps Tracker',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                DateFormat('EEEE, dd MMMM').format(DateTime.now()),
                style: TextStyle(
                  color: Colors.white.withOpacity(0.6),
                  fontSize: 14,
                ),
              ),
            ],
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: _isTracking ? Colors.green : Colors.red,
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: (_isTracking ? Colors.green : Colors.red).withOpacity(0.5),
                  blurRadius: 15,
                  spreadRadius: 2,
                ),
              ],
            ),
            child: Row(
              children: [
                Icon(
                  _isTracking ? Icons.fiber_manual_record : Icons.pause_circle_outline,
                  color: Colors.white,
                  size: 16,
                ),
                const SizedBox(width: 5),
                Text(
                  _isTracking ? 'সচল' : 'বন্ধ',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMainCounter(double progress) {
    return ScaleTransition(
      scale: _scaleAnimation,
      child: Container(
        padding: const EdgeInsets.all(40),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            colors: [
              Colors.blue.shade400,
              Colors.purple.shade400,
            ],
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.blue.withOpacity(0.3),
              blurRadius: 40,
              spreadRadius: 10,
            ),
          ],
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            SizedBox(
              width: 220,
              height: 220,
              child: CircularProgressIndicator(
                value: progress,
                strokeWidth: 12,
                backgroundColor: Colors.white.withOpacity(0.2),
                valueColor: const AlwaysStoppedAnimation<Color>(Colors.white),
              ),
            ),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 300),
                  child: Text(
                    _todaySteps.toString(),
                    key: ValueKey<int>(_todaySteps),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 56,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const Text(
                  'পদক্ষেপ',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w300,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'লক্ষ্য: 10,000 (${(progress * 100).toStringAsFixed(0)}%)',
                  style: TextStyle(
                    color: Colors.white.withOpacity(0.8),
                    fontSize: 14,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusSection() {
    return Column(
      children: [
        // Status indicator
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.1),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                _isTracking ? Icons.circle : Icons.error_outline,
                color: _isTracking ? Colors.green : Colors.orange,
                size: 16,
              ),
              const SizedBox(width: 8),
              Text(
                _status,
                style: TextStyle(
                  color: Colors.white.withOpacity(0.9),
                  fontSize: 14,
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 15),

        // Manual step button (fallback)
        if (!_hasPermission || _status.contains('error') || _status.contains('Error'))
          _buildManualStepButton(),
      ],
    );
  }

  Widget _buildManualStepButton() {
    return ScaleTransition(
      scale: _pulseAnimation,
      child: ElevatedButton.icon(
        onPressed: _manualStepAdd,
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.orange,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(25),
          ),
        ),
        icon: const Icon(Icons.add),
        label: const Text('ম্যানুয়ালি স্টেপ যোগ করুন'),
      ),
    );
  }

  Widget _buildStatsGrid() {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _buildStatCard(
                'দূরত্ব',
                '${_distanceKm.toStringAsFixed(2)} km',
                Icons.directions_walk,
                Colors.orange,
              ),
            ),
            const SizedBox(width: 15),
            Expanded(
              child: _buildStatCard(
                'ক্যালোরি',
                '$_calories kcal',
                Icons.local_fire_department,
                Colors.red,
              ),
            ),
          ],
        ),
        const SizedBox(height: 15),
        _buildLargeStatCard(
          'আনুমানিক হাঁটার সময়',
          '${(_todaySteps / 100).toStringAsFixed(0)} মিনিট',
          Icons.timer,
          Colors.teal,
        ),
      ],
    );
  }

  Widget _buildStatCard(String title, String value, IconData icon, Color color) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 500),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF1D1E33),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: color.withOpacity(0.2),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        children: [
          Icon(icon, color: color, size: 40),
          const SizedBox(height: 15),
          Text(
            title,
            style: TextStyle(
              color: Colors.white.withOpacity(0.6),
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 5),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 300),
            child: Text(
              value,
              key: ValueKey<String>(value),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 22,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLargeStatCard(String title, String value, IconData icon, Color color) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 500),
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF1D1E33),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: color.withOpacity(0.2),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 50),
          const SizedBox(width: 20),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: Colors.white.withOpacity(0.6),
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 5),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 300),
                  child: Text(
                    value,
                    key: ValueKey<String>(value),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 26,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildControlButtons() {
    return Column(
      children: [
        ElevatedButton(
          onPressed: _toggleTracking,
          style: ElevatedButton.styleFrom(
            backgroundColor: _isTracking ? Colors.red : Colors.green,
            padding: const EdgeInsets.symmetric(horizontal: 50, vertical: 18),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(30),
            ),
            elevation: 10,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                _isTracking ? Icons.pause : Icons.play_arrow,
                size: 28,
              ),
              const SizedBox(width: 10),
              Text(
                _isTracking ? 'ট্র্যাকিং বন্ধ করুন' : 'ট্র্যাকিং চালু করুন',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ],
          ),
        ),
        const SizedBox(height: 15),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: _resetSteps,
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: Colors.white, width: 2),
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(30),
                  ),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.refresh, color: Colors.white, size: 28),
                    SizedBox(width: 10),
                    Text(
                      'রিসেট',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 15),
            Expanded(
              child: ElevatedButton(
                onPressed: _checkPermissions,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.blue,
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(30),
                  ),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.settings, size: 28),
                    SizedBox(width: 10),
                    Text(
                      'Permission',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        if (_lastUpdateTime.isNotEmpty) ...[
          const SizedBox(height: 20),
          Text(
            'শেষ আপডেট: $_lastUpdateTime',
            style: TextStyle(
              color: Colors.white.withOpacity(0.5),
              fontSize: 12,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildBackgroundInfo() {
    return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.blue.withOpacity(0.1),
          borderRadius: BorderRadius.circular(15),
          border: Border.all(color: Colors.blue.withOpacity(0.3)),
        ),
        child: Row(
            children: [
              Icon(
                Icons.info_outline,
                color: Colors.blue.shade300,
                size: 30,
              ),
              const SizedBox(width: 15),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'রিয়েল-টাইম ট্র্যাকিং সক্রিয়',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      'App থেকে বের হলেও tracking চলতে থাকবে। Data automatically save হয়।',
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.8),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            ),
        );
    }
}