import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import '../providers/subscription_provider.dart';
import 'package:flutter/foundation.dart' show kReleaseMode;

class AdBannerWidget extends ConsumerStatefulWidget {
  final double rightPadding;

  const AdBannerWidget({
    super.key,
    this.rightPadding = 0,
  });

  @override
  ConsumerState<AdBannerWidget> createState() => _AdBannerWidgetState();
}

class _AdBannerWidgetState extends ConsumerState<AdBannerWidget> {
  BannerAd? _bannerAd;
  bool _isLoaded = false;
  int? _lastWidth;

  String get _adUnitId {
    if (Platform.isAndroid) {
      if (kReleaseMode) {
        return 'ca-app-pub-4642218723347668/1020741387'; // 你的正式 Android 橫幅 ID
      }
      return 'ca-app-pub-3940256099942544/6300978111'; // Android 測試橫幅 ID
    }
    if (kReleaseMode) {
      return 'ca-app-pub-4642218723347668/9947032266'; // 你的正式 iOS 橫幅 ID
    }
    return 'ca-app-pub-3940256099942544/2934735716'; // Google 官方 iOS 測試橫幅 ID
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _checkAndLoadAd();
  }

  @override
  void didUpdateWidget(covariant AdBannerWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.rightPadding != widget.rightPadding) {
      _checkAndLoadAd();
    }
  }

  void _checkAndLoadAd() {
    if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
      final availableWidth =
          (MediaQuery.sizeOf(context).width - widget.rightPadding).truncate();
      if (_lastWidth != availableWidth && availableWidth > 0) {
        _lastWidth = availableWidth;
        _loadAd(availableWidth);
      }
    }
  }

  Future<void> _loadAd(int width) async {
    final adaptiveSize =
        await AdSize.getCurrentOrientationAnchoredAdaptiveBannerAdSize(width);
    if (!mounted) return;

    final adSize = adaptiveSize ?? AdSize.banner;

    _bannerAd?.dispose();
    _bannerAd = null;
    setState(() => _isLoaded = false);

    final banner = BannerAd(
      adUnitId: _adUnitId,
      request: const AdRequest(),
      size: adSize,
      listener: BannerAdListener(
        onAdLoaded: (ad) {
          if (mounted) setState(() => _isLoaded = true);
        },
        onAdFailedToLoad: (ad, err) {
          ad.dispose();
        },
      ),
    );
    await banner.load();
    if (mounted) {
      _bannerAd = banner;
    } else {
      banner.dispose();
    }
  }

  @override
  void dispose() {
    _bannerAd?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isPro = ref.watch(subscriptionProvider);
    if (isPro || kIsWeb || !_isLoaded || _bannerAd == null) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: EdgeInsets.only(right: widget.rightPadding),
      child: Container(
        color: Theme.of(context).colorScheme.surface,
        width: double.infinity,
        height: _bannerAd!.size.height.toDouble(),
        alignment: Alignment.center,
        child: AdWidget(ad: _bannerAd!),
      ),
    );
  }
}
