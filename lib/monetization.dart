import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:http/http.dart' as http;
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

/// Advertising and purchase configuration is supplied at build time.
/// Nothing serves ads or accepts purchases unless the required production
/// identifiers and explicit ENABLE_ADS=true flag are supplied.
class DataWatchMonetization {
  static const bool enabled =
      bool.fromEnvironment('ENABLE_ADS', defaultValue: false);
  static const String appId = String.fromEnvironment('ADMOB_APP_ID');
  static const String bannerId = String.fromEnvironment('ADMOB_BANNER_ID');
  static const String interstitialId =
      String.fromEnvironment('ADMOB_INTERSTITIAL_ID');
  static const String rewardedId = String.fromEnvironment('ADMOB_REWARDED_ID');
  static const String sponsorFeedUrl =
      String.fromEnvironment('SPONSOR_FEED_URL');
  static const String removeAdsProductId =
      String.fromEnvironment('REMOVE_ADS_PRODUCT_ID');
  static const String purchaseVerifyUrl =
      String.fromEnvironment('PURCHASE_VERIFY_URL');

  static bool _consentAllowsAds = false;
  static bool _privacyOptionsRequired = false;
  static bool get adsConfigured =>
      enabled &&
      _consentAllowsAds &&
      _validAdUnit(bannerId) &&
      _validAdUnit(interstitialId) &&
      _validAdUnit(rewardedId) &&
      appId.startsWith('ca-app-pub-') &&
      appId.contains('~');

  static bool _validAdUnit(String value) =>
      value.startsWith('ca-app-pub-') && value.contains('/');

  static Future<void> initialize() async {
    final savedPrefs = await SharedPreferences.getInstance();
    adsRemoved.value = savedPrefs.getBool('datawatch_remove_ads') ?? false;
    if (!enabled ||
        !_validAdUnit(bannerId) ||
        !_validAdUnit(interstitialId) ||
        !_validAdUnit(rewardedId) ||
        !appId.startsWith('ca-app-pub-') ||
        !appId.contains('~')) return;

    final completed = Completer<void>();
    Future<void> finishConsentFlow() async {
      try {
        _consentAllowsAds =
            await ConsentInformation.instance.canRequestAds();
        _privacyOptionsRequired =
            await ConsentInformation.instance.getPrivacyOptionsRequirementStatus() ==
                PrivacyOptionsRequirementStatus.required;
        if (_consentAllowsAds) await MobileAds.instance.initialize();
      } catch (_) {
        _consentAllowsAds = false;
        _privacyOptionsRequired = false;
      } finally {
        if (!completed.isCompleted) completed.complete();
      }
    }

    ConsentInformation.instance.requestConsentInfoUpdate(
      ConsentRequestParameters(),
      () async {
        ConsentForm.loadAndShowConsentFormIfRequired((error) async {
          await finishConsentFlow();
        });
      },
      (error) async {
        // Previously collected consent may still permit ad requests.
        await finishConsentFlow();
      },
    );
    await completed.future.timeout(const Duration(seconds: 15),
        onTimeout: () {});
  }

  static bool get privacyOptionsRequired => _privacyOptionsRequired;

  static Future<void> showPrivacyOptions() async {
    if (!_privacyOptionsRequired) return;
    ConsentForm.showPrivacyOptionsForm((error) async {
      _consentAllowsAds = await ConsentInformation.instance.canRequestAds();
    });
  }

  static final ValueNotifier<bool> adsRemoved = ValueNotifier(false);
  static int _navigationCount = 0;
  static InterstitialAd? _interstitial;
  static bool _interstitialLoading = false;

