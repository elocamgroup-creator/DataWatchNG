import 'dart:async';
import 'package:material_ui/material_ui.dart';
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
      home: const HomeScreen(),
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
  bool monitoring = true;

  Timer? _timer;
  StreamSubscription<dynamic>? _callSubscription;
  Timer? _callTimer;

  String network = 'Unknown';
  String callStatus = 'Waiting for phone permission';
  int callSecs = 0;
  bool callActive = false;

  double bundlePrice = 0;
  double bundleSizeMB = 2048;
  double voicePerMin = 0;

  final calcMb = TextEditingController(text: '1');
  final calcSec = TextEditingController(text: '4');
  final priceController = TextEditingController();
  final sizeController = TextEditingController();
  final voiceController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadSettings();
    _startMonitoring();
    _listenForCalls();
    _refreshNetwork();
  }

  Future<void> _loadSettings() async {
    final p = await SharedPreferences.getInstance();
    if (!mounted) return;

    setState(() {
      bundlePrice = p.getDouble('price') ?? 0;
      bundleSizeMB = p.getDouble('size') ?? 2048;
      voicePerMin = p.getDouble('voice') ?? 0;

      priceController.text = bundlePrice.toStringAsFixed(0);
      sizeController.text = bundleSizeMB.toStringAsFixed(0);
      voiceController.text = voicePerMin.toStringAsFixed(0);
    });
  }

  Future<void> _saveSettings() async {
    bundlePrice = double.tryParse(priceController.text) ?? 0;
    bundleSizeMB = double.tryParse(sizeController.text) ?? 2048;
    voicePerMin = double.tryParse(voiceController.text) ?? 0;

    if (bundleSizeMB <= 0) bundleSizeMB = 2048;

    final p = await SharedPreferences.getInstance();
    await p.setDouble('price', bundlePrice);
    await p.setDouble('size', bundleSizeMB);
    await p.setDouble('voice', voicePerMin);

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
      });

      if (result['permissionRequired'] == true) {
        await platform.invokeMethod('requestPhonePermission');
      }
    } catch (_) {
      if (mounted) setState(() => network = 'Unavailable');
    }
  }

  void _startMonitoring() {
    _timer?.cancel();

    _timer = Timer.periodic(const Duration(seconds: 1), (_) async {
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

    _callSubscription =
        callChannel.receiveBroadcastStream().listen((event) {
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
            callActive = true;
            _startCallTimer();
          }
          callStatus = 'Phone call active (OFFHOOK)';
        } else if (state == 'IDLE') {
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

  void _startCallTimer() {
    _callTimer?.cancel();
    _callTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && callActive) {
        setState(() => callSecs++);
      }
    });
  }

  double get costPerMB =>
      bundleSizeMB > 0 ? bundlePrice / bundleSizeMB : 0;

  double get currentSpeed => downloadMBs + uploadMBs;

  double get secPerMB =>
      currentSpeed > 0 ? 1 / currentSpeed : 0;

  double get costPerSec => currentSpeed * costPerMB;

  double get totalCost => totalMB * costPerMB;

  String _duration(int seconds) {
    final h = (seconds ~/ 3600).toString().padLeft(2, '0');
    final m = ((seconds ~/ 60) % 60).toString().padLeft(2, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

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
    if (_tab == 4) return _calculator();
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
                _mini('Cost / sec',
                    bundlePrice > 0 ? '₦${costPerSec.toStringAsFixed(4)}' : '--'),
                _mini('Bundle', bundlePrice > 0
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

  Widget _apps() => _card(
        const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('App Usage',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
            SizedBox(height: 12),
            Text(
              'Per-app mobile data measurements are not yet implemented. '
              'No estimated or demo app figures are displayed.',
              style: TextStyle(color: Colors.grey),
            ),
          ],
        ),
      );

  Widget _call() {
    final cost = voicePerMin > 0 ? callSecs * voicePerMin / 60 : null;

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
            cost == null ? 'Call tariff not configured' : '₦${cost.toStringAsFixed(2)}',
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
          Text(
              'Cost per second: ₦${(speed * costPerMB).toStringAsFixed(4)}'),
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
            const Text('Voice Tariff (₦ per minute, if known)'),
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
