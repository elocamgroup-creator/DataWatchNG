import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Universal network-device overview. Android exposes only best-effort LAN
/// discovery to ordinary apps; blocking is deliberately disabled unless a
/// supported router/OEM management API is available.
class HotspotGuardianScreen extends StatefulWidget {
  const HotspotGuardianScreen({super.key});

  @override
  State<HotspotGuardianScreen> createState() => _HotspotGuardianScreenState();
}

class _HotspotGuardianScreenState extends State<HotspotGuardianScreen> {
  static const MethodChannel _channel = MethodChannel('com.datawatch.ng/usage');
  static const Color _teal = Color(0xFF16C7B5);
  static const Color _navy = Color(0xFF0B1220);
  static const Color _card = Color(0xFF151F30);

  String _mode = 'hotspot';
  bool _loading = false;
  String _status = 'Not scanned yet';
  String _networkName = 'Network not identified';
  String _message = 'Scan to check whether connected devices are visible.';
  bool _directHotspotDiscoveryAvailable = false;
  bool _hotspotAssistantEnabled = false;
  List<String> _settingsEntries = []; 
  int _settingsCapturedAt = 0;
  List<Map<String, dynamic>> _devices = [];
  final List<String> _alerts = [];
  final Set<String> _knownDevices = {};
  Timer? _pollTimer;
  Timer? _durationTimer;
  final Map<String, DateTime> _firstSeen = {};
  final Map<String, DateTime> _lastSeen = {};
  DateTime _clock = DateTime.now();