  static Future<bool> _isAdFree() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool('datawatch_remove_ads') == true) return true;
    final until = prefs.getInt('datawatch_reward_ad_free_until') ?? 0;
    return until > DateTime.now().millisecondsSinceEpoch;
  }

  static Future<void> maybeShowInterstitial() async {
    if (!adsConfigured || await _isAdFree()) return;
    _navigationCount++;
    if (_navigationCount < 6 || _interstitialLoading) return;
    final prefs = await SharedPreferences.getInstance();
    final last = prefs.getInt('datawatch_last_interstitial_ms') ?? 0;
    if (DateTime.now().millisecondsSinceEpoch - last <
        const Duration(minutes: 10).inMilliseconds) return;
    _navigationCount = 0;
    _interstitialLoading = true;
    await InterstitialAd.load(
      adUnitId: interstitialId,
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          _interstitialLoading = false;
          _interstitial = ad;
          ad.fullScreenContentCallback = FullScreenContentCallback(
            onAdDismissedFullScreenContent: (value) {
              value.dispose();
              _interstitial = null;
            },
            onAdFailedToShowFullScreenContent: (value, error) {
              value.dispose();
              _interstitial = null;
            },
          );
          ad.show();
          prefs.setInt('datawatch_last_interstitial_ms',
              DateTime.now().millisecondsSinceEpoch);
        },
        onAdFailedToLoad: (_) {
          _interstitialLoading = false;
          _interstitial?.dispose();
          _interstitial = null;
        },
      ),
    );
  }

  static Future<void> showRewarded({
    required VoidCallback onReward,
  }) async {
    if (!adsConfigured || await _isAdFree()) return;
    await RewardedAd.load(
      adUnitId: rewardedId,
      request: const AdRequest(),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (ad) {
          ad.fullScreenContentCallback = FullScreenContentCallback(
            onAdDismissedFullScreenContent: (value) => value.dispose(),
            onAdFailedToShowFullScreenContent: (value, error) =>
                value.dispose(),
          );
          ad.show(onUserEarnedReward: (adWithoutView, reward) async {
            final prefs = await SharedPreferences.getInstance();
            await prefs.setInt(
              'datawatch_reward_ad_free_until',
              DateTime.now()
                  .add(const Duration(hours: 24))
                  .millisecondsSinceEpoch,
            );
            onReward();
          });
        },
        onAdFailedToLoad: (_) {},
      ),
    );
  }
}

class DataWatchBanner extends StatefulWidget {
  const DataWatchBanner({super.key});

  @override
  State<DataWatchBanner> createState() => _DataWatchBannerState();
}

class _DataWatchBannerState extends State<DataWatchBanner> {
  BannerAd? _banner;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    DataWatchMonetization.adsRemoved.addListener(_onAdsRemoved);
    _load();
  }

  void _onAdsRemoved() {
    if (!mounted || !DataWatchMonetization.adsRemoved.value) return;
    _banner?.dispose();
    setState(() {
      _banner = null;
      _loaded = false;
    });
  }

  Future<void> _load() async {
    if (!DataWatchMonetization.adsConfigured ||
        DataWatchMonetization.adsRemoved.value) return;
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool('datawatch_remove_ads') == true) return;
    final ad = BannerAd(
      adUnitId: DataWatchMonetization.bannerId,
      size: AdSize.banner,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (value) {
          if (!mounted) {
            value.dispose();
            return;
          }
          setState(() {
            _banner = value as BannerAd;
            _loaded = true;
          });
        },
        onAdFailedToLoad: (value, error) {
          value.dispose();
        },
      ),
    );
    ad.load();
  }

  @override
  void dispose() {
    DataWatchMonetization.adsRemoved.removeListener(_onAdsRemoved);
    _banner?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded || _banner == null) return const SizedBox.shrink();
    return Container(
      alignment: Alignment.center,
      color: const Color(0xFF0B1220),
      width: double.infinity,
      height: _banner!.size.height.toDouble(),
      child: AdWidget(ad: _banner!),
    );
  }
}

/// Purchase is unlocked only after a configured HTTPS backend verifies the
/// Google Play receipt. A client-side purchase callback alone is not trusted.
class RemoveAdsPanel extends StatefulWidget {
  const RemoveAdsPanel({super.key});

  @override
  State<RemoveAdsPanel> createState() => _RemoveAdsPanelState();
}

class _RemoveAdsPanelState extends State<RemoveAdsPanel> {
  final InAppPurchase _store = InAppPurchase.instance;
  StreamSubscription<List<PurchaseDetails>>? _subscription;
  ProductDetails? _product;
  bool _storeAvailable = false;
  bool _busy = false;
  bool _removed = false;
  String _message = 'Remove Ads purchase is not configured yet.';

