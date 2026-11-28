import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import '../../config/app_config.dart';
import '../../services/ad_service.dart';

class GriotBannerAd extends StatefulWidget {
  const GriotBannerAd({super.key});
  @override
  State<GriotBannerAd> createState() => _GriotBannerAdState();
}

class _GriotBannerAdState extends State<GriotBannerAd> {
  BannerAd? _ad;
  @override
  void initState() { super.initState(); AdService.instance.addListener(_refresh); _refresh(); }
  void _refresh() {
    if (!mounted || !AdService.instance.canRequestAds || _ad != null) return;
    final ad = BannerAd(
      adUnitId: AppConfig.bannerAdUnitId,
      size: AdSize.banner,
      request: const AdRequest(),
      listener: BannerAdListener(onAdFailedToLoad: (ad, error) { ad.dispose(); if (mounted) setState(() => _ad = null); }),
    );
    setState(() => _ad = ad);
    ad.load();
  }
  @override
  void dispose() { AdService.instance.removeListener(_refresh); _ad?.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    final ad = _ad;
    if (!AdService.instance.canRequestAds || ad == null) return const SizedBox.shrink();
    return SizedBox(width: ad.size.width.toDouble(), height: ad.size.height.toDouble(), child: AdWidget(ad: ad));
  }
}
