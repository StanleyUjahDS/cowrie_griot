import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/network/api_client.dart';
import '../../../core/ui/scaffolds/gradient_scaffold.dart';
import '../../../core/ui/widgets/griot_avatar.dart';
import '../../../core/ui/widgets/griot_branded_container.dart';
import '../../../core/ui/widgets/griot_plus_badge.dart';
import '../../../core/ui/widgets/griot_pioneer_badge.dart';
import '../../../core/services/notification_service.dart';
import '../services/messaging_api_service.dart';

enum CampConnectionType { followers, following }

class CampProfileConnectionsScreen extends StatefulWidget {
  const CampProfileConnectionsScreen({
    super.key,
    required this.profileIdentifier,
    required this.connectionType,
  });

  final String profileIdentifier;
  final CampConnectionType connectionType;

  @override
  State<CampProfileConnectionsScreen> createState() =>
      _CampProfileConnectionsScreenState();
}

class _CampProfileConnectionsScreenState
    extends State<CampProfileConnectionsScreen> {
  late Future<List<Map<String, dynamic>>> _peopleFuture;
  late CampConnectionType _selectedType;
  String _filter = 'all';
  final Map<String, bool> _followOverrides = <String, bool>{};
  final Set<String> _followUpdates = <String>{};

  @override
  void initState() {
    super.initState();
    _selectedType = widget.connectionType;
    _peopleFuture = _loadPeople();
  }

  Future<List<Map<String, dynamic>>> _loadPeople() async {
    final service = MessagingApiService(apiClient: context.read<ApiClient>());
    final response = _selectedType == CampConnectionType.followers
        ? await service.getCampProfileFollowers(widget.profileIdentifier)
        : await service.getCampProfileFollowing(widget.profileIdentifier);
    final raw = response['items'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  void _retry() => setState(() => _peopleFuture = _loadPeople());

  void _selectType(CampConnectionType type) {
    if (_selectedType == type) return;
    setState(() {
      _selectedType = type;
      _peopleFuture = _loadPeople();
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return GradientScaffold(
      appBar: AppBar(
        title: const Text('Connections'),
        centerTitle: true,
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _retry,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      child: FutureBuilder<List<Map<String, dynamic>>>(
        future: _peopleFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.cloud_off_rounded,
                      size: 42,
                      color: colors.primary,
                    ),
                    const SizedBox(height: 12),
                    const Text('Could not load this list.'),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: _retry,
                      child: const Text('Try again'),
                    ),
                  ],
                ),
              ),
            );
          }
          final allPeople = snapshot.data ?? const [];
          final people = allPeople
              .where((person) {
                if (_filter == 'plus') {
                  return person['is_plus'] == true || person['isPlus'] == true;
                }
                if (_filter == 'friends') {
                  return person['relationship_status'] == 'friend' ||
                      person['relationshipStatus'] == 'friend';
                }
                return true;
              })
              .toList(growable: false);
          if (people.isEmpty) {
            return _emptyConnections(context);
          }
          return Column(
            children: [
              _connectionControls(),
              Expanded(
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                  itemCount: people.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) => _personTile(people[index]),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _connectionControls() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Column(
        children: [
          SegmentedButton<CampConnectionType>(
            segments: const [
              ButtonSegment(
                value: CampConnectionType.followers,
                label: Text('Followers'),
                icon: Icon(Icons.people_outline_rounded),
              ),
              ButtonSegment(
                value: CampConnectionType.following,
                label: Text('Following'),
                icon: Icon(Icons.person_add_alt_1_rounded),
              ),
            ],
            selected: {_selectedType},
            onSelectionChanged: (value) => _selectType(value.first),
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final option in const [
                  ('all', 'Everyone'),
                  ('plus', 'Griot Plus'),
                  ('friends', 'My Friends'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(option.$2),
                      selected: _filter == option.$1,
                      onSelected: (_) => setState(() => _filter = option.$1),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _emptyConnections(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      children: [
        _connectionControls(),
        Expanded(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Text(
                _filter == 'all'
                    ? (_selectedType == CampConnectionType.followers
                          ? 'No followers yet.'
                          : 'Not following anyone yet.')
                    : _filter == 'plus'
                    ? 'No Griot Plus connections here yet.'
                    : 'No friends in this list yet.',
                textAlign: TextAlign.center,
                style: TextStyle(color: colors.onSurfaceVariant),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _personTile(Map<String, dynamic> person) {
    final colors = Theme.of(context).colorScheme;
    final id = person['id']?.toString();
    final name =
        (person['display_name'] ?? person['displayName'] ?? 'Griot user')
            .toString();
    final username = person['username']?.toString();
    final avatar = (person['avatar_url'] ?? person['avatarUrl'])?.toString();
    final isPlus = person['is_plus'] == true || person['isPlus'] == true;
    final isPioneer =
        person['is_pioneer'] == true || person['isPioneer'] == true;
    final isFollowing = id != null
        ? (_followOverrides[id] ??
              (person['is_following'] == true || person['isFollowing'] == true))
        : false;
    final isFriend =
        person['relationship_status'] == 'friend' ||
        person['relationshipStatus'] == 'friend';
    final isUpdating = id != null && _followUpdates.contains(id);
    return GriotBrandedContainer(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
      borderRadius: 20,
      child: InkWell(
        onTap: id == null ? null : () => context.push('/camp/profile/$id'),
        borderRadius: BorderRadius.circular(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            GriotAvatar(avatarUrl: avatar, radius: 27),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: const TextStyle(fontWeight: FontWeight.w900),
                  ),
                  if (username != null && username.isNotEmpty)
                    Text(
                      username.startsWith('@') ? username : '@$username',
                      style: TextStyle(color: colors.onSurfaceVariant),
                    ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 5,
                    runSpacing: 4,
                    children: [
                      if (isFriend)
                        _relationshipChip(
                          'Griot friend',
                          Icons.people_alt_outlined,
                        ),
                      if (isPlus)
                        const GriotPlusBadge(isPlus: true, compact: true),
                      if (isPioneer) const GriotPioneerBadge(compact: true),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              onPressed: id == null || isUpdating
                  ? null
                  : () => _toggleFollow(id, isFollowing),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 36),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                visualDensity: VisualDensity.compact,
              ),
              child: isUpdating
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(isFollowing ? 'Following' : 'Follow'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _relationshipChip(String label, IconData icon) {
    final colors = Theme.of(context).colorScheme;
    return Chip(
      avatar: Icon(icon, size: 14, color: colors.primary),
      label: Text(label),
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
      labelStyle: TextStyle(
        fontSize: 11,
        color: colors.primary,
        fontWeight: FontWeight.w700,
      ),
    );
  }

  Future<void> _toggleFollow(String userId, bool currentlyFollowing) async {
    if (_followUpdates.contains(userId)) return;
    setState(() => _followUpdates.add(userId));
    try {
      final service = MessagingApiService(apiClient: context.read<ApiClient>());
      if (currentlyFollowing) {
        await service.unfollowCampProfile(userId);
      } else {
        await service.followCampProfile(userId);
      }
      if (!mounted) return;
      setState(() {
        _followOverrides[userId] = !currentlyFollowing;
        _followUpdates.remove(userId);
      });
      NotificationService.showSuccess(
        context,
        currentlyFollowing
            ? 'Unfollowed Camp Profile'
            : 'Now following Camp Profile',
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _followUpdates.remove(userId));
      NotificationService.showError(
        context,
        'Could not update following: $error',
      );
    }
  }
}
