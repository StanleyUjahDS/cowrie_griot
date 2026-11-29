import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/ui/widgets/griot_branded_container.dart';
import '../../../core/ui/widgets/griot_avatar.dart';
import '../../../core/ui/widgets/griot_plus_badge.dart';
import '../../../core/ui/widgets/griot_pioneer_badge.dart';
import '../../../core/ui/widgets/griot_owner_badge.dart';
import '../../../core/ui/widgets/branded_native_ad_card.dart';
import '../../../core/theme/app_text.dart';
import '../services/messaging_api_service.dart';
import '../../users/services/user_api_service.dart';
import '../../../core/services/deep_link_service.dart';

/// One scroll contract for Camp surfaces. Keeping the parent physics explicit
/// prevents the feed, profile and reader from feeling like three different
/// apps, especially when pulling to refresh or reaching the list edge.
const ScrollPhysics campScrollPhysics = BouncingScrollPhysics(
  parent: AlwaysScrollableScrollPhysics(),
);

/// Stable, compact view-count wording shared by feed, Camp Profile and the
/// dedicated Tale reader. Keeping zero visible makes the analytics action
/// feel live instead of appearing/disappearing as the first view arrives.
String formatTaleViewCount(int count) {
  final safe = count < 0 ? 0 : count;
  if (safe >= 1000000) {
    return '${(safe / 1000000).toStringAsFixed(safe % 1000000 == 0 ? 0 : 1)}M';
  }
  if (safe >= 1000) {
    return '${(safe / 1000).toStringAsFixed(safe % 1000 == 0 ? 0 : 1)}K';
  }
  return '$safe';
}