  bool get _purchaseConfigured =>
      DataWatchMonetization.adsConfigured &&
      DataWatchMonetization.removeAdsProductId.isNotEmpty &&
      Uri.tryParse(DataWatchMonetization.purchaseVerifyUrl)?.scheme == 'https';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    _removed = prefs.getBool('datawatch_remove_ads') ?? false;
    if (_purchaseConfigured) {
      _subscription = _store.purchaseStream.listen(
        _onPurchases,
        onError: (_) {
          if (mounted) setState(() => _message = 'Purchase service unavailable.');
        },
      );
      _storeAvailable = await _store.isAvailable();
      if (_storeAvailable) {
        final response = await _store.queryProductDetails(
            {DataWatchMonetization.removeAdsProductId});
        if (response.productDetails.isNotEmpty) {
          _product = response.productDetails.first;
          _message = 'One-time purchase: ${_product!.price}';
        } else {
          _message = 'Remove Ads product is not published in Google Play yet.';
        }
      } else {
        _message = 'Google Play billing is unavailable on this device.';
      }
    }
    if (mounted) setState(() {});
  }

  Future<bool> _verify(PurchaseDetails purchase) async {
    final uri = Uri.tryParse(DataWatchMonetization.purchaseVerifyUrl);
    if (uri == null || uri.scheme != 'https') return false;
    try {
      final response = await http.post(
        uri,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'packageName': 'com.datawatch.ng',
          'productId': purchase.productID,
          'purchaseId': purchase.purchaseID,
          'verificationSource': purchase.verificationData.source,
          'serverVerificationData':
              purchase.verificationData.serverVerificationData,
        }),
      );
      if (response.statusCode != 200) return false;
      final result = jsonDecode(response.body);
      return result is Map && result['valid'] == true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _onPurchases(List<PurchaseDetails> purchases) async {
    for (final purchase in purchases) {
      if (purchase.productID != DataWatchMonetization.removeAdsProductId) {
        continue;
      }
      if (purchase.status == PurchaseStatus.purchased ||
          purchase.status == PurchaseStatus.restored) {
        final valid = await _verify(purchase);
        if (valid) {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setBool('datawatch_remove_ads', true);
          DataWatchMonetization.adsRemoved.value = true;
          if (mounted) {
            setState(() {
              _removed = true;
              _message = 'Ads removed on this device.';
            });
          }
        } else if (mounted) {
          setState(() => _message =
              'Purchase received; secure verification is pending or unavailable. Ads remain enabled.');
        }
      } else if (purchase.status == PurchaseStatus.error && mounted) {
        setState(() => _message = 'Purchase could not be completed.');
      }
      if (purchase.pendingCompletePurchase) {
        await _store.completePurchase(purchase);
      }
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _buy() async {
    if (_product == null || _busy || _removed) return;
    setState(() => _busy = true);
    final ok = await _store.buyNonConsumable(
      purchaseParam: PurchaseParam(productDetails: _product!),
    );
    if (!ok && mounted) {
      setState(() {
        _busy = false;
        _message = 'Google Play could not start the purchase.';
      });
    }
  }

  Future<void> _restore() async {
    if (!_purchaseConfigured || !_storeAvailable || _busy) return;
    setState(() => _busy = true);
    await _store.restorePurchases();
    if (mounted) setState(() => _busy = false);
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      color: const Color(0xFF151F30),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Support DataWatchNG',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            const Text(
              'Advertising helps support the free app. The one-time Remove Ads purchase removes banner, interstitial, rewarded and sponsored business ads. You can also watch an optional ad to pause interstitial ads for 24 hours.',
              style: TextStyle(color: Colors.white70, fontSize: 12),
            ),
            const SizedBox(height: 10),
            if (DataWatchMonetization.adsConfigured)
              OutlinedButton.icon(
                onPressed: _removed
                    ? null
                    : () async {
                        await DataWatchMonetization.showRewarded(onReward: () {
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content: Text(
                                      'Reward unlocked: interstitial ads paused for 24 hours.')),
                            );
                          }
                        });
                      },
                icon: const Icon(Icons.play_circle_outline),
                label: const Text('Watch an optional ad'),
              ),
            const Divider(),
            const Text('Remove Ads — one-time purchase',
                style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            Text(_removed ? 'Ads have been removed.' : _message,
                style: const TextStyle(color: Colors.white70, fontSize: 12)),
            if (!_removed && _product != null)
              ElevatedButton(
                onPressed: _busy ? null : _buy,
                child: Text(_busy ? 'Please wait…' : 'Remove Ads • ${_product!.price}'),
              ),
            if (!_removed && _purchaseConfigured)
              TextButton(
                onPressed: _busy ? null : _restore,
                child: const Text('Restore purchase'),
              ),
            if (DataWatchMonetization.privacyOptionsRequired)
              TextButton(
                onPressed: DataWatchMonetization.showPrivacyOptions,
                child: const Text('Advertising privacy options'),
              ),
          ],
        ),
      ),
    );
  }
}

