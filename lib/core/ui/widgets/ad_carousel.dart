import 'dart:async';
import 'package:flutter/material.dart';
import '../../config/app_config.dart';
import '../../services/ad_service.dart';
import 'branded_native_ad_card.dart';

enum CarouselItemType { ad, feature }

class CarouselItem {
  final CarouselItemType type;
  final String? title;
  final String? subtitle;
  final IconData? icon;
  final VoidCallback? onTap;

  CarouselItem({
    required this.type,
    this.title,
    this.subtitle,
    this.icon,
    this.onTap,
  });
}

class GriotAdCarousel extends StatefulWidget {
  final List<CarouselItem> items;
  final double height;
  final Duration autoSwipeDuration;
  final String adPlacement;

  const GriotAdCarousel({
    super.key,
    required this.items,
    this.height = 420,
    this.autoSwipeDuration = const Duration(seconds: 6),
    this.adPlacement = 'Griot discovery',
  });

  @override
  State<GriotAdCarousel> createState() => _GriotAdCarouselState();
}

class _GriotAdCarouselState extends State<GriotAdCarousel> {
  final PageController _pageController = PageController(viewportFraction: 1);
  Timer? _autoSwipeTimer;
  int _currentPage = 0;

  List<CarouselItem> get _displayItems =>
      AppConfig.adsEnabled && AdService.instance.canRequestAds
      ? widget.items
      : widget.items.where((item) => item.type != CarouselItemType.ad).toList();

  @override
  void initState() {
    super.initState();
    AdService.instance.addListener(_onAdsReady);
    _startAutoSwipe();
  }

  void _onAdsReady() {
    if (!mounted || !AdService.instance.canRequestAds) return;
    setState(() {});
  }

  @override
  void dispose() {
    AdService.instance.removeListener(_onAdsReady);
    _stopAutoSwipe();
    _pageController.dispose();
    super.dispose();
  }

  void _startAutoSwipe() {
    _autoSwipeTimer?.cancel();
    _autoSwipeTimer = Timer.periodic(widget.autoSwipeDuration, (timer) {
      final items = _displayItems;
      if (_pageController.hasClients && items.isNotEmpty) {
        final nextPage = (_pageController.page?.round() ?? _currentPage) + 1;
        _pageController.animateToPage(
          nextPage % items.length,
          duration: const Duration(milliseconds: 800),
          curve: Curves.easeInOutCubic,
        );
      }
    });
  }

  void _stopAutoSwipe() {
    _autoSwipeTimer?.cancel();
  }

  @override
  Widget build(BuildContext context) {
    final items = _displayItems;
    if (items.isEmpty) return const SizedBox.shrink();

    return SizedBox(
      height: widget.height,
      child: Column(
        children: [
          Expanded(
            child: GestureDetector(
              onPanDown: (_) => _stopAutoSwipe(),
              onPanCancel: () => _startAutoSwipe(),
              onPanEnd: (_) => _startAutoSwipe(),
              child: PageView.builder(
                controller: _pageController,
                itemCount: items.length,
                physics: const BouncingScrollPhysics(),
                onPageChanged: (index) {
                  if (mounted) setState(() => _currentPage = index);
                },
                itemBuilder: (context, index) {
                  final item = items[index];

                  if (item.type == CarouselItemType.ad) {
                    return _buildAdSlide(index);
                  }

                  return _buildFeatureSlide(item);
                },
              ),
            ),
          ),
          _buildPageIndicator(items.length),
        ],
      ),
    );
  }

  Widget _buildPageIndicator(int count) {
    final colors = Theme.of(context).colorScheme;
    return SizedBox(
      height: 24,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: List.generate(count, (index) {
          final selected = index == _currentPage;
          return AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
            width: selected ? 18 : 6,
            height: 6,
            margin: const EdgeInsets.symmetric(horizontal: 3),
            decoration: BoxDecoration(
              color: selected
                  ? colors.primary
                  : colors.onSurfaceVariant.withValues(alpha: 0.3),
              borderRadius: BorderRadius.circular(10),
            ),
          );
        }),
      ),
    );
  }

  Widget _buildAdSlide(int index) {
    // Keep ads inside the same rounded, padded card as the surrounding
    // Wallet/Game/Camp surfaces. The native creative gets a bounded height so
    // its header and media never overflow the carousel viewport.
    return BrandedNativeAdCard(
      key: ValueKey('levelplay-carousel-native-$index'),
      placement: widget.adPlacement,
      compact: true,
      height: (widget.height - 98).clamp(190.0, 320.0),
    );
  }

  Widget _buildFeatureSlide(CarouselItem item) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final textTheme = theme.textTheme;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(24)),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: item.onTap,
          borderRadius: BorderRadius.circular(22),
          child: Ink(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  colorScheme.primary,
                  colorScheme.primary.withValues(alpha: 0.92),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(22),
            ),
            child: Stack(
              children: [
                // Branded Background Element (Subtle logo peek)
                Positioned(
                  right: -30,
                  bottom: -20,
                  child: Opacity(
                    opacity: 0.12,
                    child: Image.asset(
                      'assets/cowrie_images/Cowrie5.png',
                      width: 150,
                      fit: BoxFit.contain,
                    ),
                  ),
                ),

                // Content
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 20,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                'FEATURE',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: textTheme.labelSmall?.copyWith(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 1.2,
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              item.title ?? '',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.titleLarge?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                                fontSize: 22,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              item.subtitle ?? '',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.bodyMedium?.copyWith(
                                color: Colors.white.withValues(alpha: 0.85),
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: const BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          item.icon,
                          size: 28,
                          color: colorScheme.primary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
