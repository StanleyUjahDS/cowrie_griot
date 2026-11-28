import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import '../config/app_config.dart';

enum RewardedAdResult { rewarded, dismissed, failedToShow, unavailable, disabled }

/// Single owner for Google Mobile Ads initialization, consent, and rewarded ads.
/// AdMob mediation is configured and managed in the AdMob console.
class AdService extends ChangeNotifier {
  AdService._internal();
  static final AdService instance = AdService._internal();
  RewardedAd? _rewardedAd;
  bool _rewardedReady = false;
  bool _loading = false;
  bool _canRequestAds = false;
  bool _initialized = false;
  Completer<RewardedAdResult>? _result;
  bool get canRequestAds => AppConfig.adsEnabled && _canRequestAds;
  bool get isRewardedAdAvailable => _rewardedReady;

  Future<void> initialize() async {
    if (!AppConfig.adsEnabled || _initialized) return;
    if (!await _requestConsent()) return;
    await MobileAds.instance.initialize();
    _initialized = true;
    _canRequestAds = true;
    notifyListeners();
    loadRewardedAd();
  }

  Future<bool> _requestConsent() async {
    final info = ConsentInformation.instance;
    final done = Completer<void>();
    info.requestConsentInfoUpdate(ConsentRequestParameters(), () => done.complete(), (error) {
      debugPrint('AdMob consent update failed: ${error.message}');
      if (!done.isCompleted) done.complete();
    });
    await done.future;
    try {
      await ConsentForm.loadAndShowConsentFormIfRequired((error) {
        if (error != null) debugPrint('AdMob consent form failed: ${error.message}');
      });
      return await info.canRequestAds();
    } catch (error) {
      debugPrint('AdMob consent flow failed: $error');
      return false;
    }
  }

  void openAdInspector() {
    if (!canRequestAds) return;
    MobileAds.instance.openAdInspector((error) {
      if (error != null) debugPrint('AdMob inspector error: ${error.message}');
    });
  }

  void loadRewardedAd() {
    if (!canRequestAds || _loading || _rewardedReady) return;
    _loading = true;
    RewardedAd.load(
      adUnitId: AppConfig.rewardedAdUnitId,
      request: const AdRequest(),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (ad) {
          _rewardedAd = ad;
          _rewardedReady = true;
          _loading = false;
          notifyListeners();
        },
        onAdFailedToLoad: (error) {
          _rewardedAd = null;
          _rewardedReady = false;
          _loading = false;
          debugPrint('AdMob rewarded failed to load: $error');
          notifyListeners();
        },
      ),
    );
  }

  Future<RewardedAdResult> showRewardedAd() async {
    if (!AppConfig.adsEnabled) return RewardedAdResult.disabled;
    final ad = _rewardedAd;
    if (!canRequestAds || ad == null || _result != null) {
      loadRewardedAd();
      return RewardedAdResult.unavailable;
    }
    final completer = Completer<RewardedAdResult>();
    _result = completer;
    _rewardedAd = null;
    _rewardedReady = false;
    var earned = false;
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        _finish(earned ? RewardedAdResult.rewarded : RewardedAdResult.dismissed);
      },
      onAdFailedToShowFullScreenContent: (ad, _) {
        ad.dispose();
        _finish(RewardedAdResult.failedToShow);
      },
    );
    ad.show(onUserEarnedReward: (_, _) => earned = true);
    return completer.future;
  }

  void _finish(RewardedAdResult result) {
    final pending = _result;
    _result = null;
    if (pending != null && !pending.isCompleted) pending.complete(result);
    notifyListeners();
    loadRewardedAd();
  }

  @override
  void dispose() {
    _rewardedAd?.dispose();
    super.dispose();
  }
}
