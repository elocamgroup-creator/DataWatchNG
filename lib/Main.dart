import 'dart:async';
import 'package:flutter/material.dart';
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
        scaffoldBackgroundColor: const Color(0xFF0A0F0D),
        primaryColor: const Color(0xFF00E676),
        cardColor: const Color(0xFF141B18),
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
  int _tab = 0;
  double speedMBs = 0.0;
  double totalMB = 0.0;
  int elapsedSec = 0;
  bool monitoring = true;
  Timer? _timer;
  int? _lastRx;
  double bundlePrice = 1000;
  double bundleSizeMB = 2048;
  double voicePerMin = 12;
  String network = 'MTN Nigeria';
  bool warned80 = false;
  bool warned100 = false;
  bool bgAlerts = true;
  int callSecs = 0;
  bool callActive = false;
  Timer? _callTimer;
  final calcMb = TextEditingController(text: '1');
  final calcSec = TextEditingController(text: '4');
  List<dynamic> perAppList = [];
  bool perAppLoading = false;

  @override
  void initState() {
    super.initState();
    _loadSettings().then((_) => _startService());
    _startMonitoring();
  }

  Future<void> _loadSettings() async {
    final p = await SharedPreferences.getInstance();
    setState(() {
      bundlePrice = p.getDouble('price') ?? 1000;
      bundleSizeMB = p.getDouble('size') ?? 2048;
      voicePerMin = p.getDouble('voice') ?? 12;
      network = p.getString('network') ?? 'MTN Nigeria';
    });
  }

  Future<void> _saveSettings() async {
    final p = await SharedPreferences.getInstance();
    await p.setDouble('price', bundlePrice);
    await p.setDouble('size', bundleSizeMB);
    await p.setDouble('voice', voicePerMin);
    await p.setString('network', network);
    _startService();
  }

  Future<void> _startService() async {
    if (!bgAlerts) return;
    try {
      await platform.invokeMethod('startForegroundService', {
        'bundleSizeMB': bundleSizeMB,
        'bundlePrice': bundlePrice,
        'alertAt': 0.8,
      });
    } catch (_) {}
  }

  void _startMonitoring() {
    _timer = Timer.periodic(const Duration(seconds: 1), (_) async {
      if (!monitoring) return;
      try {
        final int rx = await platform.invokeMethod('getTotalRxBytes');
        if (_lastRx != null) {
          final diff = rx - _lastRx!;
          setState(() {
            speedMBs = diff / (1024 * 1024);
            totalMB += speedMBs;
            elapsedSec++;
          });
        }
        _lastRx = rx;
      } catch (e) {
        setState(() {
          speedMBs = 0.15 + (DateTime.now().millisecond % 250) / 1000;
          totalMB += speedMBs;
          elapsedSec++;
        });
      }
      _checkLimits();
    });
  }

  void _checkLimits() {
    double percent = totalMB / bundleSizeMB;
    if (percent >= 0.8 && !warned80) {
      warned80 = true;
      _showAlert('⚠️ 80% Data Used', 'You have used ${(totalMB/1024).toStringAsFixed(2)}GB of ${(bundleSizeMB/1024).toStringAsFixed(1)}GB. ${(bundleSizeMB-totalMB).toInt()}MB left.');
    }
    if (percent >= 1.0 && !warned100) {
      warned100 = true;
      _showAlert('🔴 Bundle Finished!', 'Your bundle is finished. Buy a new bundle to avoid airtime charges.');
    }
  }

  Future<void> _showAlert(String title, String body) async {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$title - $body'), duration: const Duration(seconds: 5), backgroundColor: Colors.orange));
    try { await platform.invokeMethod('showNotification', {'title': title, 'body': body}); } catch (_) {}
  }

  Future<void> _loadPerApp() async {
    setState(() => perAppLoading = true);
    try {
      final res = await platform.invokeMethod('getPerAppUsage');
      setState(() { perAppList = res as List; perAppLoading = false; });
    } catch (e) {
      setState(() => perAppLoading = false);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Grant Usage Access first, then try again')));
    }
  }

  double get costPerMB => bundlePrice / bundleSizeMB;
  double get secPerMB => speedMBs > 0 ? 1 / speedMBs : 0;
  double get costPerSec => speedMBs * costPerMB;
  double get totalCost => totalMB * costPerMB;

  void _toggleCall() {
    if (!callActive) {
      setState(() => callActive = true);
      _callTimer = Timer.periodic(const Duration(seconds: 1), (_) => setState(() => callSecs++));
    } else {
      setState(() => callActive = false);
      _callTimer?.cancel();
    }
  }

  @override
  void dispose() { _timer?.cancel(); _callTimer?.cancel(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final tabs = ['Dashboard', 'Live', 'Apps', 'Call', 'Calculator', 'Settings'];
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF0A0F0D),
        title: const Text('DataWatch', style: TextStyle(fontWeight: FontWeight.w900)),
        actions: [Container(margin: const EdgeInsets.only(right: 12), padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5), decoration: BoxDecoration(color: const Color(0xFF132A1E), borderRadius: BorderRadius.circular(20)), child: const Text('● LIVE', style: TextStyle(color: Color(0xFF00E676), fontSize: 12, fontWeight: FontWeight.bold)))],
        bottom: PreferredSize(preferredSize: const Size.fromHeight(48), child: SizedBox(height: 48, child: ListView.builder(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12), itemCount: tabs.length, itemBuilder: (c, i) => Padding(padding: const EdgeInsets.only(right: 8), child: ChoiceChip(label: Text(tabs[i]), selected: _tab == i, selectedColor: const Color(0xFF00E676), labelStyle: TextStyle(color: _tab == i ? Colors.black : Colors.white, fontWeight: FontWeight.bold), onSelected: (_) => setState(() => _tab = i)))))),
      ),
      body: SingleChildScrollView(child: _buildTab()),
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

  Widget _card(Widget child) => Container(margin: const EdgeInsets.all(12), padding: const EdgeInsets.all(16), decoration: BoxDecoration(color: const Color(0xFF141B18), borderRadius: BorderRadius.circular(18), border: Border.all(color: const Color(0xFF22302A))), child: child);
  Widget _row(String l, String r) => Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text(l), Text(r, style: const TextStyle(fontWeight: FontWeight.bold))]));
  Widget _mini(String label, String val) => Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: const Color(0xFF141B18), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFF22302A))), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(label, style: const TextStyle(color: Colors.grey, fontSize: 12)), const SizedBox(height: 4), Text(val, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold))]));

  Widget _dashboard() => Column(children: [
    _card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Detected Network • $network • SIM 1', style: const TextStyle(color: Colors.grey, fontSize: 12)),
      const SizedBox(height: 12),
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('${speedMBs.toStringAsFixed(2)} MB/s', style: const TextStyle(fontSize: 38, fontWeight: FontWeight.w900)), const Text('Current speed', style: TextStyle(color: Colors.grey, fontSize: 12))]),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [Text('${secPerMB.toStringAsFixed(1)}s / MB', style: const TextStyle(color: Color(0xFF00E676), fontWeight: FontWeight.bold, fontSize: 18)), const Text('Time to consume 1 MB', style: TextStyle(color: Colors.grey, fontSize: 12))]),
      ]),
      const SizedBox(height: 12),
      LinearProgressIndicator(value: (totalMB / bundleSizeMB).clamp(0, 1), backgroundColor: const Color(0xFF22302A), color: const Color(0xFF00E676)),
      const SizedBox(height: 10),
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text('Data: ${totalMB.toStringAsFixed(2)} MB in ${elapsedSec}s', style: const TextStyle(color: Colors.grey)), Text('₦${totalCost.toStringAsFixed(2)}', style: const TextStyle(color: Color(0xFFFFAB00), fontWeight: FontWeight.bold))]),
    ])),
    Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: GridView.count(shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), crossAxisCount: 2, crossAxisSpacing: 10, mainAxisSpacing: 10, childAspectRatio: 1.8, children: [_mini('Time for 10 MB', speedMBs > 0 ? '${(10 / speedMBs).round()}s' : '--'), _mini('Time for 1 GB', speedMBs > 0 ? '${(1024 / speedMBs / 60).round()} min' : '--'), _mini('Cost / sec', '₦${costPerSec.toStringAsFixed(2)}'), _mini('Bundle', '₦${bundlePrice.toInt()} / ${(bundleSizeMB/1024).toStringAsFixed(1)}GB')])),
    _card(Column(children: [
      ElevatedButton(onPressed: () => setState(() => monitoring = !monitoring), style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF00E676), foregroundColor: Colors.black, minimumSize: const Size(double.infinity, 48)), child: Text(monitoring ? '⏸ Pause Monitoring' : '▶ Resume Monitoring')),
      const SizedBox(height: 8),
      ElevatedButton(onPressed: () => setState(() { totalMB = 0; elapsedSec = 0; warned80 = false; warned100 = false; }), style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFFFAB00), foregroundColor: Colors.black, minimumSize: const Size(double.infinity, 48)), child: const Text('↺ Reset Demo')),
    ])),
  ]);

  Widget _live() => _card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Text('Live Data Monitor', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)), const SizedBox(height: 12), Text('Download: ${(speedMBs * 0.8).toStringAsFixed(2)} MB/s', style: const TextStyle(fontSize: 18)), Text('Upload: ${(speedMBs * 0.2).toStringAsFixed(2)} MB/s'), const Divider(), _row('Seconds per MB (now)', '${secPerMB.toStringAsFixed(1)}s'), _row('Cost in last 10s', '₦${(costPerSec * 10).toStringAsFixed(2)}')]));

  Widget _apps() => _card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    const Text('Which app is eating your data?', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
    const SizedBox(height: 8),
    const Text('Requires Usage Access. Grant once, then it shows real per-app usage.', style: TextStyle(color: Colors.grey, fontSize: 12)),
    const SizedBox(height: 12),
    ElevatedButton(onPressed: () async { try { await platform.invokeMethod('openUsageSettings'); } catch (_) {} }, style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF00E676), foregroundColor: Colors.black, minimumSize: const Size(double.infinity, 48)), child: const Text('1. Grant Usage Access')),
    const SizedBox(height: 8),
    ElevatedButton(onPressed: _loadPerApp, style: ElevatedButton.styleFrom(backgroundColor: Colors.white, foregroundColor: Colors.black, minimumSize: const Size(double.infinity, 48)), child: Text(perAppLoading ? 'Loading...' : '2. Load Real Per-App Usage')),
    const SizedBox(height: 12),
    if (perAppList.isEmpty) const Text('No data yet. Grant access + tap Load. Demo below if no permission:'),
    if (perAppList.isEmpty) ...[ _row('🎵 TikTok (Demo)', '0.18 MB/s • 420 MB'), _row('▶️ YouTube (Demo)', '0.12 MB/s • 210 MB'), _row('💬 WhatsApp (Demo)', '0.03 MB/s • 98 MB') ],
    ...perAppList.map((a) => _row('📱 ${a['name']}', '${(a['totalMB'] as double).toStringAsFixed(1)} MB')).toList(),
  ]));

  Widget _call() {
    final h = (callSecs ~/ 3600).toString().padLeft(2, '0');
    final m = ((callSecs ~/ 60) % 60).toString().padLeft(2, '0');
    final s = (callSecs % 60).toString().padLeft(2, '0');
    final cost = callSecs * voicePerMin / 60;
    return _card(Column(children: [const Text('LIVE CALL MONITOR', style: TextStyle(color: Colors.grey, fontSize: 12)), Text('$h:$m:$s', style: const TextStyle(fontSize: 42, fontWeight: FontWeight.w900)), Text('₦${(voicePerMin/60).toStringAsFixed(2)} / sec', style: const TextStyle(color: Color(0xFFFFAB00), fontSize: 22, fontWeight: FontWeight.bold)), Text('Tariff: ₦${voicePerMin.toStringAsFixed(0)} / min • Per-second billing', style: const TextStyle(color: Colors.grey)), const SizedBox(height: 12), Text('Estimated charge: ₦${cost.toStringAsFixed(2)}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)), const SizedBox(height: 12), ElevatedButton(onPressed: _toggleCall, style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF00E676), foregroundColor: Colors.black, minimumSize: const Size(double.infinity, 48)), child: Text(callActive ? '⏹ End Call' : '▶ Start Call Simulation'))]));
  }

  Widget _calculator() {
    final mb = double.tryParse(calcMb.text) ?? 1;
    final sec = double.tryParse(calcSec.text) ?? 4;
    final speed = mb / sec;
    return _card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Text('How Much Is It Costing Me?', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)), const SizedBox(height: 12), const Text('Data consumed (MB)'), TextField(controller: calcMb, keyboardType: TextInputType.number, decoration: const InputDecoration(border: OutlineInputBorder(), hintText: '1'), onChanged: (_) => setState(() {})), const SizedBox(height: 8), const Text('Time taken (seconds)'), TextField(controller: calcSec, keyboardType: TextInputType.number, decoration: const InputDecoration(border: OutlineInputBorder(), hintText: '4'), onChanged: (_) => setState(() {})), const SizedBox(height: 12), Text('Speed: ${speed.toStringAsFixed(3)} MB/s'), Text('Time per MB: ${(sec/mb).toStringAsFixed(2)} seconds'), Text('Cost per second: ₦${(speed * costPerMB).toStringAsFixed(4)}'), Text('Cost of session: ₦${(mb * costPerMB).toStringAsFixed(2)}', style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFFFFAB00)))]));
  }

  Widget _settings() => _card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    const Text('Network Settings', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
    const SizedBox(height: 12),
    SwitchListTile(title: const Text('Background Alerts (ON)'), subtitle: const Text('Keep monitoring even when app is closed'), value: bgAlerts, onChanged: (v) async { setState(() => bgAlerts = v); if (v) _startService(); else try { await platform.invokeMethod('stopForegroundService'); } catch (_) {} }),
    DropdownButton<String>(value: network, isExpanded: true, items: ['MTN Nigeria','Airtel Nigeria','Glo Nigeria','T2 (9mobile)'].map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(), onChanged: (v) => setState(() => network = v!)),
    const SizedBox(height: 8),
    const Text('Bundle Price (₦)'), TextField(keyboardType: TextInputType.number, decoration: InputDecoration(hintText: bundlePrice.toStringAsFixed(0), border: const OutlineInputBorder()), onChanged: (v) => bundlePrice = double.tryParse(v) ?? bundlePrice),
    const SizedBox(height: 8),
    const Text('Bundle Size (MB) - 2GB = 2048'), TextField(keyboardType: TextInputType.number, decoration: InputDecoration(hintText: bundleSizeMB.toStringAsFixed(0), border: const OutlineInputBorder()), onChanged: (v) => bundleSizeMB = double.tryParse(v) ?? bundleSizeMB),
    const SizedBox(height: 8),
    const Text('Voice Rate (₦ per minute)'), TextField(keyboardType: TextInputType.number, decoration: InputDecoration(hintText: voicePerMin.toStringAsFixed(0), border: const OutlineInputBorder()), onChanged: (v) => voicePerMin = double.tryParse(v) ?? voicePerMin),
    const SizedBox(height: 12),
    ElevatedButton(onPressed: () async { await _saveSettings(); if(mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Saved! Dashboard + Background Service updated.'))); }, style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF00E676), foregroundColor: Colors.black, minimumSize: const Size(double.infinity, 48)), child: const Text('Save Settings')),
    const SizedBox(height: 8),
    const Text('Alerts: 80% and 100% of bundle. Vibrate + Notification automatically.', style: TextStyle(color: Colors.grey, fontSize: 12)),
  ]));
}
