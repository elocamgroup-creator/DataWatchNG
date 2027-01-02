import 'dart:async';
import 'dart:convert';
import 'monetization.dart';
import 'package:material_ui/material_ui.dart';
import 'brand_splash_screen.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const DataWatchApp());
  // Keep optional advertising/consent SDK startup out of the critical launch path.
  // Ads are disabled by default; when explicitly enabled, initialize after the first frame.
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (DataWatchMonetization.enabled) {
      DataWatchMonetization.initialize();
    }
  });
}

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
      home: BrandSplashScreen(homeBuilder: (_) => const AgreementGate()),
    );
  }
}


/// Requires the current licence and privacy notice to be accepted before app use.
class AgreementGate extends StatefulWidget {
  const AgreementGate({super.key});

  @override
  State<AgreementGate> createState() => _AgreementGateState();
}

class _AgreementGateState extends State<AgreementGate> {
  static const String _agreementVersion = '1.1';
  static const String _acceptedVersionKey = 'accepted_licence_version';
  bool _loading = true;
  bool _accepted = false;
  bool _confirmed = false;

  @override
  void initState() {
    super.initState();
    _checkAcceptance();
  }

  Future<void> _checkAcceptance() async {
    final prefs = await SharedPreferences.getInstance();
    final accepted = prefs.getString(_acceptedVersionKey) == _agreementVersion;
    if (!mounted) return;
    setState(() {
      _accepted = accepted;
      _loading = false;
    });
  }