/// Shared analytics row used by the feed, Camp Profile and dedicated reader.
/// Keeping the icon, wording and spacing identical makes the card hierarchy
/// predictable while still showing zero views rather than hiding the metric.
class CampTaleViewCount extends StatelessWidget {
  const CampTaleViewCount({super.key, required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          Icons.visibility_outlined,
          size: 15,
          color: colors.onSurfaceVariant,
        ),
        const SizedBox(width: 5),
        Text(
          '${formatTaleViewCount(count)} ${count == 1 ? 'view' : 'views'}',
          style: TextStyle(
            color: colors.onSurfaceVariant,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

/// Shared visual primitives for every Tale surface in Griot Camp.
///
/// Keeping these primitives in one place prevents the public feed, Camp
/// profiles and the dedicated reader from drifting into different card
/// languages as features are added.
class CampTaleCardSurface extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;

  const CampTaleCardSurface({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(16, 14, 16, 16),
    this.margin = const EdgeInsets.only(bottom: 8),
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return GriotBrandedContainer(
      margin: margin,
      padding: padding,
      borderRadius: 18,
      blurSigma: 0,
      // Feed cards previously relied almost entirely on their border, which
      // made adjacent Tales visually merge together. Keep the shared surface
      // treatment, but give it a restrained lift from the page.
      showShadow: true,
      backgroundColor: colors.surface,
      borderGradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          colors.primary.withValues(alpha: .52),
          colors.outlineVariant.withValues(alpha: .22),
          colors.outlineVariant.withValues(alpha: .14),
          colors.primary.withValues(alpha: .44),
        ],
        stops: const [0, .24, .72, 1],
      ),
      child: child,
    );
  }
}

/// Shared repost/quote attribution treatment used by feed, profile and reader.
/// It follows the familiar social pattern: the current author owns the card,
/// while the original creator and source are shown as a compact quoted block.
class CampTaleReshareCard extends StatelessWidget {
  final String label;
  final String sourceAuthorName;
  final String? sourceTaleId;
  final String? sourceAuthorUsername;
  final String? sourceAuthorSubtitle;
  final bool sourceAuthorIsPlus;
  final bool sourceAuthorIsPioneer;
  final String? sourceAuthorAvatarUrl;
  final String sourceText;
  final List<String> sourceMediaUrls;
  final VoidCallback? onAuthorTap;
  final VoidCallback? onSourceTap;
  final Widget Function(BuildContext, List<String>)? mediaBuilder;

  const CampTaleReshareCard({
    super.key,
    this.label = 'Retold from another Tale',
    required this.sourceAuthorName,
    this.sourceTaleId,
    this.sourceAuthorUsername,
    this.sourceAuthorSubtitle,
    this.sourceAuthorIsPlus = false,
    this.sourceAuthorIsPioneer = false,
    this.sourceAuthorAvatarUrl,
    required this.sourceText,
    this.sourceMediaUrls = const [],
    this.onAuthorTap,
    this.onSourceTap,
    this.mediaBuilder,
  });

  @override
  Widget build(BuildContext context) {
    // Older API deployments returned only retell text. Hydrate the canonical
    // source Tale when identity or media is missing so a retell never becomes
    // a text-only orphan card.
    if (sourceTaleId != null &&
        (sourceAuthorName.trim().isEmpty || sourceMediaUrls.isEmpty)) {
      return FutureBuilder<Map<String, dynamic>>(
        future: context.read<MessagingApiService>().getTale(sourceTaleId!),
        builder: (context, snapshot) {
          if (!snapshot.hasData || snapshot.data!.isEmpty) {
            return _buildCard(context);
          }
          final source = snapshot.data!;
          final author = source['author'] is Map
              ? Map<String, dynamic>.from(source['author'] as Map)
              : const <String, dynamic>{};
          final media = <String>[
            if (source['mediaUrl'] != null) source['mediaUrl'].toString(),
            if (source['media_url'] != null) source['media_url'].toString(),
            if (source['mediaUrls'] is List)
              ...(source['mediaUrls'] as List).map((value) => value.toString()),
            if (source['media_urls'] is List)
              ...(source['media_urls'] as List).map(
                (value) => value.toString(),
              ),
          ].where((value) => value.trim().isNotEmpty).toSet().toList();
          return CampTaleReshareCard(
            label: label,
            sourceTaleId: null,
            sourceAuthorName: sourceAuthorName.trim().isEmpty
                ? '${author['displayName'] ?? author['display_name'] ?? source['displayName'] ?? source['display_name'] ?? 'Original creator'}'
                : sourceAuthorName,
            sourceAuthorUsername:
                sourceAuthorUsername ??
                (author['username'] ?? source['username'])?.toString(),
            sourceAuthorIsPlus:
                sourceAuthorIsPlus ||
                author['isPlus'] == true ||
                author['is_plus'] == true,
            sourceAuthorIsPioneer:
                sourceAuthorIsPioneer ||
                author['isPioneer'] == true ||
                author['is_pioneer'] == true,
            sourceAuthorAvatarUrl:
                sourceAuthorAvatarUrl ??
                (author['avatarUrl'] ??
                        author['avatar_url'] ??
                        source['avatarUrl'] ??
                        source['avatar_url'])
                    ?.toString(),
            sourceText: sourceText,
            sourceMediaUrls: sourceMediaUrls.isEmpty ? media : sourceMediaUrls,
            onAuthorTap: onAuthorTap,
            onSourceTap: onSourceTap,
            mediaBuilder: mediaBuilder,
          );
        },
      );
    }
    return _buildCard(context);
  }

  Widget _buildCard(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onSourceTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border(
            left: BorderSide(
              color: colors.primary.withValues(alpha: .8),
              width: 3,
            ),
          ),
        ),
        child: GriotBrandedContainer(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          borderRadius: 16,
          backgroundColor: colors.surfaceContainerHighest.withValues(
            alpha: .32,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.repeat_rounded,
                          size: 17,
                          color: colors.primary,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            label,
                            style: TextStyle(
                              color: colors.primary,
                              fontWeight: FontWeight.w800,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        if (onSourceTap != null)
                          Icon(
                            Icons.chevron_right_rounded,
                            size: 18,
                            color: colors.onSurfaceVariant,
                          ),
                      ],
                    ),
                    if (sourceAuthorName.trim().isNotEmpty ||
                        sourceAuthorAvatarUrl != null) ...[
                      const SizedBox(height: 7),
                      InkWell(
                        onTap: onAuthorTap,
                        borderRadius: BorderRadius.circular(10),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Row(
                            children: [
                              GriotAvatar(
                                radius: 14,
                                avatarUrl: sourceAuthorAvatarUrl,
                              ),
                              const SizedBox(width: 7),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Flexible(
                                          child: Text(
                                            sourceAuthorName.trim().isEmpty
                                                ? 'Original creator'
                                                : sourceAuthorName,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: colors.onSurface,
                                              fontSize: 12,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ),
                                        if (sourceAuthorIsPlus) ...[
                                          const SizedBox(width: 4),
                                          const GriotPlusBadge(
                                            isPlus: true,
                                            compact: true,
                                          ),
                                        ],
                                        if (sourceAuthorIsPioneer) ...[
                                          const SizedBox(width: 3),
                                          const GriotPioneerBadge(
                                            compact: true,
                                          ),
                                        ],
                                      ],
                                    ),
                                    if ((sourceAuthorUsername ?? '')
                                            .trim()
                                            .isNotEmpty ||
                                        (sourceAuthorSubtitle ?? '')
                                            .trim()
                                            .isNotEmpty)
                                      Text(
                                        [
                                          if ((sourceAuthorUsername ?? '')
                                              .trim()
                                              .isNotEmpty)
                                            '@${sourceAuthorUsername!.trim().replaceFirst('@', '')}',
                                          if ((sourceAuthorSubtitle ?? '')
                                              .trim()
                                              .isNotEmpty)
                                            sourceAuthorSubtitle!.trim(),
                                        ].join(' · '),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: colors.onSurfaceVariant,
                                          fontSize: 10,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              if (onAuthorTap != null)
                                Text(
                                  'View profile',
                                  style: TextStyle(
                                    color: colors.primary,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 4),
                    CampTaleText(text: sourceText, fontSize: 14),
                    if (sourceMediaUrls.isNotEmpty && mediaBuilder != null) ...[
                      const SizedBox(height: 10),
                      mediaBuilder!(context, sourceMediaUrls),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shared AdMob native placement for Camp surfaces.
///
/// The ad itself remains fully owned by Google Mobile Ads/mediation; this
/// widget only supplies the Camp surface, label, spacing and themed chrome so
/// ads read as a natural part of every Camp list instead of a separate UI.
class CampNativeAdCard extends StatelessWidget {
  final Key? adKey;
  final String placement;
  final bool compact;
  final double? height;

  const CampNativeAdCard({
    super.key,
    this.adKey,
    this.placement = 'Camp',
    this.compact = false,
    this.height,
  });

  @override
  Widget build(BuildContext context) {
    return BrandedNativeAdCard(
      key: adKey,
      placement: placement,
      compact: compact,
      height: height ?? (compact ? 250 : 420),
    );
  }
}

/// A compact surface for comments and replies. Comments are part of the
/// parent Tale conversation, so they should read as one continuous thread
/// rather than a stack of nested cards.
class CampTaleCommentSurface extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final bool reply;

  const CampTaleCommentSurface({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(12, 10, 12, 10),
    this.margin,
    this.reply = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      margin: margin,
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.withValues(
          alpha: reply ? .16 : .24,
        ),
        borderRadius: BorderRadius.circular(reply ? 14 : 18),
        border: Border.all(color: colors.outlineVariant.withValues(alpha: .38)),
        boxShadow: [
          BoxShadow(
            color: colors.shadow.withValues(alpha: reply ? .10 : .16),
            blurRadius: reply ? 8 : 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}

class CampTaleActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final String tooltip;
  final VoidCallback? onTap;

  /// Optional action for the numeric count. This lets a reaction icon keep
  /// its normal toggle behavior while the count opens the actor list.
  final VoidCallback? onLabelTap;
  final bool active;
  final Color? activeColor;

  const CampTaleActionButton({
    super.key,
    required this.icon,
    required this.label,
    required this.tooltip,
    required this.onTap,
    this.onLabelTap,
    this.active = false,
    this.activeColor,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final color = active
        ? (activeColor ?? colors.primary)
        : colors.onSurfaceVariant;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 19, color: color),
              if (label.isNotEmpty) ...[
                const SizedBox(width: 5),
                Flexible(
                  child: onLabelTap == null
                      ? Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.socialAction.copyWith(color: color),
                        )
                      : GestureDetector(
                          onTap: onLabelTap,
                          child: Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.socialAction.copyWith(
                              color: color,
                              decoration: TextDecoration.underline,
                              decorationStyle: TextDecorationStyle.dotted,
                            ),
                          ),
                        ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// A consistent vertical rail used for linked Tale parts and comment replies.
class CampTaleThreadRail extends StatelessWidget {
  final Widget child;
  final bool isLast;
  final double width;

  const CampTaleThreadRail({
    super.key,
    required this.child,
    required this.isLast,
    this.width = 28,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Stack(
      children: [
        if (!isLast)
          Positioned(
            left: (width - 2) / 2,
            top: 13,
            bottom: 0,
            child: Container(
              width: 2,
              color: colors.primary.withValues(alpha: .28),
            ),
          ),
        Positioned(
          left: (width - 10) / 2,
          top: 6,
          child: Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              color: colors.primary,
              shape: BoxShape.circle,
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.only(left: width + 8),
          child: child,
        ),
      ],
    );
  }
}

/// A single linked Tale part rendered by the shared multipart Tale surface.
class CampTalePart {
  final String content;
  final List<String> mediaUrls;

  const CampTalePart({required this.content, this.mediaUrls = const []});
}

/// Consistent multipart Tale layout used by the feed and Camp Profile.
///
/// Part 1 is always rendered as the normal Tale. Expanding the reader only
/// appends linked continuation parts, so the opening text and media never
/// disappear or get duplicated in a different card treatment.
class CampTaleMultipart extends StatelessWidget {
  final List<CampTalePart> parts;
  final int? totalPartCount;
  final bool expanded;
  final VoidCallback? onToggle;
  final VoidCallback? onViewAll;
  final Widget Function(BuildContext context, List<String> urls)? mediaBuilder;
  final String? keyPrefix;

  const CampTaleMultipart({
    super.key,
    required this.parts,
    this.totalPartCount,
    this.expanded = false,
    this.onToggle,
    this.onViewAll,
    this.mediaBuilder,
    this.keyPrefix,
  });

  @override
  Widget build(BuildContext context) {
    if (parts.isEmpty) return const SizedBox.shrink();
    final colors = Theme.of(context).colorScheme;
    final count = totalPartCount ?? parts.length;
    final first = parts.first;
    final continuations = expanded
        ? parts.skip(1).toList()
        : const <CampTalePart>[];
    final canExpand = count > 1 && (onToggle != null || onViewAll != null);

    Widget partText(
      CampTalePart part,
      int position, {
      required bool firstPart,
    }) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!firstPart)
            Text(
              'Part $position of $count',
              style: TextStyle(
                color: colors.primary,
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
          if (!firstPart) const SizedBox(height: 8),
          if (part.content.trim().isNotEmpty)
            CampTaleText(
              key: keyPrefix == null ? null : ValueKey('$keyPrefix-$position'),
              text: part.content.trim(),
              fontSize: firstPart ? 17 : 15,
            ),
          if (part.mediaUrls.isNotEmpty) ...[
            const SizedBox(height: 10),
            if (mediaBuilder != null) mediaBuilder!(context, part.mediaUrls),
          ],
        ],
      );
    }

    return AnimatedSize(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      clipBehavior: Clip.hardEdge,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          partText(first, 1, firstPart: true),
          if (expanded && continuations.isNotEmpty) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                Icon(Icons.menu_book_rounded, size: 18, color: colors.primary),
                const SizedBox(width: 8),
                Text(
                  'Reading this Tale',
                  style: TextStyle(
                    color: colors.primary,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const Spacer(),
                Text(
                  '$count parts',
                  style: TextStyle(
                    color: colors.onSurfaceVariant,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            ...continuations.asMap().entries.map((entry) {
              final index = entry.key;
              return CampTaleThreadRail(
                isLast: index == continuations.length - 1,
                child: Padding(
                  padding: EdgeInsets.only(
                    bottom: index == continuations.length - 1 ? 0 : 14,
                  ),
                  child: partText(entry.value, index + 2, firstPart: false),
                ),
              );
            }),
          ],
          if (canExpand) ...[
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: expanded ? onToggle : (onToggle ?? onViewAll),
              icon: Icon(
                expanded ? Icons.expand_less : Icons.account_tree_outlined,
                size: 18,
              ),
              label: Text(
                expanded ? 'Show fewer parts' : 'View all $count parts',
              ),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// The same author header for a Tale, comment or reply; only actions vary.
class CampTaleHeader extends StatelessWidget {
  const CampTaleHeader({
    super.key,
    required this.authorName,
    required this.subtitle,
    this.avatarUrl,
    this.onAuthorTap,
    this.isPlus = false,
    this.isPioneer = false,
    this.isOwner = false,
    this.badges = const [],
    this.inlineBadges = const [],
    this.attribution,
    required this.menu,
  });
  final String authorName;
  final String subtitle;
  final String? avatarUrl;
  final VoidCallback? onAuthorTap;
  final bool isPlus;
  final bool isPioneer;
  final bool isOwner;
  final List<Widget> badges;
  final List<Widget> inlineBadges;
  final Widget? attribution;
  final Widget menu;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          InkWell(
            onTap: onAuthorTap,
            customBorder: const CircleBorder(),
            child: GriotAvatar(radius: 22, avatarUrl: avatarUrl),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: InkWell(
              onTap: onAuthorTap,
              borderRadius: BorderRadius.circular(8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          authorName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.socialName,
                        ),
                      ),
                      if (isPlus) ...[
                        const SizedBox(width: 5),
                        const GriotPlusBadge(isPlus: true, compact: true),
                      ],
                      if (isPioneer) ...[
                        const SizedBox(width: 4),
                        const GriotPioneerBadge(compact: true),
                      ],
                      if (isOwner) ...[
                        const SizedBox(width: 4),
                        const GriotOwnerBadge(compact: true),
                      ],
                    ],
                  ),
                  if (subtitle.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.socialMeta.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (inlineBadges.isNotEmpty) ...[
            const SizedBox(width: 6),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: inlineBadges
                  .map(
                    (badge) => Padding(
                      padding: const EdgeInsets.only(left: 4),
                      child: badge,
                    ),
                  )
                  .toList(growable: false),
            ),
          ],
          menu,
        ],
      ),
      if (badges.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(left: 54, top: 6),
          child: Wrap(spacing: 4, runSpacing: 4, children: badges),
        ),
      if (attribution != null)
        Padding(
          padding: const EdgeInsets.only(left: 54, top: 4),
          child: attribution,
        ),
    ],
  );
}

/// Expands only overflowing text. Thread membership is controlled separately.
class CampTaleText extends StatefulWidget {
  const CampTaleText({super.key, required this.text, this.fontSize = 16});
  final String text;
  final double fontSize;
  @override
  State<CampTaleText> createState() => _CampTaleTextState();
}

class _CampTaleTextState extends State<CampTaleText> {
  bool _expanded = false;
  final List<TapGestureRecognizer> _mentionRecognizers = [];

  @override
  void didUpdateWidget(covariant CampTaleText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text) _expanded = false;
  }

  @override
  void dispose() {
    for (final recognizer in _mentionRecognizers) {
      recognizer.dispose();
    }
    super.dispose();
  }

  Future<void> _openMention(BuildContext context, String username) async {
    try {
      final result = await context.read<UserApiService>().searchUsers(
        username,
        limit: 8,
      );
      final users = result['users'];
      if (!context.mounted || users is! List) return;
      final user = users.cast<dynamic>().firstWhere(
        (candidate) =>
            candidate.username?.toString().toLowerCase() ==
            username.toLowerCase(),
        orElse: () => users.isEmpty ? null : users.first,
      );
      if (user != null && context.mounted) {
        context.push('/user/profile', extra: user);
      }
    } catch (_) {
      // A stale mention should remain readable even if the profile lookup is
      // temporarily unavailable.
    }
  }

  Future<void> _openUrl(String value) async {
    final cleaned = value.replaceFirst(RegExp(r'[.,!?;:)\]}]+$'), '');
    final uri = Uri.tryParse(cleaned);
    if (uri == null) return;
    final host = uri.host.toLowerCase();
    final internal =
        (host == 'griot.network' || host == 'www.griot.network') &&
        (uri.path.startsWith('/tale') ||
            uri.path.startsWith('/profile/') ||
            uri.path.startsWith('/camp/profile/') ||
            uri.path.startsWith('/campfire/') ||
            uri.path.startsWith('/campfires/') ||
            uri.path.startsWith('/group/') ||
            uri.path.startsWith('/circle/') ||
            uri.path.startsWith('/channel/') ||
            uri.path.startsWith('/join') ||
            uri.path == '/call/join' ||
            uri.path.startsWith('/plus'));
    if (internal) {
      await DeepLinkService.instance.handleUri(
        uri.replace(host: 'griot.network'),
      );
    } else {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  void _openHashtag(BuildContext context, String hashtag) {
    // Camp is the canonical discovery surface for tags. Keep the tap inside
    // Griot; the feed can then be filtered without sending the reader to a
    // browser or treating the tag as ordinary text.
    context.push('/campfires');
  }

  InlineSpan _buildTextSpan(BuildContext context, TextStyle style) {
    final matches = RegExp(
      r'(https?://[^\s<]+|(?<![A-Za-z0-9_])@[A-Za-z0-9_.-]{2,32}|(?<![A-Za-z0-9_])#[A-Za-z0-9_]{2,64})',
      caseSensitive: false,
    ).allMatches(widget.text).toList();
    if (matches.isEmpty) return TextSpan(text: widget.text, style: style);
    _mentionRecognizers
      ..forEach((recognizer) => recognizer.dispose())
      ..clear();
    final children = <InlineSpan>[];
    var lastEnd = 0;
    for (final match in matches) {
      if (match.start > lastEnd) {
        children.add(
          TextSpan(text: widget.text.substring(lastEnd, match.start)),
        );
      }
      final token = match.group(0)!;
      final isUrl =
          token.toLowerCase().startsWith('http://') ||
          token.toLowerCase().startsWith('https://');
      final isHashtag = !isUrl && token.startsWith('#');
      final username = isUrl || isHashtag ? null : token.substring(1);
      final isTag = isHashtag || username != null;
      final recognizer = TapGestureRecognizer()
        ..onTap = isUrl
            ? () => _openUrl(token)
            : isHashtag
            ? () => _openHashtag(context, token.substring(1))
            : () => _openMention(context, username!);
      _mentionRecognizers.add(recognizer);
      children.add(
        TextSpan(
          text: token,
          style: style.copyWith(
            color: isTag
                ? Theme.of(context).colorScheme.tertiary
                : Theme.of(context).colorScheme.primary,
            fontWeight: isTag ? FontWeight.w800 : FontWeight.w700,
            fontStyle: isTag ? FontStyle.italic : FontStyle.normal,
            // Tags remain tappable and recognizable without looking like a
            // raw URL. Links keep their normal underline below.
            decoration: isTag ? TextDecoration.none : TextDecoration.underline,
            backgroundColor: isTag
                ? Theme.of(context).colorScheme.tertiary.withValues(alpha: 0.14)
                : null,
          ),
          recognizer: recognizer,
        ),
      );
      lastEnd = match.end;
    }
    if (lastEnd < widget.text.length) {
      children.add(TextSpan(text: widget.text.substring(lastEnd)));
    }
    return TextSpan(style: style, children: children);
  }

  @override
  Widget build(BuildContext context) {
    final style = DefaultTextStyle.of(context).style.merge(
      AppText.socialBody.copyWith(
        color: Theme.of(context).colorScheme.onSurface,
        fontSize: widget.fontSize,
      ),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: TextSpan(text: widget.text, style: style),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          maxLines: 6,
        )..layout(maxWidth: constraints.maxWidth);
        final overflows = painter.didExceedMaxLines;
        painter.dispose();
        return AnimatedSize(
          duration: const Duration(milliseconds: 220),
          alignment: Alignment.topCenter,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text.rich(
                _buildTextSpan(context, style),
                style: style,
                maxLines: _expanded ? null : 6,
                overflow: _expanded ? TextOverflow.clip : TextOverflow.ellipsis,
                softWrap: true,
              ),
              if (overflows)
                TextButton(
                  onPressed: () => setState(() => _expanded = !_expanded),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.only(top: 3),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    visualDensity: VisualDensity.compact,
                  ),
                  child: Text(
                    _expanded ? 'Show less' : 'Show more',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