  @override
  void initState() {
    super.initState();
    _durationTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _clock = DateTime.now());
    });
    // The foreground DataWatch monitoring service also scans in the background.
    // This screen timer refreshes the visible device list while the page is open.
    _pollTimer = Timer.periodic(const Duration(seconds: 25), (_) {
      if (mounted && !_loading) _scan();
    });
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _durationTimer?.cancel();
    super.dispose();
  }

  Future<void> _openAccessControls() async {
    try {
      final opened = await _channel.invokeMethod<bool>(
        'openGuardianAccessControls',
        <String, dynamic>{'mode': _mode},
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(opened == true
            ? (_mode == 'hotspot'
                ? 'Phone hotspot settings opened. Use Allowed devices / Block list if your phone provides it.'
                : 'Wi-Fi settings opened. Router device blocking must be done in the router admin page.')
            : 'Access controls could not be opened on this device.'),
        duration: const Duration(seconds: 5),
      ));
    } on PlatformException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(e.message ?? 'Could not open network access controls.'),
      ));
    }
  }

  Future<void> _scan() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _status = 'Scanning…';
    });
    try {
      final result = await _channel.invokeMapMethod<String, dynamic>(
        'getLocalNetworkDevices',
        <String, dynamic>{'mode': _mode},
      );
      if (!mounted) return;
      final raw = result?['devices'];
      if (_mode == 'hotspot') {
        try {
          _hotspotAssistantEnabled = await _channel.invokeMethod<bool>('isHotspotAccessibilityEnabled') ?? false;
          final snapshot = await _channel.invokeMapMethod<String, dynamic>('getHotspotAccessibilitySnapshot');
          _settingsEntries = (snapshot?['entries'] as List?)
              ?.map((value) => value.toString()).toList() ?? [];
          _settingsCapturedAt = (snapshot?['capturedAt'] as num?)?.toInt() ?? 0;
        } catch (_) {
          _hotspotAssistantEnabled = false;
          _settingsEntries = [];
          _settingsCapturedAt = 0;
        }
      }
      final devices = raw is List
          ? raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
          : <Map<String, dynamic>>[];
      final prefs = await SharedPreferences.getInstance();
      final now = DateTime.now();
      for (final device in devices) {
        final id = (device['mac'] ?? device['ip'] ?? '').toString();
        if (id.isEmpty) continue;
        final key = 'guardian_seen_${_mode}_$id';
        final saved = prefs.getInt(key);
        final first = saved == null
            ? now
            : DateTime.fromMillisecondsSinceEpoch(saved);
        _firstSeen[id] = first;
        _lastSeen[id] = now;
        if (saved == null) await prefs.setInt(key, now.millisecondsSinceEpoch);
        if (_knownDevices.add(id)) {
          final label = (device['name'] ?? device['ip'] ?? 'A device').toString();
          _alerts.insert(0, 'New device detected: $label');
        }
        device['duration'] = _formatDuration(now.difference(first));
      }
      // Keep a short grace period for brief discovery gaps; remove old sessions
      // only after the device has been absent from repeated scans.
      for (final entry in _lastSeen.entries.toList()) {
        if (!devices.any((item) =>
            (item['mac'] ?? item['ip'] ?? '').toString() == entry.key) &&
            now.difference(entry.value) > const Duration(minutes: 10)) {
          _firstSeen.remove(entry.key);
          _lastSeen.remove(entry.key);
          await prefs.remove('guardian_seen_${_mode}_${entry.key}');
        }
      }
      setState(() {
        _devices = devices;
        _networkName = (result?['networkName'] ?? 'Network not identified').toString();
        _directHotspotDiscoveryAvailable = result?['discoveryAvailable'] == true;
        _message = (result?['discoveryNote'] ??
            'Discovery is best-effort. Some devices may not appear.').toString();
        _status = _mode == 'hotspot' && !_directHotspotDiscoveryAvailable
            ? 'Phone settings required'
            : devices.isEmpty
                ? 'No devices visible in scan'
                : '${devices.length} device${devices.length == 1 ? '' : 's'} visible';
        if (_alerts.length > 8) _alerts.removeRange(8, _alerts.length);
      });
    } on PlatformException catch (e) {
      if (!mounted) return;
      setState(() {
        _status = 'Scan unavailable';
        _message = e.message ?? 'Android could not inspect this network.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _status = 'Scan unavailable';
        _message = 'This Android version or network does not expose device discovery.';
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Widget _panel({required Widget child, EdgeInsets padding = const EdgeInsets.all(16)}) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFF263B50)),
      ),
      child: child,
    );
  }

  Widget _modeButton(String value, String label, IconData icon) {
    final selected = _mode == value;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(13),
        onTap: () => setState(() {
          _mode = value;
          _devices = [];
          _firstSeen.clear();
          _lastSeen.clear();
          _knownDevices.clear();
          _status = 'Ready to scan';
          _message = value == 'hotspot'
              ? 'Android may hide the phone hotspot client list from third-party apps.'
              : 'Checks devices visible on the connected Wi-Fi network.';
        }),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 8),
          decoration: BoxDecoration(
            color: selected ? const Color(0xFF123D49) : const Color(0xFF101A29),
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: selected ? _teal : const Color(0xFF2B3B50)),
          ),
          child: Column(children: [
            Icon(icon, color: selected ? _teal : Colors.white60, size: 23),
            const SizedBox(height: 6),
            Text(label, textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold,
                color: selected ? Colors.white : Colors.white70)),
          ]),
        ),
      ),
    );
  }

  String _formatDuration(Duration duration) {
    final seconds = duration.inSeconds < 0 ? 0 : duration.inSeconds;
    final days = seconds ~/ 86400;
    final hours = (seconds % 86400) ~/ 3600;
    final minutes = (seconds % 3600) ~/ 60;
    final secs = seconds % 60;
    if (days > 0) return '${days}d ${hours}h ${minutes}m';
    if (hours > 0) return '${hours}h ${minutes}m';
    if (minutes > 0) return '${minutes}m ${secs}s';
    return '${secs}s';
  }

  Widget _deviceTile(Map<String, dynamic> device, int index) {
    final ip = (device['ip'] ?? 'IP unavailable').toString();
    final mac = (device['mac'] ?? 'Hardware address unavailable').toString();
    final name = (device['name'] ?? 'Device name unavailable').toString();
    final id = (device['mac'] ?? device['ip'] ?? '').toString();
    final first = _firstSeen[id] ?? _clock;
    final duration = _formatDuration(_clock.difference(first));
    return Container(
      margin: const EdgeInsets.only(bottom: 9),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF101A29),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF293D52)),
      ),
      child: Row(children: [
        Container(
          width: 42, height: 42,
          decoration: BoxDecoration(
            color: index.isEven ? const Color(0xFF123D49) : const Color(0xFF30284B),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(Icons.devices_rounded,
            color: index.isEven ? _teal : const Color(0xFFBBA7FF)),
        ),
        const SizedBox(width: 11),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(name, maxLines: 1, overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          const SizedBox(height: 3),
          Text(ip, style: const TextStyle(color: Colors.white70, fontSize: 11)),
          Text(mac, style: const TextStyle(color: Colors.white38, fontSize: 10)),
          const SizedBox(height: 4),
          Row(children: [
            const Icon(Icons.timer_outlined, color: Color(0xFF70DCCB), size: 12),
            const SizedBox(width: 4),
            Text('Seen for $duration', style: const TextStyle(color: Color(0xFF70DCCB), fontSize: 10)),
          ]),
        ])),
        const SizedBox(width: 8),
        OutlinedButton.icon(
          onPressed: _openAccessControls,
          icon: const Icon(Icons.admin_panel_settings_outlined, size: 14),
          label: const Text('Open controls', style: TextStyle(fontSize: 9)),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(112, 34),
            padding: const EdgeInsets.symmetric(horizontal: 7),
            foregroundColor: const Color(0xFF8BE9DC),
            side: const BorderSide(color: Color(0xFF2B9D91)),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
          ),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isHotspot = _mode == 'hotspot';
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          padding: const EdgeInsets.all(19),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF075A62), Color(0xFF24335D)],
              begin: Alignment.topLeft, end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFF2A9D9A)),
          ),
          child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              CircleAvatar(radius: 23, backgroundColor: Color(0x3325D8C4),
                child: Icon(Icons.router_rounded, color: Color(0xFF72F0DF), size: 25)),
              SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('NETWORK PROTECTION', style: TextStyle(
                  color: Color(0xFF9DE8DF), fontSize: 10, letterSpacing: 1.1,
                  fontWeight: FontWeight.bold)),
                SizedBox(height: 4),
                Text('Hotspot & Wi-Fi Guardian', style: TextStyle(
                  color: Colors.white, fontWeight: FontWeight.w900, fontSize: 19)),
              ])),
            ]),
            SizedBox(height: 12),
            Text('See devices visible on your network and check which protection controls your device supports.',
              style: TextStyle(color: Colors.white70, fontSize: 12, height: 1.4)),
          ]),
        ),
        const SizedBox(height: 13),
        Row(children: [
          _modeButton('hotspot', 'Phone Hotspot', Icons.wifi_tethering_rounded),
          const SizedBox(width: 10),
          _modeButton('router', 'Wi-Fi Router', Icons.router_outlined),
        ]),
        const SizedBox(height: 13),
        _panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Connection overview', style: TextStyle(
                color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              Text(isHotspot ? 'Phone hotspot • SIM data sharing' : 'Connected Wi-Fi • Router network',
                style: const TextStyle(color: Colors.white54, fontSize: 11)),
            ])),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(color: const Color(0xFF173A32),
                borderRadius: BorderRadius.circular(20)),
              child: Text(_loading ? 'SCANNING' : '$_status',
                style: const TextStyle(color: Color(0xFF70E2B7), fontSize: 10,
                  fontWeight: FontWeight.bold)),
            ),
          ]),
          const SizedBox(height: 13),
          Row(children: [
            Expanded(child: _metric(Icons.devices_rounded, '${_devices.length}', 'Visible devices', const Color(0xFF70DCCB))),
            const SizedBox(width: 9),
            Expanded(child: _metric(isHotspot ? Icons.sim_card_rounded : Icons.router_rounded,
              isHotspot ? 'SIM' : 'Wi-Fi', isHotspot ? 'Mobile data source' : 'Network source',
              const Color(0xFFBBA7FF))),
          ]),
          const SizedBox(height: 12),
          Text(_networkName, style: const TextStyle(color: Colors.white70, fontSize: 12)),
          const SizedBox(height: 8),
          SizedBox(width: double.infinity, child: ElevatedButton.icon(
            onPressed: _loading ? null : _scan,
            icon: _loading
                ? const SizedBox(width: 17, height: 17, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.radar_rounded),
            label: Text(_loading ? 'Scanning network…' : 'Scan for connected devices'),
            style: ElevatedButton.styleFrom(
              backgroundColor: _teal, foregroundColor: _navy,
              minimumSize: const Size(double.infinity, 46),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
          )),
        ])),
        const SizedBox(height: 13),
        _panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Expanded(child: Text('Connected devices', style: TextStyle(
              color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold))),
            Text('${_devices.length} found', style: const TextStyle(color: _teal, fontSize: 11)),
          ]),
          const SizedBox(height: 10),
          if (_devices.isEmpty)
            Container(
              width: double.infinity, padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 12),
              decoration: BoxDecoration(color: const Color(0xFF101A29),
                borderRadius: BorderRadius.circular(13)),
              child: Column(children: [
                const Icon(Icons.wifi_find_rounded, color: Colors.white38, size: 34),
                const SizedBox(height: 8),
                Text(_loading
                    ? 'Checking the network…'
                    : (isHotspot && !_directHotspotDiscoveryAvailable
                        ? 'View clients in phone settings'
                        : 'No devices visible in this scan'),
                  style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                Text(isHotspot
                    ? 'On this Android version, DataWatchNG cannot read Samsung’s Connected devices list directly. Use the button below to open hotspot controls.'
                    : 'This scan only finds devices Android exposes on the current Wi-Fi network; it may not show every connected client.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white38, fontSize: 11)),
                if (isHotspot) ...[
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _openAccessControls,
                    icon: const Icon(Icons.settings_outlined),
                    label: const Text('Open phone hotspot settings'),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () async {
                      await _channel.invokeMethod('openHotspotAccessibilitySettings');
                      if (!mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                        content: Text('Enable “DataWatchNG Hotspot Screen Assistant”, then return here and scan again.'),
                        duration: Duration(seconds: 6),
                      ));
                    },
                    icon: const Icon(Icons.accessibility_new_rounded),
                    label: Text(_hotspotAssistantEnabled
                        ? 'Accessibility assistant enabled'
                        : 'Enable Samsung screen assistant'),
                  ),
                  if (_settingsEntries.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    const Align(alignment: Alignment.centerLeft,
                      child: Text('Entries read from Samsung Settings',
                        style: TextStyle(color: Color(0xFF70DCCB), fontWeight: FontWeight.bold, fontSize: 12))),
                    const SizedBox(height: 6),
                    ..._settingsEntries.map((entry) => Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(bottom: 5),
                      padding: const EdgeInsets.all(9),
                      decoration: BoxDecoration(color: const Color(0xFF172638),
                        borderRadius: BorderRadius.circular(9)),
                      child: Text(entry, style: const TextStyle(color: Colors.white70, fontSize: 11)),
                    )),
                    Text(_settingsCapturedAt > 0
                        ? 'Screen read: ${DateTime.fromMillisecondsSinceEpoch(_settingsCapturedAt).toLocal()}'
                        : 'No recent screen capture',
                      style: const TextStyle(color: Colors.white38, fontSize: 9)),
                  ],
                ],
              ]),
            )
          else
            ..._devices.asMap().entries.map((entry) => _deviceTile(entry.value, entry.key)),
          const SizedBox(height: 5),
          Container(
            padding: const EdgeInsets.all(11),
            decoration: BoxDecoration(color: const Color(0xFF382B19),
              borderRadius: BorderRadius.circular(12)),
            child: const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.lock_clock_outlined, color: Colors.orangeAccent, size: 18),
              SizedBox(width: 8),
              Expanded(child: Text(
                'The control beside a device opens your phone or router settings; it does not block that device directly. On supported Samsung models, look for More options → Allowed devices and enable Allowed devices only. Router client blocking must be completed in the router admin page. DataWatchNG will not claim a block unless the network confirms it.',
                style: TextStyle(color: Color(0xFFFFD8A8), fontSize: 11, height: 1.4))),
            ]),
          ),
        ])),
        const SizedBox(height: 13),
        _panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Row(children: [
            Icon(Icons.shield_outlined, color: Color(0xFFBBA7FF), size: 19),
            SizedBox(width: 8),
            Text('Blocked devices', style: TextStyle(
              color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold)),
          ]),
          const SizedBox(height: 8),
          const Text('No confirmed blocks are recorded. Android does not expose a universal third-party API for hotspot client blocking, so use the native controls opened by each device action. Router blocks are managed by the router itself.',
            style: TextStyle(color: Colors.white54, fontSize: 11, height: 1.4)),
        ])),
        const SizedBox(height: 13),
        _panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Row(children: [
            Icon(Icons.notifications_active_outlined, color: Color(0xFF70DCCB), size: 19),
            SizedBox(width: 8),
            Text('Connection alerts', style: TextStyle(
              color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold)),
          ]),
          const SizedBox(height: 8),
          if (_alerts.isEmpty)
            const Text('Newly visible devices are also sent as Android notifications while DataWatch background monitoring is active and notification permission is allowed.',
              style: TextStyle(color: Colors.white54, fontSize: 11, height: 1.4))
          else
            ..._alerts.map((alert) => Padding(
              padding: const EdgeInsets.only(bottom: 7),
              child: Row(children: [
                const Icon(Icons.circle, color: Color(0xFF70DCCB), size: 7),
                const SizedBox(width: 8),
                Expanded(child: Text(alert, style: const TextStyle(color: Colors.white70, fontSize: 11))),
              ]),
            )),
        ])),
        const SizedBox(height: 10),
        Text(_message, style: const TextStyle(color: Colors.white38, fontSize: 10, height: 1.4)),
      ]),
    );
  }

  Widget _metric(IconData icon, String value, String label, Color color) {
    return Container(
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(color: const Color(0xFF101A29),
        borderRadius: BorderRadius.circular(13)),
      child: Row(children: [
        Icon(icon, color: color, size: 20),
        const SizedBox(width: 8),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(value, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15)),
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white54, fontSize: 9)),
        ])),
      ]),
    );
  }
}
