import 'dart:async';

import 'package:bricknova_engine/bricknova_engine.dart';
import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

/// AdMob wrapper implementing the fair-ad policy (spec 11):
/// - rewarded ads only when the player chooses one (extra ball after a loss),
/// - interstitials ONLY after a win, never before level 5, at most one per
///   [interstitialEveryN] levels, minimum [interstitialMinGapS] apart,
/// - every failure degrades to a no-op (offline QA checklist).
class AdsService {
  InterstitialAd? _interstitial;
  RewardedAd? _rewarded;
  DateTime _lastInterstitialAt = DateTime.fromMillisecondsSinceEpoch(0);
  int _levelsSinceInterstitial = 0;
  bool initialized = false;

  static const _interstitialId =
      'ca-app-pub-3940256099942544/1033173712'; // AdMob TEST id
  static const _rewardedId =
      'ca-app-pub-3940256099942544/5224354917'; // AdMob TEST id
  // ^ Replace with your own AdMob unit ids before publishing (README).

  Future<void> init() async {
    try {
      await MobileAds.instance.initialize();
      initialized = true;
    } catch (e) {
      initialized = false; // no ads, game fully playable
    }
  }

  /// Track level progression; call at level end. Returns true if an
  /// interstitial may be shown now (after a WIN only).
  bool shouldShowInterstitial({required bool won, required int levelNumber}) {
    _levelsSinceInterstitial++;
    if (!initialized) return false;
    if (!won) return false; // never after a loss
    if (levelNumber < interstitialFirstLevel) return false;
    if (_levelsSinceInterstitial < interstitialEveryN) return false;
    final gap = DateTime.now().difference(_lastInterstitialAt).inSeconds;
    if (gap < interstitialMinGapS) return false;
    return _interstitial != null;
  }

  void prepareInterstitial() {
    if (!initialized) return;
    InterstitialAd.load(
      adUnitId: _interstitialId,
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) => _interstitial = ad,
        onAdFailedToLoad: (_) => _interstitial = null,
      ),
    );
  }

  /// Show the interstitial (only after calling shouldShowInterstitial).
  void showInterstitial() {
    final ad = _interstitial;
    if (ad == null) return;
    _levelsSinceInterstitial = 0;
    _lastInterstitialAt = DateTime.now();
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (a) {
        a.dispose();
        prepareInterstitial();
      },
      onAdFailedToShowFullScreenContent: (a, _) {
        a.dispose();
        prepareInterstitial();
      },
    );
    ad.show();
  }

  /// Load a rewarded ad (for the optional "extra ball" offer after a loss).
  void prepareRewarded() {
    if (!initialized) return;
    RewardedAd.load(
      adUnitId: _rewardedId,
      request: const AdRequest(),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (ad) => _rewarded = ad,
        onAdFailedToLoad: (_) => _rewarded = null,
      ),
    );
  }

  /// Show the rewarded ad. [onReward] fires only if the ad completed.
  void showRewarded({
    required void Function() onReward,
    required VoidCallback onDone,
  }) {
    final ad = _rewarded;
    if (ad == null) {
      onDone();
      return;
    }
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (a) {
        a.dispose();
        prepareRewarded();
        onDone();
      },
      onAdFailedToShowFullScreenContent: (a, _) {
        a.dispose();
        prepareRewarded();
        onDone();
      },
    );
    ad.show(onUserEarnedReward: (_, __) => onReward());
  }

  bool get rewardedReady => _rewarded != null;
}