/// A remote feed lets ELoCAM approve, schedule and remove sponsored campaigns
/// without shipping a new APK. Each item must be marked active by the feed.
class SponsoredBusinessFeed extends StatefulWidget {
  const SponsoredBusinessFeed({super.key});

  @override
  State<SponsoredBusinessFeed> createState() => _SponsoredBusinessFeedState();
}

class _SponsoredBusinessFeedState extends State<SponsoredBusinessFeed> {
  late final Future<List<Map<String, dynamic>>> _campaigns = _loadCampaigns();

  Future<List<Map<String, dynamic>>> _loadCampaigns() async {
    final uri = Uri.tryParse(DataWatchMonetization.sponsorFeedUrl);
    if (uri == null || uri.scheme != 'https') return [];
    try {
      final response = await http.get(uri).timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) return [];
      final decoded = jsonDecode(response.body);
      if (decoded is! List) return [];
      return decoded
          .whereType<Map>()
          .where((item) =>
              item['active'] == true &&
              (item['headline']?.toString().isNotEmpty ?? false))
          .take(3)
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
    } catch (_) {
      return [];
    }
  }

  @override
  void initState() {
    super.initState();
    DataWatchMonetization.adsRemoved.addListener(_onAdsRemoved);
  }

  void _onAdsRemoved() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    DataWatchMonetization.adsRemoved.removeListener(_onAdsRemoved);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (DataWatchMonetization.adsRemoved.value) {
      return const SizedBox.shrink();
    }
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _campaigns,
      builder: (context, snapshot) {
        final campaigns = snapshot.data ?? [];
        if (campaigns.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text('Sponsored businesses',
                  style: TextStyle(
                      color: Color(0xFF16C7B5),
                      fontWeight: FontWeight.bold)),
            ),
            ...campaigns.map((campaign) {
              final name = campaign['businessName']?.toString() ?? 'Business';
              final headline = campaign['headline'].toString();
              final description = campaign['description']?.toString() ?? '';
              final image =
                  Uri.tryParse(campaign['imageUrl']?.toString() ?? '');
              final destination =
                  Uri.tryParse(campaign['destinationUrl']?.toString() ?? '');
              return Card(
                color: const Color(0xFF151F30),
                margin: const EdgeInsets.all(12),
                child: ListTile(
                  leading: image != null && image.scheme == 'https'
                      ? Image.network(
                          image.toString(),
                          width: 52,
                          height: 52,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) =>
                              const Icon(Icons.business),
                        )
                      : const Icon(Icons.business),
                  title: Text(headline),
                  subtitle: Text(
                    '$name • $description\nSponsored',
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: const Icon(Icons.open_in_new),
                  onTap: destination != null && destination.scheme == 'https'
                      ? () => launchUrl(destination,
                          mode: LaunchMode.externalApplication)
                      : null,
                ),
              );
            }),
          ],
        );
      },
    );
  }
}

class BusinessAdvertisingPanel extends StatelessWidget {
  const BusinessAdvertisingPanel({super.key});

  @override
  Widget build(BuildContext context) {
    return Card(
      color: const Color(0xFF151F30),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Advertise with DataWatchNG',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
            const SizedBox(height: 6),
            const Text(
              'Business and corporate advertising placements are available by arrangement. Contact ELoCAM for current package options, audience details and pricing.',
              style: TextStyle(color: Colors.white70, fontSize: 12),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => launchUrl(Uri(
                scheme: 'mailto',
                path: 'elocamgroup@gmail.com',
                queryParameters: {
                  'subject': 'DataWatchNG business advertising packages'
                },
              )),
              icon: const Icon(Icons.business_center_outlined),
              label: const Text('Enquire about business packages'),
            ),
          ],
        ),
      ),
    );
  }
}
