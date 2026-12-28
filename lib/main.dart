import 'dart:async';
import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'brand_splash_screen.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() => runApp(const DataWatchApp());

class DataWatchApp extends StatelessWidget {
  const DataWatchApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'DataWatch Nigeria',
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF0B1220),
        primaryColor: const Color(0xFF16C7B5),
        cardColor: const Color(0xFF151F30),
      ),
      home: BrandSplashScreen(homeBuilder: (_) => const HomeScreen()),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const platform = MethodChannel('com.datawatch.ng/usage');
  static const callChannel = EventChannel('com.datawatch.ng/calls');

  int _tab = 0;
  double downloadMBs = 0;
  double uploadMBs = 0;
  double totalMB = 0;
  int elapsedSec = 0;

  int? _lastRx;
  int? _lastTx;
  bool trafficAvailable = false;
  Map<String, dynamic> backgroundUsage = {};
  bool backgroundUsageLoading = false;
  List<Map<String, dynamic>> appUsage = [];
  bool appUsageLoading = false;
  String? appUsageError;
  int appUsagePeriodDays = 30;
  bool monitoring = true;

  Timer? _timer;
  StreamSubscription<dynamic>? _callSubscription;
  Timer? _callTimer;

  String network = 'Unknown';
  String dataSim = 'Unknown';
  int simCount = 0;
  String callStatus = 'Waiting for phone permission';
  int callSecs = 0;
  bool callActive = false;

  DateTime? _dataIntervalStart;
  DateTime? _callStartTime;
  List<Map<String, dynamic>> dataReports = [];
  List<Map<String, dynamic>> callReports = [];
  double _pendingDataMB = 0;

  double bundlePrice = 0;
  double bundleSizeMB = 2048;
  double voicePerSecond = 0;

  final calcMb = TextEditingController(text: '1');
  final calcSec = TextEditingController(text: '4');
  final priceController = TextEditingController();
  final sizeController = TextEditingController();
  final voiceController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadSettings();
    _loadReports();
    _startMonitoring();
    _listenForCalls();
    _refreshNetwork();
    _loadPerAppUsage();
    _loadBackgroundUsage();
  }

  Future<void> _loadSettings() async {
    final p = await SharedPreferences.getInstance();
    if (!mounted) return;

    setState(() {
      bundlePrice = p.getDouble('price') ?? 0;
      bundleSizeMB = p.getDouble('size') ?? 2048;
      voicePerSecond = p.getDouble('voice_per_second') ?? 0;
      monitoring = p.getBool('monitoring_enabled') ?? true;

      priceController.text = bundlePrice.toStringAsFixed(2);
      sizeController.text = bundleSizeMB.toStringAsFixed(2);
      voiceController.text = voicePerSecond.toStringAsFixed(2);
    });
    await _setBackgroundService(monitoring);
  }

  Future<void> _saveSettings() async {
    bundlePrice = double.tryParse(priceController.text) ?? 0;
    bundleSizeMB = double.tryParse(sizeController.text) ?? 2048;
    voicePerSecond = double.tryParse(voiceController.text) ?? 0;

    if (bundleSizeMB <= 0) bundleSizeMB = 2048;

    final p = await SharedPreferences.getInstance();
    await p.setDouble('price', bundlePrice);
    await p.setDouble('size', bundleSizeMB);
    await p.setDouble('voice_per_second', voicePerSecond);

    if (mounted) {
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Settings saved')),
      );
    }
  }

  Future<void> _refreshNetwork() async {
    try {
      final result =
          await platform.invokeMethod<Map<dynamic, dynamic>>('getNetworkInfo');

      if (!mounted || result == null) return;

      final detected = result['operator']?.toString() ?? 'Unknown';

      setState(() {
        network = detected.trim().isEmpty ? 'Unknown' : detected;
        dataSim = result['dataSim']?.toString() ?? 'Unknown';
        simCount = (result['simCount'] as num?)?.toInt() ?? 0;
      });

      if (result['permissionRequired'] == true) {
        await platform.invokeMethod('requestPhonePermission');
      }
    } catch (_) {
      if (mounted) setState(() => network = 'Unavailable');
    }
  }

  Future<void> _setBackgroundService(bool enabled) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool('monitoring_enabled', enabled);
    try {
      await platform.invokeMethod(
        enabled ? "startForegroundService" : "stopForegroundService",
      );
    } catch (_) {}
  }

  void _startMonitoring() {
    _timer?.cancel();

    _timer = Timer.periodic(const Duration(seconds: 1), (_) async {
      if (DateTime.now().second % 5 == 0) _loadBackgroundUsage();
      if (!monitoring) return;

      try {
        final rx = await platform.invokeMethod<int>('getTotalRxBytes');
        final tx = await platform.invokeMethod<int>('getTotalTxBytes');

        if (rx == null || tx == null || rx < 0 || tx < 0) {
          if (mounted) {
            setState(() {
              trafficAvailable = false;
              downloadMBs = 0;
              uploadMBs = 0;
            });
          }
          _lastRx = null;
          _lastTx = null;
          return;
        }

        if (_lastRx != null && _lastTx != null) {
          final rxDiff = rx >= _lastRx! ? rx - _lastRx! : 0;
          final txDiff = tx >= _lastTx! ? tx - _lastTx! : 0;
          if (!mounted) return;

          setState(() {
            downloadMBs = rxDiff / (1024 * 1024);
            uploadMBs = txDiff / (1024 * 1024);
            totalMB += (rxDiff + txDiff) / (1024 * 1024);
            elapsedSec++;
            trafficAvailable = true;
          });
        } else if (mounted) {
          setState(() {
            downloadMBs = 0;
            uploadMBs = 0;
            trafficAvailable = true;
          });
        }

        _lastRx = rx;
        _lastTx = tx;
      } catch (_) {
        if (mounted) {
          setState(() {
            trafficAvailable = false;
            downloadMBs = 0;
            uploadMBs = 0;
          });
        }
        _lastRx = null;
        _lastTx = null;
      }
    });
  }

  void _listenForCalls() {
    _callSubscription?.cancel();

    _callSubscription = callChannel.receiveBroadcastStream().listen((event) {
      if (!mounted || event is! Map) return;

      final state = event['state']?.toString() ?? 'UNAVAILABLE';

      setState(() {
        if (state == 'PERMISSION_REQUIRED') {
          callStatus = 'Phone permission required';
          return;
        }

        if (state == 'UNAVAILABLE') {
          callStatus = 'Call monitoring unavailable';
          return;
        }

        if (state == 'RINGING') {
          callStatus = 'Incoming call ringing';
        } else if (state == 'OFFHOOK') {
          if (!callActive) {
            callSecs = 0;
            _callStartTime = DateTime.now();
            callActive = true;
            _startCallTimer();
          }
          callStatus = 'Phone call active (OFFHOOK)';
        } else if (state == 'IDLE') {
          if (callActive) _recordCallReport();
          callActive = false;
          _callTimer?.cancel();
          callStatus = 'No active call';
        }
      });
    }, onError: (_) {
      if (mounted) {
        setState(() => callStatus = 'Call monitoring unavailable');
      }
    });

    platform.invokeMethod('requestPhonePermission').catchError((_) => false);
  }

  Future<void> _flushDataReport() async {
    final start = _dataIntervalStart;
    final end = DateTime.now();
    final amount = _pendingDataMB;
    if (start == null) return;

    _dataIntervalStart = end;
    _pendingDataMB = 0;
    if (amount <= 0) return;

    dataReports.insert(0, {
      'startAt': start.toIso8601String(),
      'endAt': end.toIso8601String(),
      'durationSecs': end.difference(start).inSeconds,
      'dataMB': amount,
      'costNGN':
          bundlePrice > 0 && bundleSizeMB > 0 ? amount * costPerMB : null,
    });
    if (dataReports.length > 500) dataReports.removeLast();
    await _saveReports();
  }

  Future<void> _recordCallReport() async {
    final start = _callStartTime;
    if (start == null) return;
    final end = DateTime.now();
    final duration = callSecs;
    _callStartTime = null;

    callReports.insert(0, {
      'startAt': start.toIso8601String(),
      'endAt': end.toIso8601String(),
      'durationSecs': duration,
      'costNGN': voicePerSecond > 0 ? duration * voicePerSecond : null,
    });
    if (callReports.length > 500) callReports.removeLast();
    await _saveReports();
  }

  void _startCallTimer() {
    _callTimer?.cancel();
    _callTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && callActive) {
        setState(() => callSecs++);
      }
    });
  }

  double get costPerMB => bundleSizeMB > 0 ? bundlePrice / bundleSizeMB : 0;

  double get currentSpeed => downloadMBs + uploadMBs;

  double get secPerMB => currentSpeed > 0 ? 1 / currentSpeed : 0;

  double get costPerSec => currentSpeed * costPerMB;

  double get totalCost => totalMB * costPerMB;

  String _duration(int seconds) {
    final h = (seconds ~/ 3600).toString().padLeft(2, '0');
    final m = ((seconds ~/ 60) % 60).toString().padLeft(2, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  Future<void> _loadReports() async {
    final p = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      dataReports = (p.getStringList('data_reports') ?? [])
          .map((e) => Map<String, dynamic>.from(jsonDecode(e) as Map))
          .toList();
      callReports = (p.getStringList('call_reports') ?? [])
          .map((e) => Map<String, dynamic>.from(jsonDecode(e) as Map))
          .toList();
    });
  }

  Future<void> _saveReports() async {
    final p = await SharedPreferences.getInstance();
    await p.setStringList(
        'data_reports', dataReports.map((e) => jsonEncode(e)).toList());
    await p.setStringList(
        'call_reports', callReports.map((e) => jsonEncode(e)).toList());
  }

  String _stamp(DateTime value) => value.toLocal().toString().substring(0, 19);

  @override
  void dispose() {
    _timer?.cancel();
    _callTimer?.cancel();
    _callSubscription?.cancel();
    calcMb.dispose();
    calcSec.dispose();
    priceController.dispose();
    sizeController.dispose();
    voiceController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tabs = [
      'Dashboard',
      'Live',
      'Apps',
      'Call',
      'Reports',
      'Calculator',
      'Settings'
    ];

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF0B1220),
        title: const Text(
          'DataWatch',
          style: TextStyle(fontWeight: FontWeight.w900),
        ),
        actions: [
          Container(
            margin: const EdgeInsets.only(right: 12),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: const Color(0xFF132A1E),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              monitoring && trafficAvailable ? '● MONITORING' : '● WAITING',
              style: const TextStyle(
                color: Color(0xFF16C7B5),
                fontSize: 11,
                fontWeight: FontWeight.bold,
              ),
            ),
          )
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: SizedBox(
            height: 48,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              itemCount: tabs.length,
              itemBuilder: (c, i) => Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(tabs[i]),
                  selected: _tab == i,
                  selectedColor: const Color(0xFF16C7B5),
                  labelStyle: TextStyle(
                    color: _tab == i ? Colors.black : Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                  onSelected: (_) => setState(() => _tab = i),
                ),
              ),
            ),
          ),
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(child: _buildTab()),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'powered by ELoCAM',
              style: TextStyle(
                color: Colors.grey,
                fontSize: 12,
                letterSpacing: 1,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTab() {
    if (_tab == 0) return _dashboard();
    if (_tab == 1) return _live();
    if (_tab == 2) return _apps();
    if (_tab == 3) return _call();
    if (_tab == 4) return _reports();
    if (_tab == 5) return _calculator();
    return _settings();
  }

  Widget _card(Widget child) => Container(
        margin: const EdgeInsets.all(12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFF151F30),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFF22302A)),
        ),
        child: child,
      );

  Widget _row(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(child: Text(label)),
            Text(value, style: const TextStyle(fontWeight: FontWeight.bold)),
          ],
        ),
      );

  Widget _mini(String label, String value) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFF151F30),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFF22302A)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label,
                style: const TextStyle(color: Colors.grey, fontSize: 12)),
            const SizedBox(height: 4),
            Text(value,
                style:
                    const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          ],
        ),
      );

  Widget _dashboard() => Column(
        children: [
          _card(
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Detected Network • $network',
                  style: const TextStyle(color: Colors.grey, fontSize: 12),
                ),
                Text("Data SIM • $dataSim",
                    style: const TextStyle(color: Colors.grey, fontSize: 12)),
                Text("Active SIMs • $simCount",
                    style: const TextStyle(color: Colors.grey, fontSize: 12)),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          trafficAvailable
                              ? '${currentSpeed.toStringAsFixed(2)} MB/s'
                              : '-- MB/s',
                          style: const TextStyle(
                              fontSize: 32, fontWeight: FontWeight.w900),
                        ),
                        const Text('Combined current speed',
                            style: TextStyle(color: Colors.grey, fontSize: 12)),
                      ],
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          secPerMB > 0
                              ? '${secPerMB.toStringAsFixed(1)}s / MB'
                              : '--',
                          style: const TextStyle(
                            color: Color(0xFF16C7B5),
                            fontWeight: FontWeight.bold,
                            fontSize: 17,
                          ),
                        ),
                        const Text('Time per MB',
                            style: TextStyle(color: Colors.grey, fontSize: 12)),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                LinearProgressIndicator(
                  value: bundleSizeMB > 0
                      ? (totalMB / bundleSizeMB).clamp(0, 1)
                      : 0,
                  backgroundColor: const Color(0xFF22302A),
                  color: const Color(0xFF16C7B5),
                ),
                const SizedBox(height: 10),
                Text(
                  'Session traffic: ${totalMB.toStringAsFixed(2)} MB in ${elapsedSec}s',
                  style: const TextStyle(color: Colors.grey),
                ),
                Text(
                  bundlePrice > 0
                      ? 'Estimated session cost: ₦${totalCost.toStringAsFixed(2)}'
                      : 'Set bundle price to estimate data cost',
                  style: const TextStyle(
                    color: Color(0xFFFFAB00),
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: 2,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              childAspectRatio: 1.8,
              children: [
                _mini('Download', '${downloadMBs.toStringAsFixed(3)} MB/s'),
                _mini('Upload', '${uploadMBs.toStringAsFixed(3)} MB/s'),
                _mini(
                    'Cost / sec',
                    bundlePrice > 0
                        ? '₦${costPerSec.toStringAsFixed(4)}'
                        : '--'),
                _mini(
                    'Bundle',
                    bundlePrice > 0
                        ? '₦${bundlePrice.toInt()} / ${(bundleSizeMB / 1024).toStringAsFixed(1)}GB'
                        : 'Not configured'),
              ],
            ),
          ),
          _card(
            Column(
              children: [
                ElevatedButton(
                  onPressed: () {
                    setState(() {
                      monitoring = !monitoring;
                      _lastRx = null;
                      _lastTx = null;
                      downloadMBs = 0;
                      uploadMBs = 0;
                    });
                    _setBackgroundService(monitoring);
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF16C7B5),
                    foregroundColor: Colors.black,
                    minimumSize: const Size(double.infinity, 48),
                  ),
                  child: Text(monitoring
                      ? '⏸ Pause Monitoring'
                      : '▶ Resume Monitoring'),
                ),
              ],
            ),
          ),
        ],
      );

  Widget _live() => _card(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Live Data Monitor',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
            const SizedBox(height: 12),
            _row('Download speed', '${downloadMBs.toStringAsFixed(3)} MB/s'),
            _row('Upload speed', '${uploadMBs.toStringAsFixed(3)} MB/s'),
            const Divider(),
            _row('Session traffic', '${totalMB.toStringAsFixed(2)} MB'),
            _row("Service-monitored traffic",
                "${_formatBytes(backgroundUsage["rxBytes"])} received, ${_formatBytes(backgroundUsage["txBytes"])} sent"),
            _row('Monitoring time', '${elapsedSec}s'),
            _row('Seconds per MB',
                secPerMB > 0 ? '${secPerMB.toStringAsFixed(1)}s' : '--'),
            const SizedBox(height: 8),
            Text(
              trafficAvailable
                  ? 'Using Android mobile traffic counters.'
                  : 'Mobile traffic counters are unavailable on this device.',
              style: const TextStyle(color: Colors.grey, fontSize: 12),
            ),
          ],
        ),
      );

  Future<void> _loadBackgroundUsage() async {
    if (backgroundUsageLoading) return;
    backgroundUsageLoading = true;

    try {
      final result = await platform
          .invokeMapMethod<dynamic, dynamic>("getBackgroundUsage");
      if (result == null) return;

      final rx = (result['rxBytes'] as num?)?.toInt() ?? 0;
      final tx = (result['txBytes'] as num?)?.toInt() ?? 0;
      final sampleTime = (result['lastSampleTime'] as num?)?.toInt() ?? 0;

      final prefs = await SharedPreferences.getInstance();
      final hasBaseline = prefs.containsKey('reported_background_rx') &&
          prefs.containsKey('reported_background_tx') &&
          prefs.containsKey('reported_background_time');

      final previousRx = prefs.getInt('reported_background_rx') ?? rx;
      final previousTx = prefs.getInt('reported_background_tx') ?? tx;
      final previousTime = prefs.getInt('reported_background_time') ?? sampleTime;

      final addedBytes =
          (rx >= previousRx ? rx - previousRx : 0) +
          (tx >= previousTx ? tx - previousTx : 0);

      if (hasBaseline && addedBytes > 0) {
        final endMs = sampleTime > previousTime
            ? sampleTime
            : DateTime.now().millisecondsSinceEpoch;
        final start = DateTime.fromMillisecondsSinceEpoch(previousTime);
        final end = DateTime.fromMillisecondsSinceEpoch(endMs);
        final amountMB = addedBytes / (1024 * 1024);

        dataReports.insert(0, {
          'startAt': start.toIso8601String(),
          'endAt': end.toIso8601String(),
          'durationSecs': end.difference(start).inSeconds,
          'dataMB': amountMB,
          'costNGN': bundlePrice > 0 && bundleSizeMB > 0
              ? amountMB * costPerMB
              : null,
          'source': 'background',
        });
        if (dataReports.length > 500) dataReports.removeLast();
        await _saveReports();
      }

      await prefs.setInt('reported_background_rx', rx);
      await prefs.setInt('reported_background_tx', tx);
      await prefs.setInt('reported_background_time', sampleTime);

      if (mounted) {
        setState(() {
          backgroundUsage = Map<String, dynamic>.from(result);
        });
      }
    } catch (_) {
      // Keep the last successfully recorded totals.
    } finally {
      backgroundUsageLoading = false;
    }
  }

  Future<void> _loadPerAppUsage() async {
    setState(() {
      appUsageLoading = true;
      appUsageError = null;
    });
    try {
      final result =
          await platform.invokeMapMethod<dynamic, dynamic>("getPerAppUsage");
      if (!mounted) return;
      if (result == null || result["available"] != true) {
        setState(() {
          appUsage = [];
          appUsageError =
              result?["reason"]?.toString() ?? "STATISTICS_UNAVAILABLE";
          appUsageLoading = false;
        });
        return;
      }
      final raw = result["apps"];
      setState(() {
        appUsage = raw is List
            ? raw
                .whereType<Map>()
                .map((item) => Map<String, dynamic>.from(item))
                .toList()
            : [];
        appUsagePeriodDays = (result["periodDays"] as num?)?.toInt() ?? 30;
        appUsageLoading = false;
      });
    } on PlatformException catch (e) {
      if (!mounted) return;
      setState(() {
        appUsageError = e.message ?? "STATISTICS_UNAVAILABLE";
        appUsageLoading = false;
        appUsage = [];
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        appUsageError = "STATISTICS_UNAVAILABLE";
        appUsageLoading = false;
        appUsage = [];
      });
    }
  }

  Future<void> _openUsageSettings() async {
    try {
      await platform.invokeMethod("openUsageSettings");
    } catch (_) {
      if (mounted)
        setState(() {
          appUsageError = "Unable to open Usage Access settings.";
        });
    }
  }

  String _formatBytes(dynamic value) {
    final bytes = (value as num?)?.toDouble() ?? 0;
    return "${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB";
  }

  Widget _apps() => _card(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text("App Usage",
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
            const SizedBox(height: 6),
            Text(
                "Mobile data usage - Last " +
                    appUsagePeriodDays.toString() +
                    " days",
                style: const TextStyle(color: Colors.grey, fontSize: 12)),
            const SizedBox(height: 12),
            Row(children: [
              ElevatedButton(
                  onPressed: appUsageLoading ? null : _loadPerAppUsage,
                  child: Text(appUsageLoading ? "Loading..." : "Refresh")),
              const SizedBox(width: 10),
              if (appUsageError == "USAGE_ACCESS_REQUIRED")
                ElevatedButton(
                    onPressed: _openUsageSettings,
                    child: const Text("Grant Usage Access")),
            ]),
            const SizedBox(height: 12),
            if (appUsageLoading)
              const Center(child: CircularProgressIndicator())
            else if (appUsageError == "USAGE_ACCESS_REQUIRED")
              const Text(
                  "Usage Access permission is required. Grant it in Android settings, return here, and tap Refresh.",
                  style: TextStyle(color: Colors.orange))
            else if (appUsageError != null)
              Text("App usage statistics unavailable: " + appUsageError!,
                  style: const TextStyle(color: Colors.grey))
            else if (appUsage.isEmpty)
              const Text("No mobile data usage recorded for this period.",
                  style: TextStyle(color: Colors.grey))
            else
              ...appUsage.map((app) => Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Divider(),
                        Text(app["appName"]?.toString() ?? "Unknown app",
                            style:
                                const TextStyle(fontWeight: FontWeight.bold)),
                        Text(app["packageName"]?.toString() ?? "",
                            style: const TextStyle(
                                color: Colors.grey, fontSize: 11)),
                        const SizedBox(height: 5),
                        _row("Download", _formatBytes(app["rxBytes"])),
                        _row("Upload", _formatBytes(app["txBytes"])),
                        _row("Total", _formatBytes(app["totalBytes"])),
                      ])),
          ],
        ),
      );

  Widget _call() {
    final cost = voicePerSecond > 0 ? callSecs * voicePerSecond : null;

    return _card(
      Column(
        children: [
          const Text('AUTOMATIC CALL MONITOR',
              style: TextStyle(color: Colors.grey, fontSize: 12)),
          const SizedBox(height: 12),
          Text(
            _duration(callSecs),
            style: const TextStyle(fontSize: 42, fontWeight: FontWeight.w900),
          ),
          Text(
            callStatus,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Color(0xFF16C7B5), fontSize: 15),
          ),
          const SizedBox(height: 12),
          Text(
            cost == null
                ? 'Call tariff not configured'
                : '₦${cost.toStringAsFixed(2)}',
            style: const TextStyle(
              color: Color(0xFFFFAB00),
              fontSize: 22,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 10),
          const Text(
            'Duration is based on Android phone-state events. '
            'OFFHOOK can include dialling; it does not confirm that the other party answered.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey, fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _reports() {
    final now = DateTime.now();

    List<Map<String, dynamic>> period(
        List<Map<String, dynamic>> rows, bool monthly) {
      return rows.where((r) {
        final d = DateTime.tryParse(r['startAt']?.toString() ?? '');
        if (d == null || d.year != now.year || d.month != now.month) {
          return false;
        }
        return monthly || d.day == now.day;
      }).toList();
    }

    double totalMB(List<Map<String, dynamic>> rows) => rows.fold(
        0.0, (sum, r) => sum + ((r['dataMB'] as num?)?.toDouble() ?? 0));

    String totalCost(List<Map<String, dynamic>> rows) {
      if (rows.isEmpty || rows.any((r) => r['costNGN'] == null)) {
        return 'Tariff unavailable';
      }
      final cost =
          rows.fold(0.0, (sum, r) => sum + (r['costNGN'] as num).toDouble());
      return '₦${cost.toStringAsFixed(2)}';
    }

    Widget summary(String heading, bool monthly) {
      final data = period(dataReports, monthly);
      final calls = period(callReports, monthly);
      return _card(Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(heading,
              style:
                  const TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
          Text('Data consumed: ${totalMB(data).toStringAsFixed(3)} MB'),
          Text('Data cost: ${totalCost(data)}'),
          Text('Calls recorded: ${calls.length}'),
          Text('Call cost: ${totalCost(calls)}'),
        ],
      ));
    }

    Widget reportList(
        String heading, List<Map<String, dynamic>> rows, bool isCall) {
      return _card(Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(heading,
              style:
                  const TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
          if (rows.isEmpty)
            const Text('No reports recorded yet.',
                style: TextStyle(color: Colors.grey)),
          ...rows.take(100).map((r) {
            final start = DateTime.tryParse(r['startAt']?.toString() ?? '');
            final end = DateTime.tryParse(r['endAt']?.toString() ?? '');
            final secs = (r['durationSecs'] as num?)?.toInt() ?? 0;
            final cost = r['costNGN'] as num?;
            final mb = (r['dataMB'] as num?)?.toDouble() ?? 0;
            return ListTile(
              contentPadding: EdgeInsets.zero,
              title:
                  Text(start == null ? 'Timestamp unavailable' : _stamp(start)),
              subtitle: Text(
                'Duration: ${_duration(secs)}'
                '${isCall ? "" : "\nData: ${mb.toStringAsFixed(3)} MB"}'
                '${r['source'] == 'background' ? "\nSource: Background service" : (isCall ? "" : "\nSource: Live monitor")}'
                '\nEnd: ${end == null ? "Unavailable" : _stamp(end)}',
              ),
              trailing: Text(
                  cost == null ? 'Tariff N/A' : '₦${cost.toStringAsFixed(2)}'),
            );
          }),
        ],
      ));
    }

    return Column(children: [
      summary('Today', false),
      summary('This month', true),
      reportList('Data usage reports', dataReports, false),
      reportList('Call reports', callReports, true),
    ]);
  }

  Widget _calculator() {
    final mb = double.tryParse(calcMb.text) ?? 1;
    final sec = double.tryParse(calcSec.text) ?? 4;
    final speed = sec > 0 ? mb / sec : 0.0;
    final timePerMB = mb > 0 ? sec / mb : 0.0;

    return _card(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('How Much Is It Costing Me?',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
          const SizedBox(height: 12),
          const Text('Data consumed (MB)'),
          TextField(
            controller: calcMb,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              hintText: '1',
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 8),
          const Text('Time taken (seconds)'),
          TextField(
            controller: calcSec,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              hintText: '4',
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          Text('Speed: ${speed.toStringAsFixed(3)} MB/s'),
          Text('Time per MB: ${timePerMB.toStringAsFixed(2)} seconds'),
          Text('Cost per second: ₦${(speed * costPerMB).toStringAsFixed(4)}'),
          Text(
            'Cost of session: ₦${(mb * costPerMB).toStringAsFixed(2)}',
            style: const TextStyle(
                fontWeight: FontWeight.bold, color: Color(0xFFFFAB00)),
          ),
        ],
      ),
    );
  }

  Widget _settings() => _card(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Network Settings',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
            const SizedBox(height: 12),
            _row('Detected network', network),
            ElevatedButton(
              onPressed: _refreshNetwork,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF16C7B5),
                foregroundColor: Colors.black,
                minimumSize: const Size(double.infinity, 44),
              ),
              child: const Text('Refresh Network Detection'),
            ),
            const SizedBox(height: 16),
            const Text('Bundle Price (₦)'),
            TextField(
              controller: priceController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                  border: OutlineInputBorder(), hintText: 'e.g. 1000'),
            ),
            const SizedBox(height: 8),
            const Text('Bundle Size (MB)'),
            TextField(
              controller: sizeController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                  border: OutlineInputBorder(), hintText: 'e.g. 2048'),
            ),
            const SizedBox(height: 8),
            const Text('Voice Tariff (₦ per second, if known)'),
            TextField(
              controller: voiceController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                  border: OutlineInputBorder(), hintText: 'Leave 0 if unknown'),
            ),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: _saveSettings,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF16C7B5),
                foregroundColor: Colors.black,
                minimumSize: const Size(double.infinity, 48),
              ),
              child: const Text('Save Settings'),
            ),
            const SizedBox(height: 8),
            const Text(
              'Network detection is automatic. Enter your actual bundle and voice tariff details for estimates.',
              style: TextStyle(color: Colors.grey, fontSize: 12),
            ),
          ],
        ),
      );
}