  Future<void> _accept() async {
    if (!_confirmed) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_acceptedVersionKey, _agreementVersion);
    if (!mounted) return;
    setState(() => _accepted = true);
  }

  Future<void> _decline() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_acceptedVersionKey);
    if (!mounted) return;
    await SystemNavigator.pop();
  }

  Widget _agreementSection(String heading, String body) => Padding(
        padding: const EdgeInsets.only(bottom: 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(heading,
                style: const TextStyle(
                    color: Color(0xFF16C7B5),
                    fontWeight: FontWeight.bold,
                    fontSize: 16)),
            const SizedBox(height: 7),
            Text(body,
                style: const TextStyle(
                    color: Colors.white70, height: 1.45, fontSize: 13)),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        backgroundColor: Color(0xFF0B1220),
        body: Center(
            child: CircularProgressIndicator(color: Color(0xFF16C7B5))),
      );
    }
    if (_accepted) return const HomeScreen();

    return Scaffold(
      backgroundColor: const Color(0xFF0B1220),
      appBar: AppBar(
        automaticallyImplyLeading: false,
        backgroundColor: const Color(0xFF0B1220),
        title: const Text('DataWatchNG Agreements'),
      ),
      body: SafeArea(
        child: Column(
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(18, 8, 18, 12),
              child: Text(
                'Please read these terms before using DataWatchNG.',
                style: TextStyle(color: Colors.white, fontSize: 14),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _agreementSection(
                      '1. END USER LICENCE AGREEMENT',
                      'DataWatchNG is provided by ELoCAM as a tool for monitoring and managing supported device, mobile-network and usage information. ELoCAM grants you a limited, personal, non-exclusive, non-transferable licence to install and use the app for lawful purposes. You must not reverse engineer, redistribute, misuse, or attempt to interfere with the app or another person’s device or network.',
                    ),
                    _agreementSection(
                      '2. ACCURACY AND SERVICE LIMITATIONS',
                      'Usage totals, speed, estimated costs, call events and network balances depend on Android, your device, SIM configuration and your mobile operator. Some readings may be delayed, unavailable or estimates. Automatic airtime and data checks may send USSD requests to your operator and may not work on every SIM or plan. Always confirm balances, charges and call records with your operator. DataWatchNG is not a billing system and does not guarantee that estimates match your operator’s records.',
                    ),
                    _agreementSection(
                      '3. DEVICE PERMISSIONS AND FEATURES',
                      'Depending on the features you choose, Android may ask for permission to access phone state, SIM/network information, app-usage statistics, make USSD/call requests, show notifications or establish the local VPN used by Network Guardian. You can refuse optional permissions, but the related feature may not work. Network Guardian routes selected app traffic through an on-device VPN to block that traffic. Android permits only one active VPN connection at a time.',
                    ),
                    _agreementSection(
                      '4. PRIVACY AND DATA USE NOTICE',
                      'The current core version does not require an account. App settings, monitoring baselines and locally generated reports are stored on your device. The app reads relevant device/network counters and, when you enable the related features and grant permission, app-usage and phone-state information. Automatic balance checks send the selected USSD request to your mobile operator. Your operator may process that request under its own terms. Protect your device because anyone with access to it may be able to view locally stored app information.',
                    ),
                    _agreementSection(
                      '5. YOUR RESPONSIBILITIES',
                      'Use the app only on a device you own or are authorised to manage. Obtain any consent required before monitoring another person’s device or usage. Do not use the app to violate privacy, law, network rules or another person’s rights. You are responsible for reviewing Android permission prompts and deciding whether to enable each feature.',
                    ),
                    _agreementSection(
                      '6. AVAILABILITY, LIABILITY AND CHANGES',
                      'The app is provided on an “as available” basis. To the extent permitted by applicable law, ELoCAM is not responsible for losses caused by inaccurate operator data, unavailable services, device restrictions, interrupted monitoring or reliance on estimates. Nothing in these terms excludes rights or liabilities that cannot lawfully be excluded. ELoCAM may update the app or these terms; a materially revised agreement will be presented for acceptance before further use.',
                    ),
                    _agreementSection(
                      '7. CONTACT',
                      'For questions about these terms or DataWatchNG, contact ELoCAM at elocamgroup@gmail.com.',
                    ),
                    _agreementSection(
                      '8. ADVERTISING AND OPTIONAL PURCHASES',
                      'DataWatchNG may display banner, full-screen and optional rewarded advertisements supplied by Google Mobile Ads, and clearly labelled sponsored business placements. The advertising provider may process device identifiers, IP address, approximate location, app interactions and diagnostics to deliver, measure and prevent invalid advertising. Advertising is configured to remain inactive until ELoCAM supplies valid production account identifiers and enables it. An optional one-time Remove Ads purchase may be offered through Google Play. Purchases are processed by Google Play and are only recognised after secure verification. You can continue using the core app without making a purchase. Advertising and purchase availability may vary by region and device.',
                    ),
                    const SizedBox(height: 8),
                  ],
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
              decoration: const BoxDecoration(
                color: Color(0xFF151F30),
                border: Border(top: BorderSide(color: Color(0xFF26364A))),
              ),
              child: Column(
                children: [
                  CheckboxListTile(
                    value: _confirmed,
                    onChanged: (value) =>
                        setState(() => _confirmed = value ?? false),
                    activeColor: const Color(0xFF16C7B5),
                    checkColor: Colors.black,
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    title: const Text(
                      'I have read and agree to the Licence Agreement and Privacy & Data Use Notice.',
                      style: TextStyle(color: Colors.white, fontSize: 12),
                    ),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _decline,
                          child: const Text('Decline'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ElevatedButton(
                          onPressed: _confirmed ? _accept : null,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF16C7B5),
                            foregroundColor: Colors.black,
                          ),
                          child: const Text('Accept & Continue'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Agreement version 1.0 • powered by ELoCAM',
                    style: TextStyle(color: Colors.white38, fontSize: 10),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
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
  int backgroundBaselineRx = 0;
  int backgroundBaselineTx = 0;
  int smartAlertsBaselineRx = 0;
  int smartAlertsBaselineTx = 0;
  String balanceMode = 'Manual';
  String airtimeBalanceDisplay = 'Not checked';
  String dataBalanceDisplay = 'Not checked';
  bool balanceLoading = false;
  List<Map<String, dynamic>> appUsage = [];
  bool appUsageLoading = false;
  String? appUsageError;
  int appUsagePeriodDays = 30;
  bool monitoring = true;
  bool guardianActive = false;
  bool guardianBusy = false;
  Set<String> blockedPackages = {};
  bool bundleConfigured = false;
  double alertThreshold = 80;
  String bundleSizeUnit = 'MB';
  DateTime? _lastTrafficSampleAt;
  DateTime? appUsageUpdatedAt;
  bool reportsLoaded = false;
  String reportPeriod = 'Today';
  DateTime? customReportStart;
  DateTime? customReportEnd;
  List<Map<String, dynamic>> reportAppUsage = [];
  bool reportAppUsageLoading = false;
  String? reportAppUsageError;

  Timer? _timer;
  Timer? _maintenanceTimer;
  bool _trafficSampleInFlight = false;
  bool _networkRefreshInFlight = false;
  bool _phonePermissionRequested = false;
  StreamSubscription<dynamic>? _callSubscription;
  Timer? _callTimer;

  String network = 'Unknown';
  String dataSim = 'Unknown';
  String signalStatus = 'Unavailable';
  int simCount = 0;
  String callStatus = 'Waiting for phone permission';
  int callSecs = 0;
  bool callActive = false;
  String _activeCallType = 'outgoing';

  DateTime? _callStartTime;
  DateTime? _ringingAt;
  bool _callWasRinging = false;
  List<Map<String, dynamic>> dataReports = [];
  List<Map<String, dynamic>> callReports = [];
  List<Map<String, dynamic>> appUsageReports = [];

  double bundlePrice = 0;
  double bundleSizeMB = 2048;
  double voicePerSecond = 0;
  double paygDataRatePerMB = 0;
  double startingAirtimeBalance = 0;
  bool airtimeBalanceConfigured = false;
  DateTime? airtimeBalanceSetAt;
  double? _callRateAtStart;

  final airtimeController = TextEditingController();
  final dataBalanceController = TextEditingController();
  final calcMb = TextEditingController(text: '1');
  final calcSec = TextEditingController(text: '4');
  final priceController = TextEditingController();
  final sizeController = TextEditingController();
  final voiceController = TextEditingController();
  final paygDataRateController = TextEditingController();
  final appSearchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initialize();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _tab == 2) {
      _checkUsageAccessAndRefresh();
    }
  }

  Future<void> _checkUsageAccessAndRefresh() async {
    try {
      final granted = await platform.invokeMethod<bool>('hasUsageAccess') ?? false;
      if (!mounted) return;
      if (granted) {
        await _loadPerAppUsage();
      } else {
        setState(() {
          appUsageError = 'USAGE_ACCESS_REQUIRED';
          appUsageLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => appUsageError = 'USAGE_ACCESS_REQUIRED');
    }
  }

  Future<void> _initialize() async {
    await _loadSettings();
    await _loadReports();
    if (!mounted) return;
    _startMonitoring();
    if (monitoring) {
      _listenForCalls();
      // Ask for call-state and call-history access as soon as monitoring starts.
      // Android still requires the user to approve its system permission prompt.
      await platform.invokeMethod('requestPhonePermission').catchError((_) => false);
      // Connection alerts are posted by the existing foreground monitoring service.
      await platform.invokeMethod('requestNotificationPermission').catchError((_) => false);
    }
    _refreshNetwork();
    _loadBackgroundUsage();
    _loadBlockedApps();
    if (balanceMode == 'Automatic') _refreshBalances();
  }

  Future<void> _loadSettings() async {
    final p = await SharedPreferences.getInstance();
    if (!mounted) return;

    setState(() {
      bundlePrice = p.getDouble('price') ?? 0;
      bundleSizeMB = p.getDouble('size') ?? 2048;
      voicePerSecond = p.getDouble('voice_per_second') ?? 0;
      paygDataRatePerMB = p.getDouble('payg_data_rate_per_mb') ?? 0;
      startingAirtimeBalance = p.getDouble('airtime_balance') ?? 0;
      airtimeBalanceConfigured = p.containsKey('airtime_balance');
      final balanceSetMs = p.getInt('airtime_balance_set_at');
      airtimeBalanceSetAt = balanceSetMs == null ? null : DateTime.fromMillisecondsSinceEpoch(balanceSetMs);
      monitoring = p.getBool('monitoring_enabled') ?? true;
      bundleConfigured = p.containsKey('size') &&
          (p.getDouble('size') ?? 0) > 0;
      alertThreshold = p.getDouble('alert_threshold') ?? 80;
      bundleSizeUnit = p.getString('bundle_size_unit') ?? 'MB';

      priceController.text = bundlePrice.toStringAsFixed(2);
      final displaySize = bundleSizeUnit == 'GB' ? bundleSizeMB / 1024 : bundleSizeMB;
      sizeController.text = displaySize.toStringAsFixed(2);
      voiceController.text = (voicePerSecond * 100).toStringAsFixed(2);
      paygDataRateController.text = paygDataRatePerMB > 0 ? paygDataRatePerMB.toStringAsFixed(2) : '';
      airtimeBalanceDisplay = p.getString('automatic_airtime_display') ?? 'Not checked';
      dataBalanceDisplay = p.getString('automatic_data_display') ?? 'Not checked';
      final automaticAirtime = p.getDouble('automatic_airtime_naira');
      if (automaticAirtime != null) { startingAirtimeBalance = automaticAirtime; airtimeBalanceConfigured = true; }
      airtimeController.text = airtimeBalanceConfigured ? startingAirtimeBalance.toStringAsFixed(2) : '';
      balanceMode = p.getString('balance_mode') ?? 'Manual';
      final savedDataMb = p.getDouble('manual_data_balance_mb') ?? 0;
      final automaticDataMb = p.getDouble('automatic_data_balance_mb');
      dataBalanceController.text = (balanceMode == 'Automatic' && automaticDataMb != null ? automaticDataMb : savedDataMb).toStringAsFixed(2);
    });
    await _setBackgroundService(monitoring);
  }

  Future<void> _saveSettings() async {
    bundlePrice = double.tryParse(priceController.text) ?? 0;
    final enteredSize = double.tryParse(sizeController.text) ?? 0;
    bundleSizeMB = bundleSizeUnit == 'GB' ? enteredSize * 1024 : enteredSize;
    // Settings is entered in kobo/second; call-cost calculations use naira/second.
    voicePerSecond = (double.tryParse(voiceController.text) ?? 0) / 100;
    paygDataRatePerMB = double.tryParse(paygDataRateController.text) ?? 0;
    final enteredAirtime = double.tryParse(airtimeController.text.trim());
    final updateAirtimeBaseline = enteredAirtime != null &&
        (!airtimeBalanceConfigured || enteredAirtime != startingAirtimeBalance);
    if (updateAirtimeBaseline) {
      startingAirtimeBalance = enteredAirtime;
      airtimeBalanceConfigured = true;
      airtimeBalanceSetAt = DateTime.now();
    }

    if (bundleSizeMB <= 0) bundleSizeMB = 2048;

    final p = await SharedPreferences.getInstance();
    await p.setDouble('price', bundlePrice);
    await p.setDouble('size', bundleSizeMB);
    await p.setString('bundle_size_unit', bundleSizeUnit);
    await p.setDouble('voice_per_second', voicePerSecond);
    await p.setDouble('payg_data_rate_per_mb', paygDataRatePerMB);
    await p.setString('balance_mode', balanceMode);
    await p.setDouble('manual_data_balance_mb', double.tryParse(dataBalanceController.text) ?? 0);
    if (updateAirtimeBaseline) {
      await p.setDouble('airtime_balance', startingAirtimeBalance);
      await p.setInt('airtime_balance_set_at', airtimeBalanceSetAt!.millisecondsSinceEpoch);
    }
    bundleConfigured = bundleSizeMB > 0;

    if (mounted) {
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Settings saved')),
      );
    }
  }

  Future<void> _refreshGuardianStatus() async {
    try {
      final active = await platform.invokeMethod<bool>('isGuardianActive') ?? false;
      if (mounted && active != guardianActive) {
        setState(() => guardianActive = active);
      }
    } catch (_) {}
  }

  Future<void> _loadBlockedApps() async {
    try {
      final result = await platform.invokeMethod<List<dynamic>>('getBlockedApps');
      if (mounted && result != null) {
        setState(() => blockedPackages = result.map((e) => e.toString()).toSet());
      }
    } catch (_) {}
  }

  Future<void> _applyBlockedApps(Set<String> packages) async {
    if (guardianBusy) return;
    setState(() => guardianBusy = true);
    try {
      final response = await platform.invokeMethod<String>(
        'setBlockedApps',
        {'packages': packages.toList()},
      );
      if (response == 'starting' || response == 'started') {
        for (var attempt = 0; attempt < 12; attempt++) {
          await Future.delayed(const Duration(milliseconds: 250));
          await _refreshGuardianStatus();
          if (guardianActive) break;
        }
        if (mounted && !guardianActive) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Network Guardian could not establish the VPN. Check that no other VPN is active.')),
          );
        }
      } else if (response == 'stopped') {
        for (var attempt = 0; attempt < 8; attempt++) {
          await Future.delayed(const Duration(milliseconds: 200));
          await _refreshGuardianStatus();
          if (!guardianActive) break;
        }
      } else {
        await _refreshGuardianStatus();
      }
      if (mounted && response == 'permission_required') {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Approve Android VPN permission to block the selected app.'),
            duration: Duration(seconds: 5),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Unable to update app blocking.')),
        );
      }
    } finally {
      if (mounted) setState(() => guardianBusy = false);
    }
  }

  Future<void> _toggleAppBlock(String packageName) async {
    if (packageName.isEmpty || guardianBusy) return;
    final updated = Set<String>.from(blockedPackages);
    if (updated.contains(packageName)) {
      updated.remove(packageName);
    } else {
      updated.add(packageName);
    }
    setState(() => blockedPackages = updated);
    await _applyBlockedApps(updated);
  }

  Future<void> _toggleGuardian() async {
    if (guardianBusy) return;
    if (guardianActive) {
      setState(() => guardianBusy = true);
      try {
        await platform.invokeMethod('stopGuardian');
        await Future.delayed(const Duration(milliseconds: 500));
        if (mounted) setState(() => guardianActive = false);
        await _refreshGuardianStatus();
      } catch (_) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not stop Network Guardian. Try again.')),
        );
      } finally {
        if (mounted) setState(() => guardianBusy = false);
      }
      return;
    }
    if (blockedPackages.isNotEmpty) {
      await _applyBlockedApps(Set<String>.from(blockedPackages));
      return;
    }
    setState(() => _tab = 2);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Select an app in Apps, then tap Block this app.')),
    );
  }

  Future<void> _saveAlertThreshold(double value) async {
    setState(() => alertThreshold = value);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('alert_threshold', value);
  }

  Future<void> _refreshNetwork() async {
    if (_networkRefreshInFlight) return;
    _networkRefreshInFlight = true;
    try {
      final result =
          await platform.invokeMethod<Map<dynamic, dynamic>>('getNetworkInfo');
      if (!mounted || result == null) return;
      final detected = result['operator']?.toString().trim();
      final nextNetwork = (detected == null || detected.isEmpty) ? 'Unknown' : detected;
      final nextSim = result['dataSim']?.toString() ?? 'Unknown';
      final nextSignal = result['signal']?.toString() ?? 'Unavailable';
      final nextCount = (result['simCount'] as num?)?.toInt() ?? 0;
      if (network != nextNetwork || dataSim != nextSim ||
          signalStatus != nextSignal || simCount != nextCount) {
        setState(() {
          network = nextNetwork;
          dataSim = nextSim;
          signalStatus = nextSignal;
          simCount = nextCount;
        });
      }
      if (result['permissionRequired'] == true && !_phonePermissionRequested) {
        _phonePermissionRequested = true;
        await platform.invokeMethod('requestPhonePermission');
      }
    } catch (_) {
      if (mounted && network != 'Unavailable') {
        setState(() => network = 'Unavailable');
      }
    } finally {
      _networkRefreshInFlight = false;
    }
  }

  Future<void> _setBackgroundService(bool enabled) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool('monitoring_enabled', enabled);
    try {
      await platform.invokeMethod(
        enabled ? "startForegroundService" : "stopForegroundService",
      );
      if (enabled) {
        // The master monitoring switch also owns call monitoring. Reattach the
        // event stream and re-request Android permissions when monitoring resumes.
        _listenForCalls();
        await platform.invokeMethod('requestPhonePermission');
      } else {
        await _callSubscription?.cancel();
        _callSubscription = null;
        await platform.invokeMethod('stopCallMonitoring');
        _callTimer?.cancel();
        if (mounted) setState(() {
          callActive = false;
          callSecs = 0;
          _callStartTime = null;
          _callRateAtStart = null;
          _callWasRinging = false;
          _ringingAt = null;
          callStatus = 'Call monitoring paused';
        });
      }
      if (enabled) {
        // Reset mobile-byte counters to this app/monitoring start.
        await Future.delayed(const Duration(milliseconds: 400));
        await platform.invokeMethod<bool>("resetBackgroundMonitoringSession");
        await _loadBackgroundUsage();
      }
    } catch (_) {}
  }

  void _startMonitoring() {
    _timer?.cancel();
    _maintenanceTimer?.cancel();

    // Traffic sampling is deliberately serial: a slow Android response must
    // never create a queue of overlapping platform-channel requests.
    // All aggregate mobile-data figures use the foreground service's single
    // persisted TrafficStats counter source. The UI never samples a second
    // independent counter for totals or speed.
    _timer = Timer.periodic(const Duration(seconds: 2), (_) async {
      if (!monitoring || _trafficSampleInFlight) return;
      _trafficSampleInFlight = true;
      try {
        final sample = await platform.invokeMapMethod<dynamic, dynamic>(
          'getBackgroundUsage',
        );
        final rx = (sample?['rxBytes'] as num?)?.toInt();
        final tx = (sample?['txBytes'] as num?)?.toInt();
        final sampleTime = (sample?['lastSampleTime'] as num?)?.toInt() ?? 0;
        final sessionDuration = (sample?['sessionDurationSeconds'] as num?)?.toInt() ?? 0;
        if (rx == null || tx == null || rx < 0 || tx < 0 || sampleTime <= 0) {
          if (mounted) {
            setState(() {
              trafficAvailable = false;
              downloadMBs = 0;
              uploadMBs = 0;
            });
          }
          _lastRx = null;
          _lastTx = null;
          _lastTrafficSampleAt = null;
          return;
        }

        final sampledAt = DateTime.fromMillisecondsSinceEpoch(sampleTime);
        if (_lastRx != null && _lastTx != null && _lastTrafficSampleAt != null) {
          final intervalSeconds =
              sampledAt.difference(_lastTrafficSampleAt!).inMicroseconds / 1000000;
          if (intervalSeconds > 0) {
            final rxDiff = rx >= _lastRx! ? rx - _lastRx! : 0;
            final txDiff = tx >= _lastTx! ? tx - _lastTx! : 0;
            if (mounted) {
              setState(() {
                downloadMBs = (rxDiff / (1024 * 1024)) / intervalSeconds;
                uploadMBs = (txDiff / (1024 * 1024)) / intervalSeconds;
                totalMB = (rx + tx) / (1024 * 1024);
                elapsedSec = sessionDuration;
                trafficAvailable = true;
              });
            }
          }
        } else if (mounted) {
          setState(() {
            downloadMBs = 0;
            uploadMBs = 0;
            totalMB = (rx + tx) / (1024 * 1024);
            elapsedSec = sessionDuration;
            trafficAvailable = true;
          });
        }

        _lastRx = rx;
        _lastTx = tx;
        _lastTrafficSampleAt = sampledAt;
        backgroundUsage = Map<String, dynamic>.from(sample!);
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
        _lastTrafficSampleAt = null;
      } finally {
        _trafficSampleInFlight = false;
      }
    });

    // Expensive maintenance reads are kept off the live speed sampling loop.
    _maintenanceTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (!mounted) return;
      _loadBackgroundUsage();
      _refreshGuardianStatus();
      _refreshNetwork();
    });
  }

  void _listenForCalls() {
    if (!monitoring) return;
    _callSubscription?.cancel();
    _callSubscription = callChannel.receiveBroadcastStream().listen((event) {
      if (!mounted || event is! Map) return;
      final state = event['state']?.toString() ?? 'UNAVAILABLE';

      if (state == 'PERMISSION_REQUIRED' || state == 'UNAVAILABLE') {
        setState(() => callStatus = state == 'PERMISSION_REQUIRED'
            ? 'Phone permission required'
            : 'Call monitoring unavailable');
        return;
      }

      if (state == 'RINGING') {
        setState(() {
          _callWasRinging = true;
          _ringingAt = DateTime.now();
          callStatus = 'Incoming call ringing';
        });
      } else if (state == 'OFFHOOK') {
        if (!callActive) {
          final incoming = _callWasRinging;
          setState(() {
            _activeCallType = incoming ? 'incoming' : 'outgoing';
            callSecs = 0;
            _callStartTime = DateTime.now();
            _callRateAtStart = incoming || voicePerSecond <= 0 ? null : voicePerSecond;
            callActive = true;
            callStatus = incoming ? 'Incoming call active' : 'Outgoing call active';
            _startCallTimer();
          });
        }
      } else if (state == 'IDLE') {
        if (callActive) {
          final type = _activeCallType;
          final start = _callStartTime;
          final fallbackDuration = callSecs;
          _callTimer?.cancel();
          if (type == 'outgoing') {
            _finishOutgoingCall(start, fallbackDuration);
          } else {
            _recordCallReport(callType: 'incoming', startAt: start,
              durationSecs: fallbackDuration);
          }
        } else if (_callWasRinging) {
          _recordCallReport(callType: 'missed', startAt: _ringingAt, durationSecs: 0);
        }
        setState(() {
          callActive = false;
          _callTimer?.cancel();
          _callStartTime = null;
          _callRateAtStart = null;
          _ringingAt = null;
          _callWasRinging = false;
          callStatus = 'No active call';
        });
      }
    }, onError: (_) {
      if (mounted) setState(() => callStatus = 'Call monitoring unavailable');
    });
    platform.invokeMethod('requestPhonePermission').catchError((_) => false);
  }

  Future<void> _finishOutgoingCall(DateTime? startedAt, int fallbackDuration) async {
    if (startedAt == null) return;
    int duration = fallbackDuration;
    try {
      // Android's call log is the authoritative duration (connected seconds),
      // unlike OFFHOOK-to-IDLE which can include unanswered ringing time.
      await Future.delayed(const Duration(milliseconds: 700));
      final details = await platform.invokeMapMethod<dynamic, dynamic>(
        'getLatestOutgoingCall',
        {'after': startedAt.millisecondsSinceEpoch - 5000},
      );
      final logged = (details?['durationSecs'] as num?)?.toInt();
      if (logged != null && logged >= 0) duration = logged;
    } catch (_) {
      // Keep the locally measured duration if call-log permission is unavailable.
    }
    await _recordCallReport(callType: 'outgoing', startAt: startedAt,
      durationSecs: duration);
  }

  Future<void> _recordCallReport({
    required String callType,
    DateTime? startAt,
    int? durationSecs,
  }) async {
    final start = startAt ?? _callStartTime;
    if (start == null) return;
    final end = DateTime.now();
    final duration = durationSecs ?? (callActive ? callSecs : null);
    final rate = _callRateAtStart ?? voicePerSecond;
    callReports.insert(0, {
      'startAt': start.toIso8601String(),
      'endAt': end.toIso8601String(),
      'callType': callType,
      'durationSecs': duration,
      'durationVerified': duration != null,
      'costNGN': callType == 'outgoing' && duration != null &&
              duration > 0 && rate > 0 ? duration * rate : null,
    });
    if (callReports.length > 500) callReports.removeLast();
    await _saveReports();
  }

  void _startCallTimer() {
    _callTimer?.cancel();
    _callTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && callActive) {
        callSecs++;
        // Avoid rebuilding the entire app every second when the Call tab is hidden.
        if (_tab == 3) setState(() {});
      }
    });
  }

  double get costPerMB => bundleSizeMB > 0 ? bundlePrice / bundleSizeMB : 0;

  double get currentSpeed => downloadMBs + uploadMBs;

  double get secPerMB => currentSpeed > 0 ? 1 / currentSpeed : 0;

  String _formatRate(double mbPerSecond) {
    if (mbPerSecond >= 1) return '${mbPerSecond.toStringAsFixed(2)} MB/s';
    final kbPerSecond = mbPerSecond * 1024;
    if (kbPerSecond >= 1) return '${kbPerSecond.toStringAsFixed(1)} KB/s';
    final bytesPerSecond = mbPerSecond * 1024 * 1024;
    return '${bytesPerSecond.toStringAsFixed(0)} B/s';
  }

  String _formatCallDataRate(double mbPerSecond) =>
      '${(mbPerSecond * 1024).toStringAsFixed(1)} KB/s';

  Future<void> _resetSession() async {
    setState(() {
      totalMB = 0;
      elapsedSec = 0;
      downloadMBs = 0;
      uploadMBs = 0;
      _lastRx = null;
      _lastTx = null;
      _lastTrafficSampleAt = null;
    });
    try {
      final reset = await platform.invokeMethod<bool>('resetBackgroundMonitoringSession') ?? false;
      if (reset) await _loadBackgroundUsage();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not reset the monitoring counters.')),
        );
      }
    }
  }

  double get costPerSec => currentSpeed * costPerMB;

  double get totalCost => totalMB * costPerMB;

  double get _activeCallCost {
    final baseline = airtimeBalanceSetAt;
    final startedAt = _callStartTime;
    if (!callActive || _activeCallType != 'outgoing' ||
        baseline == null || startedAt == null ||
        startedAt.isBefore(baseline)) return 0;
    final rate = _callRateAtStart ?? voicePerSecond;
    return rate > 0 ? callSecs * rate : 0;
  }

  double get _recordedCallCostSinceBalance {
    final baseline = airtimeBalanceSetAt;
    if (baseline == null) return 0;
    return callReports.fold<double>(0, (sum, report) {
      final start = DateTime.tryParse(report['startAt']?.toString() ?? '');
      final cost = report['costNGN'] as num?;
      return report['callType'] == 'outgoing' &&
          start != null && !start.isBefore(baseline) && cost != null
          ? sum + cost.toDouble()
          : sum;
    });
  }

  double get _airtimeUsedSinceBalance =>
      _recordedCallCostSinceBalance + _activeCallCost;

  double get _estimatedAirtimeRemaining =>
      (startingAirtimeBalance - _airtimeUsedSinceBalance)
          .clamp(0.0, double.infinity)
          .toDouble();

  String _duration(int seconds) {
    final h = (seconds ~/ 3600).toString().padLeft(2, '0');
    final m = ((seconds ~/ 60) % 60).toString().padLeft(2, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  String _dayKey(DateTime value) =>
      '${value.year}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';

  List<Map<String, dynamic>> _aggregateDataReports(
      List<Map<String, dynamic>> source) {
    final grouped = <String, Map<String, dynamic>>{};
    for (final report in source) {
      final start = DateTime.tryParse(report['startAt']?.toString() ?? '');
      if (start == null) continue;
      final key = report['periodKey']?.toString() ?? _dayKey(start);
      final end = DateTime.tryParse(report['endAt']?.toString() ?? '') ?? start;
      final duration = (report['durationSecs'] as num?)?.toInt() ?? 0;
      final amount = (report['dataMB'] as num?)?.toDouble() ?? 0;
      final cost = report['costNGN'] as num?;
      final row = grouped.putIfAbsent(key, () => {
        'periodKey': key,
        'startAt': start.toIso8601String(),
        'endAt': end.toIso8601String(),
        'durationSecs': 0,
        'dataMB': 0.0,
        'costNGN': 0.0,
        'costComplete': true,
        'source': report['source']?.toString() ?? 'background',
      });
      final currentStart = DateTime.tryParse(row['startAt']?.toString() ?? '') ?? start;
      final currentEnd = DateTime.tryParse(row['endAt']?.toString() ?? '') ?? end;
      if (start.isBefore(currentStart)) row['startAt'] = start.toIso8601String();
      if (end.isAfter(currentEnd)) row['endAt'] = end.toIso8601String();
      row['durationSecs'] = (row['durationSecs'] as int) + duration;
      row['dataMB'] = (row['dataMB'] as double) + amount;
      if (cost == null) {
        row['costComplete'] = false;
      } else {
        row['costNGN'] = (row['costNGN'] as double) + cost.toDouble();
      }
      if (row['source'] != report['source']) row['source'] = 'mixed';
    }

    final result = grouped.values.map((row) {
      final copy = Map<String, dynamic>.from(row);
      final complete = copy.remove('costComplete') == true;
      if (!complete) copy['costNGN'] = null;
      return copy;
    }).toList()
      ..sort((a, b) => (b['periodKey'] as String).compareTo(a['periodKey'] as String));
    return result;
  }

  Future<void> _loadReports() async {
    final p = await SharedPreferences.getInstance();
    if (!mounted) return;
    final loadedData = (p.getStringList('data_reports') ?? [])
        .map((e) => Map<String, dynamic>.from(jsonDecode(e) as Map))
        .toList();
    final aggregatedData = _aggregateDataReports(loadedData);
    final loadedCalls = (p.getStringList('call_reports') ?? [])
        .map((e) => Map<String, dynamic>.from(jsonDecode(e) as Map))
        .toList();
    final loadedAppUsage = (p.getStringList('app_usage_reports') ?? [])
        .map((e) => Map<String, dynamic>.from(jsonDecode(e) as Map))
        .toList();
    setState(() {
      dataReports = aggregatedData;
      callReports = loadedCalls;
      appUsageReports = loadedAppUsage;
      reportsLoaded = true;
    });
    if (loadedData.length != aggregatedData.length ||
        loadedData.any((row) => !row.containsKey('periodKey'))) {
      await p.setStringList(
        'data_reports',
        aggregatedData.map((e) => jsonEncode(e)).toList(),
      );
    }
  }

  Future<void> _saveReports() async {
    final p = await SharedPreferences.getInstance();
    await p.setStringList(
        'data_reports', dataReports.map((e) => jsonEncode(e)).toList());
    await p.setStringList(
        'call_reports', callReports.map((e) => jsonEncode(e)).toList());
    await p.setStringList(
        'app_usage_reports', appUsageReports.map((e) => jsonEncode(e)).toList());
  }

  Future<void> _saveAppUsageSnapshot() async {
    if (appUsageError != null || appUsage.isEmpty) return;
    final now = DateTime.now();
    final key = _dayKey(now);
    final ranked = appUsage.map((app) {
      final rx = (app['rxBytes'] as num?)?.toInt() ?? 0;
      final tx = (app['txBytes'] as num?)?.toInt() ?? 0;
      return <String, dynamic>{
        'appName': app['appName']?.toString() ?? app['packageName']?.toString() ?? 'Unknown app',
        'packageName': app['packageName']?.toString() ?? '',
        'totalBytes': rx + tx,
        'rxBytes': rx,
        'txBytes': tx,
      };
    }).where((app) => (app['totalBytes'] as int) > 0).toList()
      ..sort((a, b) => (b['totalBytes'] as int).compareTo(a['totalBytes'] as int));
    final snapshot = <String, dynamic>{
      'periodKey': key,
      'capturedAt': now.toIso8601String(),
      'periodDays': appUsagePeriodDays,
      'apps': ranked,
    };
    final index = appUsageReports.indexWhere((r) => r['periodKey'] == key);
    if (index >= 0) {
      appUsageReports[index] = snapshot;
    } else {
      appUsageReports.insert(0, snapshot);
    }
    if (appUsageReports.length > 365) appUsageReports.removeLast();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      'app_usage_reports', appUsageReports.map((e) => jsonEncode(e)).toList());
  }

  String _stamp(DateTime value) => value.toLocal().toString().substring(0, 19);

  @override
  void dispose() {
    _timer?.cancel();
    _maintenanceTimer?.cancel();
    _callTimer?.cancel();
    _callSubscription?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    appSearchController.dispose();
    calcMb.dispose();
    calcSec.dispose();
    priceController.dispose();
    sizeController.dispose();
    voiceController.dispose();
    paygDataRateController.dispose();
    airtimeController.dispose();
    dataBalanceController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tabs = [
      'Dashboard',
      'Live',
      'Apps',
      'Call',
      'Smart Alerts',
      'Network Guardian',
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
                  onSelected: (_) {
                    if (_tab == i) return;
                    setState(() => _tab = i);
                    if (i == 2) _loadPerAppUsage();
                    if (i == 6) _loadReportAppUsage();
                    DataWatchMonetization.maybeShowInterstitial();
                  },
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
          const DataWatchBanner(),
        ],
      ),
    );
  }

  Widget _buildTab() {
    if (_tab == 0) return _dashboard();
    if (_tab == 1) return _live();
    if (_tab == 2) return _apps();
    if (_tab == 3) return _call();
    if (_tab == 4) return _smartAlerts();
    if (_tab == 5) return _guardian();
    if (_tab == 6) return _reports();
    if (_tab == 7) return _calculator();
    if (_tab == 8) return _settings();
    return _dashboard();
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

  Widget _dashboard() => Column(children: [
    Container(margin: const EdgeInsets.all(12), padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(0xFF123B50), Color(0xFF17213A)], begin: Alignment.topLeft, end: Alignment.bottomRight), borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xFF287D83))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [const Icon(Icons.cell_tower_rounded, color: Color(0xFF55E0D0)), const SizedBox(width: 8), const Text('NETWORK OVERVIEW', style: TextStyle(color: Color(0xFF9EDBD7), fontSize: 11, fontWeight: FontWeight.bold, letterSpacing: 1)), const Spacer(), Text(network, style: const TextStyle(color: Color(0xFF65E6D7), fontWeight: FontWeight.bold))]),
        const SizedBox(height: 10), Text(dataSim, style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
        Text('Signal: $signalStatus  •  Active SIMs: $simCount', style: const TextStyle(color: Colors.white60, fontSize: 12)),
        const Divider(color: Color(0xFF365267), height: 24), const Text('CURRENT MOBILE SPEED', style: TextStyle(color: Colors.white54, fontSize: 10, letterSpacing: 1)),
        const SizedBox(height: 4), Text(trafficAvailable ? _formatRate(currentSpeed) : 'Waiting…', style: const TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.w800)),
        const Text('Combined download and upload', style: TextStyle(color: Colors.white60, fontSize: 11)),
      ])),
    Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Row(children: [
      Expanded(child: _dashboardMetric('DOWNLOAD', _formatRate(downloadMBs), Icons.south_west_rounded, const Color(0xFF55C8FF))), const SizedBox(width: 10),
      Expanded(child: _dashboardMetric('UPLOAD', _formatRate(uploadMBs), Icons.north_east_rounded, const Color(0xFFB69CFF))),
    ])),
    Padding(padding: const EdgeInsets.fromLTRB(12, 10, 12, 0), child: Row(children: [
      Expanded(child: _dashboardMetric('SESSION DATA', '${totalMB.toStringAsFixed(2)} MB', Icons.data_usage_rounded, const Color(0xFF55E0D0))), const SizedBox(width: 10),
      Expanded(child: _dashboardMetric('TIME PER MB', secPerMB > 0 ? '${secPerMB.toStringAsFixed(1)} sec' : '--', Icons.timer_outlined, const Color(0xFFFFC857))),
    ])),
    _card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('BUNDLE USAGE', style: TextStyle(color: Colors.white60, fontSize: 11, fontWeight: FontWeight.bold, letterSpacing: 1)), const SizedBox(height: 10),
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Text(bundleConfigured ? '${(totalMB / bundleSizeMB * 100).clamp(0, 100).toStringAsFixed(1)}% used' : 'Bundle not configured', style: const TextStyle(fontWeight: FontWeight.bold)),
        Text(bundleConfigured ? '${(bundleSizeMB / 1024).toStringAsFixed(1)} GB' : 'Settings', style: const TextStyle(color: Color(0xFF55E0D0), fontWeight: FontWeight.bold)),
      ]),
      const SizedBox(height: 8), ClipRRect(borderRadius: BorderRadius.circular(8), child: LinearProgressIndicator(minHeight: 9, value: bundleConfigured ? (totalMB / bundleSizeMB).clamp(0.0, 1.0).toDouble() : 0, backgroundColor: const Color(0xFF29384B), color: const Color(0xFF16C7B5))),
      const SizedBox(height: 10), Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        const Text('Estimated session cost', style: TextStyle(color: Colors.white60, fontSize: 12)),
        Text(bundlePrice > 0 && bundleConfigured ? '₦${totalCost.toStringAsFixed(2)}' : 'Set bundle in Settings', style: const TextStyle(color: Color(0xFFFFC857), fontWeight: FontWeight.bold)),
      ]),
      if (balanceMode == 'Automatic') ...[const Divider(height: 22), _row('Airtime balance', airtimeBalanceDisplay), _row('Data balance', dataBalanceDisplay), Align(alignment: Alignment.centerRight, child: TextButton.icon(onPressed: balanceLoading ? null : _refreshBalances, icon: const Icon(Icons.refresh, size: 16), label: const Text('Refresh balances')))],
    ])),
    _card(Column(children: [
      Row(children: [const Icon(Icons.monitor_heart_outlined, color: Color(0xFF55E0D0)), const SizedBox(width: 8), const Expanded(child: Text('Monitoring controls', style: TextStyle(fontWeight: FontWeight.bold))), Text(monitoring ? 'ACTIVE' : 'PAUSED', style: TextStyle(color: monitoring ? const Color(0xFF55E0D0) : Colors.orangeAccent, fontSize: 11, fontWeight: FontWeight.bold))]),
      const SizedBox(height: 10), OutlinedButton.icon(onPressed: _resetSession, icon: const Icon(Icons.refresh), label: const Text('Reset session'), style: OutlinedButton.styleFrom(minimumSize: const Size(double.infinity, 44), foregroundColor: const Color(0xFF65E6D7), side: const BorderSide(color: Color(0xFF287D83)))),
      const SizedBox(height: 8), ElevatedButton.icon(onPressed: () { setState(() { monitoring = !monitoring; _lastRx = null; _lastTx = null; downloadMBs = 0; uploadMBs = 0; }); _setBackgroundService(monitoring); }, icon: Icon(monitoring ? Icons.pause_rounded : Icons.play_arrow_rounded), label: Text(monitoring ? 'Pause monitoring' : 'Resume monitoring'), style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF16C7B5), foregroundColor: const Color(0xFF07131D), minimumSize: const Size(double.infinity, 48))),
    ])),
    const SponsoredBusinessFeed(),
  ]);

  Widget _dashboardMetric(String label, String value, IconData icon, Color accent) => Container(
    padding: const EdgeInsets.all(14), decoration: BoxDecoration(color: const Color(0xFF151F30), borderRadius: BorderRadius.circular(16), border: Border.all(color: accent.withValues(alpha: 0.28))),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [Icon(icon, color: accent, size: 17), const SizedBox(width: 6), Expanded(child: Text(label, style: const TextStyle(color: Colors.white54, fontSize: 9, fontWeight: FontWeight.bold, letterSpacing: 0.7), overflow: TextOverflow.ellipsis))]),
      const SizedBox(height: 8), Text(value, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold), maxLines: 1, overflow: TextOverflow.ellipsis),
    ]),
  );

  Widget _live() {
    Widget metric(String label, String value, IconData icon, Color accent) => Expanded(child: Container(
      padding: const EdgeInsets.all(13), decoration: BoxDecoration(color: const Color(0xFF111D2D), borderRadius: BorderRadius.circular(14), border: Border.all(color: accent.withValues(alpha: 0.25))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, color: accent, size: 19), const SizedBox(height: 8), Text(value, style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold), maxLines: 1, overflow: TextOverflow.ellipsis),
        const SizedBox(height: 3), Text(label, style: const TextStyle(color: Colors.white54, fontSize: 10)),
      ]),
    ));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(margin: const EdgeInsets.all(12), padding: const EdgeInsets.all(18), decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(0xFF123B50), Color(0xFF17213A)], begin: Alignment.topLeft, end: Alignment.bottomRight), borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xFF287D83))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [const Icon(Icons.speed_rounded, color: Color(0xFF55E0D0)), const SizedBox(width: 8), const Text('LIVE MONITOR', style: TextStyle(color: Color(0xFF9EDBD7), fontSize: 11, fontWeight: FontWeight.bold, letterSpacing: 1)), const Spacer(), Text(trafficAvailable ? 'LIVE' : 'WAITING', style: TextStyle(color: trafficAvailable ? const Color(0xFF65E6D7) : Colors.orangeAccent, fontSize: 10, fontWeight: FontWeight.bold))]),
          const SizedBox(height: 16), Text(trafficAvailable ? _formatRate(currentSpeed) : 'Waiting for traffic', style: const TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.w800)),
          const Text('Combined mobile data speed', style: TextStyle(color: Colors.white60, fontSize: 12)),
        ])),
      Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Row(children: [
        metric('DOWNLOAD', _formatRate(downloadMBs), Icons.south_west_rounded, const Color(0xFF55C8FF)), const SizedBox(width: 9),
        metric('UPLOAD', _formatRate(uploadMBs), Icons.north_east_rounded, const Color(0xFFB69CFF)),
      ])),
      _card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('SESSION SUMMARY', style: TextStyle(color: Colors.white60, fontSize: 11, fontWeight: FontWeight.bold, letterSpacing: 0.9)), const SizedBox(height: 8),
        _row('Data transferred', '${totalMB.toStringAsFixed(2)} MB'),
        _row('Estimated data cost', bundlePrice > 0 && bundleSizeMB > 0 ? '₦${totalCost.toStringAsFixed(2)}' : 'Not configured'),
        _row('Monitoring duration', _duration(elapsedSec)),
        _row('Time per MB', secPerMB > 0 ? '${secPerMB.toStringAsFixed(1)} seconds' : 'Waiting for data'),
      ])),
      Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 14), child: Text(trafficAvailable ? 'Based on Android mobile traffic counters.' : 'Mobile traffic counters are unavailable on this device.', style: const TextStyle(color: Colors.white38, fontSize: 11), textAlign: TextAlign.center)),
    ]);
  }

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
      final sessionStart = (result['sessionStartElapsed'] as num?)?.toInt() ?? 0;

      if (!reportsLoaded) await _loadReports();
      final prefs = await SharedPreferences.getInstance();
      final previousSession = prefs.getInt('background_session_start_elapsed') ?? -1;
      final newSession = sessionStart > 0 && sessionStart != previousSession;
      if (newSession) {
        // Discard saved totals from an earlier service run. Native counters are
        // now measured from the current foreground-monitoring session baseline.
        await prefs.setInt('background_session_start_elapsed', sessionStart);
        await prefs.setInt('background_display_base_rx', 0);
        await prefs.setInt('background_display_base_tx', 0);
        await prefs.setInt('smart_alerts_base_rx', 0);
        await prefs.setInt('smart_alerts_base_tx', 0);
        await prefs.setInt('reported_background_rx', rx);
        await prefs.setInt('reported_background_tx', tx);
        await prefs.setInt('reported_background_time', sampleTime);
      }
      backgroundBaselineRx = 0;
      backgroundBaselineTx = 0;
      smartAlertsBaselineRx = prefs.getInt('smart_alerts_base_rx') ?? 0;
      smartAlertsBaselineTx = prefs.getInt('smart_alerts_base_tx') ?? 0;
      final hasBaseline = !newSession &&
          prefs.containsKey('reported_background_rx') &&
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

        final dayKey = _dayKey(start);
        final duration = end.difference(start).inSeconds;
        final cost = bundlePrice > 0 && bundleSizeMB > 0
            ? amountMB * costPerMB
            : null;
        final existingIndex = dataReports.indexWhere(
          (report) => report['periodKey'] == dayKey,
        );
        if (existingIndex >= 0) {
          final current = Map<String, dynamic>.from(dataReports[existingIndex]);
          current['endAt'] = end.toIso8601String();
          current['durationSecs'] =
              ((current['durationSecs'] as num?)?.toInt() ?? 0) + duration;
          current['dataMB'] =
              ((current['dataMB'] as num?)?.toDouble() ?? 0) + amountMB;
          final previousCost = current['costNGN'] as num?;
          current['costNGN'] = previousCost == null || cost == null
              ? null
              : previousCost.toDouble() + cost;
          dataReports[existingIndex] = current;
        } else {
          dataReports.insert(0, {
            'periodKey': dayKey,
            'startAt': start.toIso8601String(),
            'endAt': end.toIso8601String(),
            'durationSecs': duration,
            'dataMB': amountMB,
            'costNGN': cost,
            'source': 'background',
          });
        }
        if (dataReports.length > 365) dataReports.removeLast();
        await _saveReports();
      }

      await prefs.setInt('reported_background_rx', rx);
      await prefs.setInt('reported_background_tx', tx);
      await prefs.setInt('reported_background_time', sampleTime);

      if (mounted) {
        setState(() {
          backgroundUsage = Map<String, dynamic>.from(result);
          totalMB = (rx + tx) / (1024 * 1024);
        });
      }
    } catch (_) {
      // Keep the last successfully recorded totals.
    } finally {
      backgroundUsageLoading = false;
    }
  }

  Future<void> _refreshAppUsage() async {
    if (!mounted || appUsageLoading) return;
    setState(() {
      appUsageLoading = true;
      appUsageError = null;
    });
    try {
      // Start a fresh measurement period whenever the user taps Refresh.
      await platform.invokeMethod('resetAppUsageBaseline');
      if (!mounted) return;
      setState(() => appUsageLoading = false);
      await _loadPerAppUsage();
    } on PlatformException catch (e) {
      if (!mounted) return;
      setState(() {
        appUsageLoading = false;
        appUsageError = e.message ?? 'Unable to reset the app usage period.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        appUsageLoading = false;
        appUsageError = 'Unable to reset the app usage period.';
      });
    }
  }

  Future<void> _loadPerAppUsage() async {
    if (!mounted || appUsageLoading) return;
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
          appUsageError = result?["reason"]?.toString() ?? "STATISTICS_UNAVAILABLE";
          appUsageLoading = false;
        });
        return;
      }
      final raw = result["apps"];
      final usageGranted = result["usageAvailable"] != false;
      final sortedApps = raw is List
          ? raw.whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .toList()
          : <Map<String, dynamic>>[];
      // Alphabetical app names first; names beginning with digits go last.
      sortedApps.sort((a, b) {
        final nameA = (a['appName']?.toString() ?? '').trim();
        final nameB = (b['appName']?.toString() ?? '').trim();
        final numericA = RegExp(r'^\d').hasMatch(nameA);
        final numericB = RegExp(r'^\d').hasMatch(nameB);
        if (numericA != numericB) return numericA ? 1 : -1;
        return nameA.toLowerCase().compareTo(nameB.toLowerCase());
      });
      setState(() {
        // Keep the installed-app inventory visible so block/unblock still works
        // even when Android Usage Access has not been granted.
        appUsage = sortedApps;
        appUsageError = usageGranted
            ? null
            : (result["reason"]?.toString() ?? "USAGE_ACCESS_REQUIRED");
        appUsagePeriodDays = (result["periodDays"] as num?)?.toInt() ?? 30;
        appUsageUpdatedAt = DateTime.now();
        appUsageLoading = false;
      });
      if (usageGranted) await _saveAppUsageSnapshot();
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

  double get backgroundReceivedMB {
    final raw = (backgroundUsage['rxBytes'] as num?)?.toInt() ?? backgroundBaselineRx;
    return ((raw - backgroundBaselineRx).clamp(0, 1 << 62)) / (1024 * 1024);
  }

  double get backgroundSentMB {
    final raw = (backgroundUsage['txBytes'] as num?)?.toInt() ?? backgroundBaselineTx;
    return ((raw - backgroundBaselineTx).clamp(0, 1 << 62)) / (1024 * 1024);
  }

  Future<void> _refreshSmartAlerts() async {
    await _loadBackgroundUsage();
    final rx = (backgroundUsage['rxBytes'] as num?)?.toInt() ?? 0;
    final tx = (backgroundUsage['txBytes'] as num?)?.toInt() ?? 0;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('smart_alerts_base_rx', rx);
    await prefs.setInt('smart_alerts_base_tx', tx);
    if (!mounted) return;
    setState(() {
      smartAlertsBaselineRx = rx;
      smartAlertsBaselineTx = tx;
    });
  }

  double? _parseAirtimeNaira(String raw) {
    // Prioritise spendable/main airtime. Never mistake loan, bonus,
    // promotional or talktime balances for the main account balance.
    final labelled = RegExp(
      r'(?:main\s+(?:(?:airtime|account)\s+)?bal(?:ance)?|airtime\s+bal(?:ance)?|account\s+bal(?:ance)?|available\s+bal(?:ance)?|current\s+bal(?:ance)?|your\s+bal(?:ance)?|balance)\s*(?:is|:|=|-)?\s*(?:₦|NGN|N)?\s*([\d,]+(?:\.\d{1,2})?)',
      caseSensitive: false,
    ).firstMatch(raw);
    if (labelled != null) {
      return double.tryParse(labelled.group(1)!.replaceAll(',', ''));
    }

    // Some operators return only a currency amount without a label.
    // Accept that fallback only when there is exactly one amount.
    final amounts = RegExp(
      r'(?:₦|NGN|N)\s*([\d,]+(?:\.\d{1,2})?)',
      caseSensitive: false,
    ).allMatches(raw).toList();
    if (amounts.length != 1) return null;
    return double.tryParse(amounts.single.group(1)!.replaceAll(',', ''));
  }

  String _balanceAmount(String raw) {
    final amount = _parseAirtimeNaira(raw);
    return amount == null ? 'Balance not returned' : '₦${amount.toStringAsFixed(2)}';
  }

  String _balanceData(String raw) {
    final match = RegExp(r'([\d,.]+)\s*(GB|MB|KB)', caseSensitive: false).firstMatch(raw);
    if (match == null) return raw.trim().isEmpty ? 'Unavailable' : raw.trim();
    return '${match.group(1)} ${match.group(2)!.toUpperCase()}';
  }

  double? _parseDataMB(String raw) {
    final match = RegExp(r'([\d,.]+)\s*(GB|MB|KB)', caseSensitive: false).firstMatch(raw);
    if (match == null) return null;
    final amount = double.tryParse(match.group(1)!.replaceAll(',', ''));
    if (amount == null) return null;
    switch (match.group(2)!.toUpperCase()) {
      case 'GB': return amount * 1024;
      case 'KB': return amount / 1024;
      default: return amount;
    }
  }

  Future<void> _applyCarrierTariffs(String raw, SharedPreferences prefs) async {
    final callMatch = RegExp(
      r'(?:calls?|voice(?:\s+call)?(?:\s+rate)?|call\s+tariff)[^\d]{0,45}(\d+(?:\.\d+)?)\s*k(?:obo)?\s*/?\s*(?:sec|second)',
      caseSensitive: false,
    ).firstMatch(raw);
    final dataMatch = RegExp(
      r'(?:(?:PAYG|local)\s+)?data(?:\s+rate)?\s*@?\s*(?:₦|NGN|N)\s*([\d,]+(?:\.\d+)?)',
      caseSensitive: false,
    ).firstMatch(raw);
    final dailyAfterLabel = RegExp(
      r'daily\s+access\s+fee[^\d]{0,20}(?:₦|NGN|N)?\s*([\d,]+(?:\.\d+)?)',
      caseSensitive: false,
    ).firstMatch(raw);
    final dailyBeforeLabel = RegExp(
      r'(?:₦|NGN|N)\s*([\d,]+(?:\.\d+)?)\s*[^\n]{0,30}daily\s+access\s+fee',
      caseSensitive: false,
    ).firstMatch(raw);
    final callRate = callMatch == null ? null : double.tryParse(callMatch.group(1)!);
    final dataRate = dataMatch == null ? null : double.tryParse(dataMatch.group(1)!.replaceAll(',', ''));
    final dailyText = dailyAfterLabel?.group(1) ?? dailyBeforeLabel?.group(1);
    final dailyFee = dailyText == null ? null : double.tryParse(dailyText.replaceAll(',', ''));

    if (callRate != null && callRate >= 1 && callRate <= 1000) {
      await prefs.setDouble('voice_per_second', callRate / 100);
      await prefs.setDouble('carrier_voice_rate_kobo_sec', callRate);
    }
    if (dataRate != null && dataRate > 0 && dataRate <= 10000) {
      await prefs.setDouble('payg_data_rate_per_mb', dataRate);
      await prefs.setDouble('carrier_payg_data_rate_per_mb', dataRate);
    }
    if (dailyFee != null && dailyFee >= 0 && dailyFee <= 100000) {
      await prefs.setDouble('carrier_daily_access_fee_naira', dailyFee);
    }
    if (!mounted) return;
    if ((callRate != null && callRate >= 1 && callRate <= 1000) ||
        (dataRate != null && dataRate > 0 && dataRate <= 10000)) {
      setState(() {
        if (callRate != null && callRate >= 1 && callRate <= 1000) {
          voicePerSecond = callRate / 100;
          voiceController.text = callRate.toStringAsFixed(2);
        }
        if (dataRate != null && dataRate > 0 && dataRate <= 10000) {
          paygDataRatePerMB = dataRate;
          paygDataRateController.text = dataRate.toStringAsFixed(2);
        }
      });
    }
  }

  Future<bool> _ensureBalancePermission() async {
    final granted = await platform.invokeMethod<bool>('requestBalancePermission');
    if (granted == true) return true;
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Allow phone permission, then tap the balance button again.')));
    return false;
  }

  Future<void> _enterManualAirtimeBalance() async {
    final now = DateTime.now();
    final controller = TextEditingController(
      text: airtimeBalanceConfigured ? startingAirtimeBalance.toStringAsFixed(2) : '',
    );
    final amount = await showDialog<double>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Enter airtime balance'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: 'Current airtime (₦)',
            hintText: 'e.g. 125.50',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              final value = double.tryParse(controller.text.trim());
              if (value != null && value >= 0) Navigator.pop(dialogContext, value);
            },
            child: const Text('Save balance'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (amount == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('airtime_balance', amount);
    await prefs.setInt('airtime_balance_set_at', now.millisecondsSinceEpoch);
    await prefs.setString('automatic_airtime_display', '₦${amount.toStringAsFixed(2)} (manual)');
    await prefs.setDouble('automatic_airtime_naira', amount);
    if (!mounted) return;
    setState(() {
      startingAirtimeBalance = amount;
      airtimeBalanceConfigured = true;
      airtimeBalanceSetAt = now;
      airtimeBalanceDisplay = '₦${amount.toStringAsFixed(2)} (manual)';
      airtimeController.text = amount.toStringAsFixed(2);
    });
  }

  Future<void> _checkAirtimeBalance() async {
    if (balanceLoading) return;
    setState(() => balanceLoading = true);
    try {
      if (!await _ensureBalancePermission()) return;
      final raw = await platform.invokeMethod<String>('checkAirtimeBalance') ?? '';
      final amount = _parseAirtimeNaira(raw);
      final display = _balanceAmount(raw);
      final prefs = await SharedPreferences.getInstance();
      await _applyCarrierTariffs(raw, prefs);
      await prefs.setString('automatic_airtime_display', display);
      if (amount != null) {
        await prefs.setDouble('automatic_airtime_naira', amount);
        await prefs.setDouble('airtime_balance', amount);
        await prefs.setInt('airtime_balance_set_at', DateTime.now().millisecondsSinceEpoch);
      }
      if (!mounted) return;
      setState(() {
        airtimeBalanceDisplay = display;
        if (amount != null) { startingAirtimeBalance = amount; airtimeBalanceConfigured = true; airtimeBalanceSetAt = DateTime.now(); airtimeController.text = amount.toStringAsFixed(2); }
      });
      if (amount == null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('The network replied, but its main airtime balance could not be identified. You can enter it manually.')),
        );
        await _enterManualAirtimeBalance();
      }
    } on PlatformException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message ?? 'Automatic balance check failed. Enter the balance manually if needed.')),
      );
      if (e.code == 'USSD_FAILED' || e.code == 'UNSUPPORTED') {
        await _enterManualAirtimeBalance();
      }
    } finally {
      if (mounted) setState(() => balanceLoading = false);
    }
  }

  Future<void> _checkDataBalance() async {
    if (balanceLoading) return;
    setState(() => balanceLoading = true);
    try {
      if (!await _ensureBalancePermission()) return;
      final raw = await platform.invokeMethod<String>('checkDataBalance') ?? '';
      final display = _balanceData(raw);
      final amountMb = _parseDataMB(raw);
      final prefs = await SharedPreferences.getInstance();
      await _applyCarrierTariffs(raw, prefs);
      await prefs.setString('automatic_data_display', display);
      if (amountMb != null) {
        await prefs.setDouble('automatic_data_balance_mb', amountMb);
        await prefs.setDouble('manual_data_balance_mb', amountMb);
      }
      if (!mounted) return;
      setState(() { dataBalanceDisplay = display; if (amountMb != null) dataBalanceController.text = amountMb.toStringAsFixed(2); });
    } on PlatformException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message ?? 'Could not retrieve data balance.')));
    } finally { if (mounted) setState(() => balanceLoading = false); }
  }

  Future<void> _refreshBalances() async {
    await _checkAirtimeBalance();
    if (mounted) await _checkDataBalance();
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
            if (appUsageUpdatedAt != null)
              Text('Updated ${_stamp(appUsageUpdatedAt!)}',
                  style: const TextStyle(color: Colors.grey, fontSize: 11)),
            const SizedBox(height: 12),
            TextField(
              controller: appSearchController,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: 'Search installed apps',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: appSearchController.text.isEmpty ? null : IconButton(
                  icon: const Icon(Icons.clear),
                  onPressed: () { appSearchController.clear(); setState(() {}); },
                ),
                filled: true,
                fillColor: const Color(0xFF0B1422),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            const SizedBox(height: 12),
            Row(children: [
              ElevatedButton(
                  onPressed: appUsageLoading ? null : _refreshAppUsage,
                  child: Text(appUsageLoading ? "Loading..." : "Refresh readings")),
              const SizedBox(width: 10),
              OutlinedButton(
                  onPressed: _openUsageSettings,
                  child: const Text("Grant Usage Access")),
            ]),
            const SizedBox(height: 12),
            if (appUsageLoading)
              const Center(child: CircularProgressIndicator()),
            if (appUsageError == "USAGE_ACCESS_REQUIRED")
              const Padding(
                padding: EdgeInsets.only(bottom: 10),
                child: Text(
                  "Grant Usage Access in Android settings, then return to DataWatch. App controls remain available; usage figures update after access is granted.",
                  style: TextStyle(color: Colors.orange),
                ),
              )
            else if (appUsageError != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text("App usage statistics unavailable: " + appUsageError!,
                    style: const TextStyle(color: Colors.grey)),
              ),
            if (!appUsageLoading && appUsage.isEmpty)
              const Text("No installed apps were returned by Android.",
                  style: TextStyle(color: Colors.grey))
            else if (appUsage.where((app) {
              final query = appSearchController.text.trim().toLowerCase();
              return query.isEmpty ||
                  (app['appName']?.toString().toLowerCase().contains(query) ?? false) ||
                  (app['packageName']?.toString().toLowerCase().contains(query) ?? false);
            }).isEmpty)
              const Text('No apps match your search.', style: TextStyle(color: Colors.grey))
            else
              ...appUsage.where((app) {
                final query = appSearchController.text.trim().toLowerCase();
                if (query.isEmpty) return true;
                final name = app['appName']?.toString().toLowerCase() ?? '';
                final packageName = app['packageName']?.toString().toLowerCase() ?? '';
                return name.contains(query) || packageName.contains(query);
              }).map((app) => Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Divider(),
                        Text(app["appName"]?.toString() ?? "Unknown app",
                            style:
                                const TextStyle(fontWeight: FontWeight.bold)),
                        Text(app["packageName"]?.toString() ?? "",
                            style: const TextStyle(color: Colors.grey, fontSize: 11)),
                        const SizedBox(height: 5),
                        _row("Download", _formatBytes(app["rxBytes"])),
                        _row("Upload", _formatBytes(app["txBytes"])),
                        _row("Total", _formatBytes(app["totalBytes"])),
                        const SizedBox(height: 8),
                        Align(
                          alignment: Alignment.centerRight,
                          child: OutlinedButton(
                            onPressed: guardianBusy
                                ? null
                                : () => _toggleAppBlock(app["packageName"]?.toString() ?? ""),
                            child: Text(
                              blockedPackages.contains(app["packageName"]?.toString())
                                  ? "Unblock this app"
                                  : "Block this app",
                            ),
                          ),
                        ),
                      ])),
          ],
        ),
      );

  Widget _call() {
    final activeRate = _callRateAtStart ?? voicePerSecond;
    final cost = callActive && _activeCallType == 'outgoing' && activeRate > 0
        ? callSecs * activeRate : null;
    final activeColor = callActive ? const Color(0xFF16C7B5) : const Color(0xFF8B9AAF);
    final statusLabel = callStatus;
    final recent = callReports.take(5).toList();

    Widget stat(String label, String value, IconData icon, Color accent) =>
        Expanded(child: Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            color: const Color(0xFF101B2B),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: accent.withValues(alpha: 0.25)),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, color: accent, size: 19),
            const SizedBox(height: 8),
            Text(value, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
            const SizedBox(height: 3),
            Text(label, style: const TextStyle(color: Colors.white54, fontSize: 10)),
          ]),
        ));

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        margin: const EdgeInsets.all(12),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: callActive
                ? const [Color(0xFF104A48), Color(0xFF17243A)]
                : const [Color(0xFF172B40), Color(0xFF17213A)],
            begin: Alignment.topLeft, end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: activeColor.withValues(alpha: 0.35)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(Icons.call_rounded, color: activeColor),
            const SizedBox(width: 9),
            const Text('CALL MONITOR', style: TextStyle(
              color: Colors.white70, fontSize: 11, fontWeight: FontWeight.bold,
              letterSpacing: 1,
            )),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: activeColor.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(callActive ? 'IN CALL' : 'STANDBY',
                style: TextStyle(color: activeColor, fontSize: 10, fontWeight: FontWeight.bold)),
            ),
          ]),
          const SizedBox(height: 20),
          Text(_duration(callSecs), style: const TextStyle(
            fontSize: 38, fontWeight: FontWeight.w800, color: Colors.white,
          )),
          const SizedBox(height: 5),
          Text(statusLabel, style: const TextStyle(color: Colors.white70, fontSize: 13)),
          const SizedBox(height: 18),
          const Divider(color: Color(0xFF405368)),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            const Text('Estimated call cost', style: TextStyle(color: Colors.white60, fontSize: 12)),
            Text(cost == null ? 'Tariff not set' : '₦${cost.toStringAsFixed(2)}',
              style: const TextStyle(color: Color(0xFFFFC857), fontSize: 21, fontWeight: FontWeight.bold)),
          ]),
        ]),
      ),
      Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Row(children: [
        stat('VOICE RATE', voicePerSecond > 0
          ? '${(voicePerSecond * 100).toStringAsFixed(1)} kobo/s' : 'Not set',
          Icons.price_change_outlined, const Color(0xFFFFC857)),
        const SizedBox(width: 10),
        stat('DATA SPEED', _formatCallDataRate(currentSpeed),
          Icons.speed_rounded, const Color(0xFF55C8FF)),
      ])),
      _card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('AIRTIME ESTIMATE', style: TextStyle(
          color: Colors.white60, fontSize: 11, fontWeight: FontWeight.bold, letterSpacing: 0.8)),
        const SizedBox(height: 8),
        _row('Starting balance', airtimeBalanceConfigured
          ? '₦${startingAirtimeBalance.toStringAsFixed(2)}' : 'Not entered'),
        _row('Estimated airtime used', airtimeBalanceConfigured
          ? '₦${_airtimeUsedSinceBalance.toStringAsFixed(2)}' : 'Unavailable'),
        _row('Estimated remaining', airtimeBalanceConfigured && voicePerSecond > 0
          ? '₦${_estimatedAirtimeRemaining.toStringAsFixed(2)}'
          : 'Enter balance and call rate in Settings'),
      ])),
      _card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Expanded(child: Text('RECENT CALLS', style: TextStyle(
            fontWeight: FontWeight.bold, fontSize: 14, letterSpacing: 0.5))),
          Text('${callReports.length} recorded', style: const TextStyle(color: Colors.white54, fontSize: 11)),
        ]),
        const SizedBox(height: 8),
        if (recent.isEmpty)
          const Padding(padding: EdgeInsets.symmetric(vertical: 18),
            child: Center(child: Text('Your recent calls will appear here.',
              style: TextStyle(color: Colors.white54, fontSize: 12))))
        else
          ...recent.map((r) {
            final type = r['callType']?.toString() ?? 'unknown';
            final duration = r['durationSecs'] as num?;
            final when = DateTime.tryParse(r['startAt']?.toString() ?? '');
            final isMissed = type == 'missed';
            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: const Color(0xFF0B1422),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(children: [
                CircleAvatar(radius: 17,
                  backgroundColor: (isMissed ? Colors.orangeAccent : const Color(0xFF16C7B5)).withValues(alpha: 0.14),
                  child: Icon(isMissed ? Icons.call_missed_rounded : Icons.call_received_rounded,
                    color: isMissed ? Colors.orangeAccent : const Color(0xFF16C7B5), size: 17)),
                const SizedBox(width: 10),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(type.toUpperCase(), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                  Text(when == null ? 'Time unavailable' : _stamp(when),
                    style: const TextStyle(color: Colors.white54, fontSize: 10)),
                ])),
                Text(duration == null ? '—' : _duration(duration.toInt()),
                  style: const TextStyle(color: Colors.white70, fontSize: 11)),
              ]),
            );
          }),
      ])),
    ]);
  }

  Widget _smartAlerts() {
    final currentRx = (backgroundUsage['rxBytes'] as num?)?.toInt() ?? smartAlertsBaselineRx;
    final currentTx = (backgroundUsage['txBytes'] as num?)?.toInt() ?? smartAlertsBaselineTx;
    final recordedMB = (((currentRx - smartAlertsBaselineRx).clamp(0, 1 << 62)) +
        ((currentTx - smartAlertsBaselineTx).clamp(0, 1 << 62))) / (1024 * 1024);
    final usagePercent = bundleConfigured && bundleSizeMB > 0
        ? (recordedMB / bundleSizeMB) * 100
        : 0.0;
    final thresholdReached = bundleConfigured && usagePercent >= alertThreshold;
    final nearLimit = bundleConfigured && usagePercent >= 90;
    final limitReached = bundleConfigured && usagePercent >= 100;

    return Column(children: [
      _card(Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Expanded(child: Text('SMART DATA ALERTS',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18))),
            TextButton.icon(
              onPressed: _refreshSmartAlerts,
              icon: const Icon(Icons.refresh),
              label: const Text('Reset'),
            ),
          ]),
          const SizedBox(height: 8),
          if (!bundleConfigured)
            const Text(
              'Enter your actual bundle size in Settings to activate bundle alerts. No allowance is assumed.',
              style: TextStyle(color: Colors.orange),
            )
          else ...[
            Text('Configured bundle: ${bundleSizeMB.toStringAsFixed(0)} MB'),
            Text('Usage since last reset: ${recordedMB.toStringAsFixed(2)} MB'),
            const SizedBox(height: 10),
            LinearProgressIndicator(
              value: (usagePercent / 100).clamp(0.0, 1.0).toDouble(),
              color: limitReached ? Colors.red : (nearLimit ? Colors.orange : const Color(0xFF16C7B5)),
              backgroundColor: const Color(0xFF22302A),
            ),
            const SizedBox(height: 8),
            Text('Recorded usage: ${usagePercent.toStringAsFixed(1)}%'),
            const SizedBox(height: 12),
            Text(
              limitReached
                  ? 'Bundle limit reached based on recorded DataWatch usage.'
                  : nearLimit
                      ? 'Warning: recorded usage has reached 90% of the configured bundle.'
                      : thresholdReached
                          ? 'Your selected alert threshold has been reached.'
                          : 'Usage is below your selected alert threshold.',
              style: TextStyle(
                color: limitReached || nearLimit || thresholdReached
                    ? Colors.orange
                    : const Color(0xFF16C7B5),
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            Text('Alert threshold: ${alertThreshold.round()}%'),
            Slider(
              value: alertThreshold,
              min: 50,
              max: 95,
              divisions: 9,
              label: '${alertThreshold.round()}%',
              onChanged: _saveAlertThreshold,
            ),
          ],
          const SizedBox(height: 8),
          const Text(
            'Usage is measured from Android mobile traffic counters since the last reset. It may miss periods when monitoring was stopped or Android counters were unavailable; compare with your network balance.',
            style: TextStyle(color: Colors.grey, fontSize: 12),
          ),
        ],
      )),
      _card(Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('CALL ALERTS',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
          Text(callActive
              ? 'A phone-state session is currently active: ${_duration(callSecs)}.'
              : 'No phone-state call session is currently active.'),
          const Text(
            'Call time is based on Android phone-state events and may include dialling. It does not confirm answered or billed duration.',
            style: TextStyle(color: Colors.grey, fontSize: 12),
          ),
        ],
      )),
    ]);
  }

  Widget _guardian() => _card(Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('NETWORK GUARDIAN',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
          const SizedBox(height: 10),
          Row(children: [
            Icon(
              guardianActive ? Icons.shield : Icons.shield_outlined,
              color: guardianActive ? const Color(0xFF16C7B5) : Colors.grey,
              size: 30,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                guardianActive ? 'Protection is active' : 'Protection is off',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: guardianActive ? const Color(0xFF16C7B5) : Colors.white,
                ),
              ),
            ),
          ]),
          const SizedBox(height: 12),
          ElevatedButton(
            onPressed: guardianBusy ? null : _toggleGuardian,
            style: ElevatedButton.styleFrom(
              backgroundColor: guardianActive ? Colors.redAccent : const Color(0xFF16C7B5),
              foregroundColor: guardianActive ? Colors.white : Colors.black,
              minimumSize: const Size(double.infinity, 48),
            ),
            child: Text(guardianBusy
                ? 'Please wait...'
                : guardianActive
                    ? 'Stop Network Guardian'
                    : 'Start Network Guardian'),
          ),
          const SizedBox(height: 12),
          Text('Selected apps: ${blockedPackages.length}'),
          if (blockedPackages.isNotEmpty)
            ...blockedPackages.map((packageName) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Text(packageName, style: const TextStyle(color: Colors.grey, fontSize: 12)),
            )),
          const SizedBox(height: 10),
          const Text(
            'Choose apps in App Usage and tap Block this app. Android routes only those selected apps through a local VPN that discards their packets. Other apps keep their normal network access. Android will ask you to approve the VPN connection. Only one VPN can be active at a time.',
            style: TextStyle(color: Colors.grey, fontSize: 12),
          ),
          const SizedBox(height: 8),
          Text(
            guardianActive
                ? 'Selected app blocking is active. Remove individual apps in App Usage or stop all here.'
                : 'Blocking is not active yet. Select an app and approve the Android VPN prompt.',
            style: const TextStyle(color: Colors.orange, fontWeight: FontWeight.w600),
          ),
        ],
      ));

  DateTime _reportStart(DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    if (reportPeriod == 'This week') {
      return today.subtract(Duration(days: today.weekday - DateTime.monday));
    }
    if (reportPeriod == 'This month') return DateTime(now.year, now.month, 1);
    if (reportPeriod == 'Custom' && customReportStart != null) {
      return DateTime(customReportStart!.year, customReportStart!.month, customReportStart!.day);
    }
    return today;
  }

  DateTime _reportEnd(DateTime now) {
    if (reportPeriod == 'Custom' && customReportEnd != null) {
      return DateTime(customReportEnd!.year, customReportEnd!.month, customReportEnd!.day, 23, 59, 59);
    }
    return DateTime(now.year, now.month, now.day, 23, 59, 59);
  }

  List<Map<String, dynamic>> _reportsForSelectedPeriod(
      List<Map<String, dynamic>> rows) {
    final now = DateTime.now();
    final start = _reportStart(now);
    final end = _reportEnd(now);
    return rows.where((row) {
      final date = DateTime.tryParse(row['startAt']?.toString() ?? row['capturedAt']?.toString() ?? '');
      return date != null && !date.isBefore(start) && !date.isAfter(end);
    }).toList();
  }

  Future<void> _loadReportAppUsage() async {
    if (reportAppUsageLoading) return;
    final start = _reportStart(DateTime.now());
    final end = _reportEnd(DateTime.now());
    setState(() { reportAppUsageLoading = true; reportAppUsageError = null; });
    try {
      final result = await platform.invokeMapMethod<dynamic, dynamic>(
        'getPerAppUsageForRange',
        {'startMs': start.millisecondsSinceEpoch, 'endMs': end.millisecondsSinceEpoch},
      );
      if (!mounted) return;
      final raw = result?['apps'];
      final apps = raw is List
          ? raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
          : <Map<String, dynamic>>[];
      apps.sort((a, b) => ((b['totalBytes'] as num?)?.toInt() ?? 0)
          .compareTo((a['totalBytes'] as num?)?.toInt() ?? 0));
      setState(() {
        reportAppUsage = apps;
        reportAppUsageError = result?['usageAvailable'] == true
            ? null : (result?['reason']?.toString() ?? 'APP_USAGE_UNAVAILABLE');
        reportAppUsageLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() { reportAppUsage = []; reportAppUsageError = 'APP_USAGE_UNAVAILABLE'; reportAppUsageLoading = false; });
    }
  }

  String _formatReportBytes(num? bytes) {
    final value = (bytes ?? 0).toDouble();
    if (value >= 1073741824) return '${(value / 1073741824).toStringAsFixed(2)} GB';
    if (value >= 1048576) return '${(value / 1048576).toStringAsFixed(2)} MB';
    if (value >= 1024) return '${(value / 1024).toStringAsFixed(1)} KB';
    return '${value.toStringAsFixed(0)} B';
  }

  Future<void> _downloadCurrentAppUsagePdf() async {
    if (reportAppUsage.isEmpty && reportAppUsageError == null) await _loadReportAppUsage();
    final pdf = pw.Document();
    final apps = reportAppUsage.where((a) => ((a['totalBytes'] as num?)?.toInt() ?? 0) > 0);
    final rows = apps.map((a) => [
      a['appName']?.toString() ?? 'Unknown app',
      a['packageName']?.toString() ?? 'Unavailable',
      _formatReportBytes(a['rxBytes'] as num?),
      _formatReportBytes(a['txBytes'] as num?),
      _formatReportBytes(a['totalBytes'] as num?),
    ]).toList();
    pdf.addPage(pw.MultiPage(build: (context) => [
      pw.Header(level: 0, text: 'DataWatchNG - App Usage Report'),
      pw.Paragraph(text: 'Period: $reportPeriod (${_dayKey(_reportStart(DateTime.now()))} to ${_dayKey(_reportEnd(DateTime.now()))})'),
      pw.Paragraph(text: 'Generated: ${DateTime.now().toLocal()}'),
      pw.TableHelper.fromTextArray(
        headers: ['Application', 'Package', 'Received', 'Sent', 'Total'],
        data: rows.isEmpty ? [['No records', '-', '-', '-', '-']] : rows,
        headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
        cellStyle: const pw.TextStyle(fontSize: 7),
      ),
      pw.Paragraph(text: 'Android NetworkStats results depend on device reporting and Usage Access permissions. Shared Android UIDs may attribute traffic to more than one app.'),
    ]));
    await Printing.layoutPdf(name: 'DataWatchNG_App_Usage_Report',
      onLayout: (format) async => pdf.save());
  }

  Future<void> _chooseCustomReportRange() async {
    final now = DateTime.now();
    final initialStart = customReportStart ?? DateTime(now.year, now.month, 1);
    final initialEnd = customReportEnd ?? now;
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year + 1, 12, 31),
      initialDateRange: DateTimeRange(
        start: initialStart.isAfter(now) ? now : initialStart,
        end: initialEnd.isAfter(now) ? now : initialEnd,
      ),
      helpText: 'Choose report date range',
    );
    if (picked == null || !mounted) return;
    setState(() {
      customReportStart = picked.start;
      customReportEnd = picked.end;
      reportPeriod = 'Custom';
      reportAppUsage = [];
      reportAppUsageError = null;
    });
    await _loadReportAppUsage();
  }

  Future<void> _downloadDataReportsPdf() async {
    final pdf = pw.Document();
    final selectedData = _reportsForSelectedPeriod(_aggregateDataReports(dataReports));
    final rows = selectedData.map((r) {
      final mb = (r['dataMB'] as num?)?.toDouble() ?? 0;
      final duration = (r['durationSecs'] as num?)?.toInt() ?? 0;
      final cost = r['costNGN'] as num?;
      return [
        r['periodKey']?.toString() ?? 'Unavailable',
        _duration(duration),
        '${mb.toStringAsFixed(3)} MB',
        cost == null ? 'N/A' : 'NGN ${cost.toStringAsFixed(2)}',
        r['source'] == 'background' ? 'Android mobile counters' : 'Mixed sources',
      ];
    }).toList();
    pdf.addPage(pw.MultiPage(build: (context) => [
      pw.Header(level: 0, text: 'DataWatchNG - Data Usage Report'),
      pw.Paragraph(text: 'Period: $reportPeriod (${_dayKey(_reportStart(DateTime.now()))} to ${_dayKey(_reportEnd(DateTime.now()))})'),
      pw.Paragraph(text: 'Generated: ${DateTime.now().toLocal()}'),
      pw.TableHelper.fromTextArray(
        headers: ['Date / Time', 'Duration', 'Data', 'Estimated cost', 'Source'],
        data: rows.isEmpty ? [['No records', '-', '-', '-', '-']] : rows,
        headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
        cellStyle: const pw.TextStyle(fontSize: 8),
      ),
    ]));
    await Printing.layoutPdf(
      name: 'DataWatchNG_Data_Usage_Report',
      onLayout: (format) async => pdf.save(),
    );
  }

  Future<void> _downloadAppUsageReportsPdf() async {
    final selected = _reportsForSelectedPeriod(appUsageReports);
    final entries = <Map<String, dynamic>>[];
    for (final snapshot in selected) {
      final apps = snapshot['apps'];
      if (apps is! List) continue;
      for (final raw in apps) {
        if (raw is! Map) continue;
        final app = Map<String, dynamic>.from(raw);
        final bytes = (app['totalBytes'] as num?)?.toDouble() ?? 0;
        if (bytes <= 0) continue;
        entries.add({
          'date': snapshot['periodKey']?.toString() ?? '',
          'name': app['appName']?.toString() ?? 'Unknown app',
          'package': app['packageName']?.toString() ?? '',
          'bytes': bytes,
        });
      }
    }
    entries.sort((a, b) => (b['bytes'] as double).compareTo(a['bytes'] as double));
    final pdf = pw.Document();
    final rows = entries.asMap().entries.map((entry) {
      final app = entry.value;
      return [
        '${entry.key + 1}',
        app['name'],
        app['package'],
        _formatBytes(app['bytes']),
        app['date'],
      ];
    }).toList();
    pdf.addPage(pw.MultiPage(build: (context) => [
      pw.Header(level: 0, text: 'DataWatchNG - App Usage Ranking'),
      pw.Paragraph(text: 'Period: $reportPeriod (${_dayKey(_reportStart(DateTime.now()))} to ${_dayKey(_reportEnd(DateTime.now()))})'),
      pw.Paragraph(text: 'Apps are ranked by highest recorded mobile data consumption. Zero-usage apps are excluded.'),
      pw.Paragraph(text: 'Generated: ${DateTime.now().toLocal()}'),
      pw.TableHelper.fromTextArray(
        headers: ['Rank', 'Application', 'Package', 'Consumed', 'Snapshot date'],
        data: rows.isEmpty ? [['-', 'No non-zero app usage records', '-', '-', '-']] : rows,
        headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
        cellStyle: const pw.TextStyle(fontSize: 7),
      ),
    ]));
    await Printing.layoutPdf(
      name: 'DataWatchNG_App_Usage_Ranking',
      onLayout: (format) async => pdf.save(),
    );
  }

  Future<void> _downloadCallReportsPdf() async {
    final pdf = pw.Document();
    final selectedCalls = _reportsForSelectedPeriod(callReports);
    final rows = selectedCalls.map((r) {
      final start = DateTime.tryParse(r['startAt']?.toString() ?? '');
      final duration = (r['durationSecs'] as num?)?.toInt() ?? 0;
      final cost = r['costNGN'] as num?;
      final type = r['callType']?.toString() ?? 'unknown';
      final durationLabel = r['durationSecs'] == null ? 'Not confirmed' : _duration(duration);
      return [start == null ? 'Unavailable' : _stamp(start), type, durationLabel, cost == null ? 'N/A' : 'NGN ${cost.toStringAsFixed(2)}'];
    }).toList();
    pdf.addPage(pw.MultiPage(build: (context) => [
      pw.Header(level: 0, text: 'DataWatchNG - Call Usage Report'),
      pw.Paragraph(text: 'Period: $reportPeriod (${_dayKey(_reportStart(DateTime.now()))} to ${_dayKey(_reportEnd(DateTime.now()))})'),
      pw.Paragraph(text: 'Generated: ${DateTime.now().toLocal()}'),
      pw.TableHelper.fromTextArray(
        headers: ['Date / Time', 'Call type', 'Duration', 'Estimated cost'],
        data: rows.isEmpty ? [['No records', '-', '-', '-']] : rows,
        headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
      ),
    ]));
    await Printing.layoutPdf(
      name: 'DataWatchNG_Call_Usage_Report',
      onLayout: (format) async => pdf.save(),
    );
  }

  Widget _dataUsageReportList() {
    final rows = _reportsForSelectedPeriod(_aggregateDataReports(dataReports));
    return _card(Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          const Expanded(child: Text('Data usage report', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17))),
          TextButton.icon(onPressed: _downloadDataReportsPdf, icon: const Icon(Icons.download), label: const Text('Download PDF')),
        ]),
        const Text('Daily totals from Android mobile download + upload counters', style: TextStyle(color: Colors.grey, fontSize: 12)),
        const SizedBox(height: 10),
        if (rows.isEmpty)
          const Text('No data usage sessions recorded yet.', style: TextStyle(color: Colors.grey))
        else
          ...rows.take(150).map((r) {
            final start = DateTime.tryParse(r['startAt']?.toString() ?? '');
            final end = DateTime.tryParse(r['endAt']?.toString() ?? '');
            final seconds = (r['durationSecs'] as num?)?.toInt() ?? 0;
            final mb = (r['dataMB'] as num?)?.toDouble() ?? 0;
            final cost = r['costNGN'] as num?;
            return Container(
              margin: const EdgeInsets.only(bottom: 9),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: const Color(0xFF0B1625), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFF26364A))),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(r['periodKey']?.toString() ?? (start == null ? 'Date unavailable' : _dayKey(start)), style: const TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                Wrap(spacing: 16, runSpacing: 8, children: [
                  Text('Data: ${mb.toStringAsFixed(3)} MB'),
                  Text('Duration: ${_duration(seconds)}'),
                  Text(cost == null ? 'Cost: tariff N/A' : 'Cost: ₦${cost.toStringAsFixed(2)}'),
                ]),
                const SizedBox(height: 5),
                Text('Monitoring window: ${start == null ? 'N/A' : _stamp(start)} – ${end == null ? 'N/A' : _stamp(end)}  •  Samples grouped by day', style: const TextStyle(color: Colors.grey, fontSize: 11)),
              ]),
            );
          }),
      ],
    ));
  }

  Widget _reportMetric(String label, String value, IconData icon, Color accent) {
    return SizedBox(
      width: (MediaQuery.of(context).size.width - 66) / 2,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFF0B1625),
          borderRadius: BorderRadius.circular(13),
          border: Border.all(color: accent.withValues(alpha: 0.22)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(icon, color: accent, size: 16),
            const SizedBox(width: 6),
            Expanded(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white60, fontSize: 9, fontWeight: FontWeight.bold, letterSpacing: 0.5))),
          ]),
          const SizedBox(height: 9),
          Text(value, maxLines: 2, overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold)),
        ]),
      ),
    );
  }

  Widget _reports() {
    final selectedData = _reportsForSelectedPeriod(_aggregateDataReports(dataReports));
    final selectedCalls = _reportsForSelectedPeriod(callReports);
    final selectedAppSnapshots = _reportsForSelectedPeriod(appUsageReports);
    final appTotals = <String, Map<String, dynamic>>{};
    for (final snapshot in selectedAppSnapshots) {
      final apps = snapshot['apps'];
      if (apps is! List) continue;
      for (final raw in apps) {
        if (raw is! Map) continue;
        final app = Map<String, dynamic>.from(raw);
        final bytes = (app['totalBytes'] as num?)?.toInt() ?? 0;
        if (bytes <= 0) continue;
        final packageName = app['packageName']?.toString() ?? app['appName']?.toString() ?? 'unknown';
        final current = appTotals.putIfAbsent(packageName, () => {
          'appName': app['appName']?.toString() ?? packageName,
          'packageName': packageName,
          'totalBytes': 0,
        });
        current['totalBytes'] = (current['totalBytes'] as int) + bytes;
      }
    }
    final rankedApps = appTotals.values.toList()
      ..sort((a, b) => (b['totalBytes'] as int).compareTo(a['totalBytes'] as int));

    double totalMB(List<Map<String, dynamic>> rows) => rows.fold(
        0.0, (sum, r) => sum + ((r['dataMB'] as num?)?.toDouble() ?? 0));
    int totalDuration(List<Map<String, dynamic>> rows) => rows.fold(
        0, (sum, r) => sum + ((r['durationSecs'] as num?)?.toInt() ?? 0));

    String dataCost(List<Map<String, dynamic>> rows) {
      if (rows.isEmpty || rows.any((r) => r['costNGN'] == null)) {
        return rows.isEmpty ? 'No recorded usage' : 'Tariff unavailable';
      }
      final cost = rows.fold(0.0,
          (sum, r) => sum + (r['costNGN'] as num).toDouble());
      return '₦${cost.toStringAsFixed(2)}';
    }

    final outgoing = selectedCalls.where((r) => r['callType'] == 'outgoing').toList();
    final incoming = selectedCalls.where((r) => r['callType'] == 'incoming').toList();
    final missed = selectedCalls.where((r) => r['callType'] == 'missed').toList();
    final outgoingCostKnown = outgoing.isNotEmpty && outgoing.every((r) => r['costNGN'] != null);
    final outgoingCost = outgoing.fold(0.0,
        (sum, r) => sum + ((r['costNGN'] as num?)?.toDouble() ?? 0));

    final rangeLabel = reportPeriod == 'Custom' && customReportStart != null && customReportEnd != null
        ? '${_dayKey(customReportStart!)} – ${_dayKey(customReportEnd!)}'
        : '${_dayKey(_reportStart(DateTime.now()))} – ${_dayKey(_reportEnd(DateTime.now()))}';

    return Column(children: [
      Container(
        width: double.infinity,
        margin: const EdgeInsets.fromLTRB(12, 12, 12, 8),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF123B4A), Color(0xFF14263A), Color(0xFF0B1220)],
            begin: Alignment.topLeft, end: Alignment.bottomRight),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFF16C7B5).withValues(alpha: 0.35)),
        ),
        child: Row(children: [
          const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('USAGE INSIGHTS', style: TextStyle(color: Color(0xFF16C7B5), fontSize: 11, fontWeight: FontWeight.bold, letterSpacing: 1.4)),
            SizedBox(height: 6),
            Text('Your activity, clearly reported.', style: TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.bold)),
            SizedBox(height: 5),
            Text('Data, calls and app-by-app usage in one place.', style: TextStyle(color: Colors.white70, fontSize: 11)),
          ])),
          const SizedBox(width: 12),
          Container(width: 48, height: 48, decoration: BoxDecoration(color: const Color(0xFF16C7B5).withValues(alpha: 0.14), borderRadius: BorderRadius.circular(15)),
            child: const Icon(Icons.analytics_outlined, color: Color(0xFF16C7B5), size: 27)),
        ]),
      ),
      _card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('REPORT PERIOD', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.white70)),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final option in ['Today', 'This week', 'This month', 'Custom'])
            ChoiceChip(
              label: Text(option),
              selected: reportPeriod == option,
              onSelected: (_) {
                if (option == 'Custom') {
                  _chooseCustomReportRange();
                } else {
                  setState(() { reportPeriod = option; reportAppUsage = []; reportAppUsageError = null; });
                  _loadReportAppUsage();
                }
              },
            ),
        ]),
        const SizedBox(height: 8),
        Text(rangeLabel, style: const TextStyle(color: Colors.white60, fontSize: 12)),
        if (reportPeriod == 'Custom')
          Align(alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _chooseCustomReportRange,
              icon: const Icon(Icons.date_range),
              label: const Text('Change date range'),
            )),
      ])),
      _card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('PERIOD OVERVIEW', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, letterSpacing: 0.5)),
        const SizedBox(height: 12),
        Wrap(spacing: 9, runSpacing: 9, children: [
          _reportMetric('MOBILE DATA', '${totalMB(selectedData).toStringAsFixed(2)} MB', Icons.data_usage_rounded, const Color(0xFF16C7B5)),
          _reportMetric('DATA COST', dataCost(selectedData), Icons.payments_outlined, const Color(0xFF55C8FF)),
          _reportMetric('OUTGOING CALLS', '${outgoing.length} • ${_duration(totalDuration(outgoing))}', Icons.call_made_rounded, const Color(0xFFB69CFF)),
          _reportMetric('CALL CHARGES', outgoing.isEmpty ? 'No outgoing calls' : outgoingCostKnown ? '₦${outgoingCost.toStringAsFixed(2)}' : 'Tariff unavailable', Icons.phone_in_talk_outlined, const Color(0xFFFFC36A)),
        ]),
        const Divider(height: 22),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text('Incoming calls  •  ${incoming.length}', style: const TextStyle(color: Colors.white70, fontSize: 12)),
          Text('Missed  •  ${missed.length}', style: const TextStyle(color: Colors.white70, fontSize: 12)),
        ]),
        const SizedBox(height: 6),
        Text('Incoming and missed calls are recorded for history and are not charged. Data monitoring time: ${_duration(totalDuration(selectedData))}.',
          style: const TextStyle(color: Colors.white54, fontSize: 11)),
      ])),
      _dataUsageReportList(),
      _card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Expanded(child: Text('Call reports', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17))),
          TextButton.icon(onPressed: _downloadCallReportsPdf, icon: const Icon(Icons.download), label: const Text('Download PDF')),
        ]),
        if (selectedCalls.isEmpty)
          const Text('No calls recorded for this period.', style: TextStyle(color: Colors.grey)),
        ...selectedCalls.take(150).map((r) {
          final start = DateTime.tryParse(r['startAt']?.toString() ?? '');
          final end = DateTime.tryParse(r['endAt']?.toString() ?? '');
          final duration = r['durationSecs'] as num?;
          final cost = r['costNGN'] as num?;
          final type = r['callType']?.toString() ?? 'unknown';
          return ListTile(contentPadding: EdgeInsets.zero,
            title: Text('${type.toUpperCase()} • ${start == null ? 'Timestamp unavailable' : _stamp(start)}'),
            subtitle: Text('Duration: ${duration == null ? 'Not confirmed' : _duration(duration.toInt())}\\nEnd: ${end == null ? 'Unavailable' : _stamp(end)}'),
            trailing: Text(type != 'outgoing' ? 'Not charged' : cost == null ? 'Tariff N/A' : '₦${cost.toStringAsFixed(2)}'));
        }),
      ])),
      _card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Expanded(child: Text('APP USAGE OVERVIEW', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, letterSpacing: 0.4))),
          TextButton.icon(onPressed: _downloadAppUsageReportsPdf, icon: const Icon(Icons.picture_as_pdf), label: const Text('PDF')),
        ]),
        const Text('Top applications by recorded mobile data • ranked from highest to lowest',
            style: TextStyle(color: Colors.white60, fontSize: 11)),
        const SizedBox(height: 12),
        if (rankedApps.isEmpty)
          const Text('No non-zero app usage snapshots are available for this period. Open App Usage and refresh it while Usage Access is enabled.',
              style: TextStyle(color: Colors.white60, fontSize: 12))
        else ...[
          for (var i = 0; i < rankedApps.length && i < 10; i++)
            Builder(builder: (context) {
              final app = rankedApps[i];
              final bytes = (app['totalBytes'] as int).toDouble();
              final maxBytes = (rankedApps.first['totalBytes'] as int).toDouble();
              final ratio = maxBytes > 0 ? (bytes / maxBytes).clamp(0.0, 1.0) : 0.0;
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Container(
                      width: 27, height: 27, alignment: Alignment.center,
                      decoration: BoxDecoration(color: const Color(0xFF16C7B5).withValues(alpha: 0.14), borderRadius: BorderRadius.circular(8)),
                      child: Text('${i + 1}', style: const TextStyle(color: Color(0xFF16C7B5), fontWeight: FontWeight.bold, fontSize: 12)),
                    ),
                    const SizedBox(width: 9),
                    Expanded(child: Text(app['appName'].toString(), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600))),
                    Text(_formatBytes(bytes), style: const TextStyle(color: Color(0xFF16C7B5), fontWeight: FontWeight.bold)),
                  ]),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(value: ratio, minHeight: 6, backgroundColor: const Color(0xFF26364A), valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF16C7B5))),
                  ),
                ]),
              );
            }),
        ],
      ])),
      _card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Expanded(child: Text('APP USAGE DETAILS', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, letterSpacing: 0.4))),
          IconButton(
            tooltip: 'Refresh app usage report',
            onPressed: reportAppUsageLoading ? null : _loadReportAppUsage,
            icon: reportAppUsageLoading
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.refresh),
          ),
          TextButton.icon(onPressed: _downloadCurrentAppUsagePdf,
            icon: const Icon(Icons.picture_as_pdf_outlined), label: const Text('PDF')),
        ]),
        const Text('Per-app download and upload breakdown from Android NetworkStats. Availability depends on Android usage permissions and device support.',
          style: TextStyle(color: Colors.white60, fontSize: 11)),
        const SizedBox(height: 10),
        if (reportAppUsageLoading)
          const Center(child: Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator()))
        else if (reportAppUsageError != null)
          Text(reportAppUsageError == 'USAGE_ACCESS_REQUIRED' || reportAppUsageError == 'ACCESS_DENIED'
              ? 'Grant Usage Access in the Apps tab to view app-by-app reports.'
              : 'App usage statistics are unavailable for this period.',
              style: const TextStyle(color: Colors.orangeAccent, fontSize: 12))
        else if (reportAppUsage.isEmpty || reportAppUsage.every((a) => ((a['totalBytes'] as num?)?.toInt() ?? 0) == 0))
          const Text('No app data usage was reported for this period.', style: TextStyle(color: Colors.white60, fontSize: 12))
        else
          ...reportAppUsage.where((a) => ((a['totalBytes'] as num?)?.toInt() ?? 0) > 0).take(10).map((app) {
            final rx = (app['rxBytes'] as num?)?.toDouble() ?? 0;
            final tx = (app['txBytes'] as num?)?.toDouble() ?? 0;
            final total = rx + tx;
            final maxBytes = reportAppUsage.fold<double>(1, (m, item) {
              final v = (item['totalBytes'] as num?)?.toDouble() ?? 0;
              return m > v ? m : v;
            });
            return Padding(padding: const EdgeInsets.only(bottom: 13),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text(app['appName']?.toString() ?? 'Unknown app',
                    maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600))),
                  Text(_formatReportBytes(total),
                    style: const TextStyle(color: Color(0xFF16C7B5), fontWeight: FontWeight.bold)),
                ]),
                const SizedBox(height: 5),
                ClipRRect(borderRadius: BorderRadius.circular(5),
                  child: LinearProgressIndicator(value: (total / maxBytes).clamp(0.0, 1.0),
                    minHeight: 6, backgroundColor: const Color(0xFF26364A),
                    valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF16C7B5)))),
                const SizedBox(height: 4),
                Text('Received ${_formatReportBytes(rx)}  •  Sent ${_formatReportBytes(tx)}',
                  style: const TextStyle(color: Colors.white54, fontSize: 10)),
              ]));
          }),
      ])),
      const Padding(
        padding: EdgeInsets.fromLTRB(18, 4, 18, 14),
        child: Text(
          'Reports use records saved while DataWatch monitoring and required Android permissions are active. Missing monitoring periods cannot be reconstructed, and app-level historical breakdowns are not available unless Android usage data was collected for that period.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.white54, fontSize: 11),
        ),
      ),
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
          const Text(
          'How to use: enter the amount of mobile data used and the time it took. The calculator estimates speed, time per MB and cost using the tariff you entered in Settings.',
          style: TextStyle(color: Colors.grey, fontSize: 12),
        ),
        const SizedBox(height: 10),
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

  Widget _settings() {
    Widget section(String title, IconData icon, List<Widget> children) {
      return Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFF111C2D),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFF26364B)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFF16C7B5).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(icon, color: const Color(0xFF16C7B5), size: 19),
              ),
              const SizedBox(width: 10),
              Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            ]),
            const SizedBox(height: 14),
            ...children,
          ],
        ),
      );
    }

    InputDecoration fieldDecoration(String label, String hint) => InputDecoration(
      labelText: label,
      hintText: hint,
      filled: true,
      fillColor: const Color(0xFF0B1422),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFF34465D)),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
    );

    Widget balanceTile(String label, String value, IconData icon) => Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF0B1422),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(children: [
        Icon(icon, color: const Color(0xFF16C7B5), size: 20),
        const SizedBox(width: 10),
        Expanded(child: Text(label, style: const TextStyle(color: Colors.white70))),
        const SizedBox(width: 8),
        Flexible(child: Text(value, textAlign: TextAlign.end,
          style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white))),
      ]),
    );

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        margin: const EdgeInsets.all(12),
        padding: const EdgeInsets.all(19),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF123B50), Color(0xFF17213A)],
            begin: Alignment.topLeft, end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(19),
          border: Border.all(color: const Color(0xFF287D83)),
        ),
        child: const Row(children: [
          CircleAvatar(
            radius: 23, backgroundColor: Color(0x3325D8C4),
            child: Icon(Icons.settings_rounded, color: Color(0xFF65E6D7), size: 24),
          ),
          SizedBox(width: 13),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('APP SETTINGS', style: TextStyle(
              color: Color(0xFF9EDBD7), fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 1)),
            SizedBox(height: 4),
            Text('Control centre', style: TextStyle(
              color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800)),
            SizedBox(height: 3),
            Text('Network, balances, bundle and tariff preferences.',
              style: TextStyle(color: Colors.white60, fontSize: 11)),
          ])),
        ]),
      ),
      _card(Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Settings', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 21)),
          const SizedBox(height: 4),
          const Text('Manage your network, balances and charging rates.',
            style: TextStyle(color: Colors.white60, fontSize: 12)),
          const SizedBox(height: 16),

          section('Network & SIM', Icons.sim_card_outlined, [
            _row('Detected network', network),
            _row('Signal strength', signalStatus),
            _row('Active SIMs', simCount.toString()),
            _row('Default data SIM', dataSim),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _refreshNetwork,
              icon: const Icon(Icons.refresh),
              label: const Text('Refresh network detection'),
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFF16C7B5),
                minimumSize: const Size(double.infinity, 44),
                side: const BorderSide(color: Color(0xFF16C7B5)),
              ),
            ),
          ]),

          section('Network, bundle & tariffs', Icons.tune, [
            TextField(
              controller: priceController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: fieldDecoration('Bundle price (₦)', 'e.g. 1000'),
            ),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(child: TextField(
                controller: sizeController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: fieldDecoration('Bundle size', bundleSizeUnit == 'GB' ? 'e.g. 2' : 'e.g. 2048'),
              )),
              const SizedBox(width: 10),
              SizedBox(width: 100, child: DropdownButtonFormField<String>(
                initialValue: bundleSizeUnit,
                isExpanded: true,
                decoration: fieldDecoration('Unit', ''),
                items: const [
                  DropdownMenuItem(value: 'MB', child: Text('MB')),
                  DropdownMenuItem(value: 'GB', child: Text('GB')),
                ],
                onChanged: (value) {
                  if (value == null || value == bundleSizeUnit) return;
                  final current = double.tryParse(sizeController.text) ?? 0;
                  final mbValue = bundleSizeUnit == 'GB' ? current * 1024 : current;
                  setState(() {
                    bundleSizeUnit = value;
                    sizeController.text = (value == 'GB' ? mbValue / 1024 : mbValue).toStringAsFixed(2);
                  });
                },
              )),
            ]),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: balanceMode,
              isExpanded: true,
              decoration: fieldDecoration('Balance calculation source', ''),
              items: const [
                DropdownMenuItem(value: 'Manual', child: Text('Manual values')),
                DropdownMenuItem(value: 'Automatic', child: Text('Automatic network values')),
              ],
              onChanged: (value) async {
                final selected = value ?? 'Manual';
                setState(() => balanceMode = selected);
                final prefs = await SharedPreferences.getInstance();
                await prefs.setString('balance_mode', selected);
                if (selected == 'Automatic') await _refreshBalances();
              },
            ),
            if (balanceMode == 'Manual') ...[
              const SizedBox(height: 12),
              TextField(
                controller: airtimeController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: fieldDecoration('Starting airtime balance (₦)', 'Enter your current airtime'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: dataBalanceController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: fieldDecoration('Remaining data (MB)', 'Enter remaining data in MB'),
              ),
            ],
            const Divider(height: 24),
            const Text('Live network balances', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            const Text('Request your current balances directly from your mobile operator. The app displays a value only when it can identify the returned amount.',
              style: TextStyle(color: Colors.white60, fontSize: 12)),
            const SizedBox(height: 12),
            balanceTile('Airtime balance', airtimeBalanceDisplay, Icons.phone_android),
            balanceTile('Data balance', dataBalanceDisplay, Icons.wifi),
            if (balanceLoading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Row(children: [
                  SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                  SizedBox(width: 10),
                  Text('Contacting your network…', style: TextStyle(color: Colors.white70)),
                ]),
              ),
            Row(children: [
              Expanded(child: ElevatedButton.icon(
                onPressed: balanceLoading ? null : _checkAirtimeBalance,
                icon: const Icon(Icons.phone_in_talk_outlined, size: 18),
                label: const Text('Check airtime'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF16C7B5),
                  foregroundColor: Colors.black,
                  minimumSize: const Size(0, 44),
                ),
              )),
              const SizedBox(width: 10),
              Expanded(child: OutlinedButton.icon(
                onPressed: balanceLoading ? null : _checkDataBalance,
                icon: const Icon(Icons.data_usage, size: 18),
                label: const Text('Check data'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF16C7B5),
                  minimumSize: const Size(0, 44),
                  side: const BorderSide(color: Color(0xFF16C7B5)),
                ),
              )),
            ]),
            const SizedBox(height: 8),
            Text('Last detected network: $network. Airtime checks use the default voice SIM; data checks use the default data SIM.',
              style: const TextStyle(color: Colors.white54, fontSize: 11)),
            const Divider(height: 24),
            const Text('Call tariff', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text('Detected or selected rate for $network (kobo per second).',
              style: const TextStyle(color: Colors.white60, fontSize: 12)),
            const SizedBox(height: 8),
            DropdownButtonFormField<double>(
              initialValue: const [11, 12, 15, 18, 20, 22, 25, 30, 33, 35, 40, 45, 50, 60, 75, 100, 150, 200, 300]
                  .contains(double.tryParse(voiceController.text))
                  ? double.tryParse(voiceController.text) : null,
              isExpanded: true,
              decoration: fieldDecoration('Common call rates', 'Select a rate'),
              items: const [11, 12, 15, 18, 20, 22, 25, 30, 33, 35, 40, 45, 50, 60, 75, 100, 150, 200, 300]
                  .map((rate) => DropdownMenuItem<double>(value: rate.toDouble(), child: Text('$rate kobo/sec'))).toList(),
              onChanged: (value) { if (value != null) setState(() => voiceController.text = value.toStringAsFixed(2)); },
            ),
            const SizedBox(height: 10),
            TextField(
              controller: voiceController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: fieldDecoration('Custom call rate (kobo/sec)', 'Enter the rate from your operator'),
            ),
            const Divider(height: 24),
            const Text('Mobile data tariff', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text('Out-of-bundle rate for $network (₦ per MB).',
              style: const TextStyle(color: Colors.white60, fontSize: 12)),
            const SizedBox(height: 8),
            DropdownButtonFormField<double>(
              initialValue: const [1, 1.5, 2, 2.5, 3, 3.07, 3.5, 4, 4.5, 4.6, 5, 6, 7.5, 10, 12, 15, 20, 25, 30, 40, 50, 75, 100]
                  .contains(double.tryParse(paygDataRateController.text))
                  ? double.tryParse(paygDataRateController.text) : null,
              isExpanded: true,
              decoration: fieldDecoration('Common data rates', 'Select a rate'),
              items: const [1, 1.5, 2, 2.5, 3, 3.07, 3.5, 4, 4.5, 4.6, 5, 6, 7.5, 10, 12, 15, 20, 25, 30, 40, 50, 75, 100]
                  .map((rate) => DropdownMenuItem<double>(
                    value: rate.toDouble(),
                    child: Text('₦${rate.toStringAsFixed(rate == rate.roundToDouble() ? 0 : 2)} / MB'),
                  )).toList(),
              onChanged: (value) { if (value != null) setState(() => paygDataRateController.text = value.toString()); },
            ),
            const SizedBox(height: 10),
            TextField(
              controller: paygDataRateController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: fieldDecoration('Custom data rate (₦/MB)', 'Enter the rate from your operator'),
            ),
            const SizedBox(height: 8),
            const Text('This rate applies when your bundle is exhausted or your operator confirms out-of-bundle charging. Bundle pricing is calculated separately.',
              style: TextStyle(color: Colors.orangeAccent, fontSize: 11)),
          ]),

          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _saveSettings,
              icon: const Icon(Icons.save_outlined),
              label: const Text('Save all settings'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF16C7B5),
                foregroundColor: Colors.black,
                minimumSize: const Size(double.infinity, 50),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ),
          const SizedBox(height: 8),
          const Center(child: Text('Network and SIM detection are automatic.',
            style: TextStyle(color: Colors.white54, fontSize: 11))),
          const SizedBox(height: 14),
          const RemoveAdsPanel(),
          const BusinessAdvertisingPanel(),
        ],
      )),
    ]);
  }
}
