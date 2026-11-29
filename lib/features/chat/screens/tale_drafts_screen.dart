import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/ui/scaffolds/gradient_scaffold.dart';
import '../../../core/ui/widgets/griot_branded_container.dart';
import '../widgets/camp_card_shimmer.dart';

/// Dedicated, local-only workspace for unfinished Tales.
///
/// Drafts are deliberately kept separate from published Camp content. A
/// draft can be resumed or discarded here, and only appears in a public feed
/// after the user publishes it.
class TaleDraftsScreen extends StatefulWidget {
  const TaleDraftsScreen({super.key});

  @override
  State<TaleDraftsScreen> createState() => _TaleDraftsScreenState();
}

class _TaleDraftsScreenState extends State<TaleDraftsScreen> {
  static const _storageKey = 'griot_tale_composer_drafts_v2';
  static const _legacyStorageKey = 'griot_tale_composer_draft_v1';
  List<Map<String, dynamic>> _drafts = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadDrafts();
  }

  Future<void> _loadDrafts() async {
    final loaded = <Map<String, dynamic>>[];
    try {
      final prefs = await SharedPreferences.getInstance();
      var raw = prefs.getString(_storageKey);
      if ((raw == null || raw.isEmpty) &&
          (prefs.getString(_legacyStorageKey)?.isNotEmpty ?? false)) {
        final legacy = jsonDecode(prefs.getString(_legacyStorageKey)!);
        if (legacy is Map) {
          final migratedRaw = jsonEncode([
            {
              'id': 'legacy-${DateTime.now().microsecondsSinceEpoch}',
              ...Map<String, dynamic>.from(legacy),
            },
          ]);
          raw = migratedRaw;
          await prefs.setString(_storageKey, migratedRaw);
          await prefs.remove(_legacyStorageKey);
        }
      }
      final decoded = raw == null || raw.isEmpty ? const [] : jsonDecode(raw);
      if (decoded is List) {
        for (final item in decoded.whereType<Map>()) {
          final draft = Map<String, dynamic>.from(item);
          final parts = (draft['parts'] as List? ?? const [])
              .map((part) => part.toString())
              .where((part) => part.trim().isNotEmpty)
              .toList(growable: false);
          if (parts.isEmpty) continue;
          draft['id'] ??= 'draft-${DateTime.now().microsecondsSinceEpoch}';
          draft['parts'] = parts;
          loaded.add(draft);
        }
      }
      // Persist the normalized representation so legacy/malformed entries
      // can still be resumed on the next open.
      if (loaded.isNotEmpty) {
        await prefs.setString(_storageKey, jsonEncode(loaded));
      }
    } catch (_) {
      // A malformed local draft must not block the Camp workspace.
    }
    if (mounted) {
      setState(() {
        _drafts = loaded;
        _loading = false;
      });
    }
  }

  Future<void> _resume(String id) async {
    await context.push('/campfires/tales/create', extra: {'draftId': id});
    await _loadDrafts();
  }

  Future<void> _delete(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final remaining = _drafts.where((draft) => draft['id']?.toString() != id);
    if (remaining.isEmpty) {
      await prefs.remove(_storageKey);
    } else {
      await prefs.setString(_storageKey, jsonEncode(remaining.toList()));
    }
    if (mounted) setState(() => _drafts = remaining.toList(growable: false));
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return GradientScaffold(
      appBar: AppBar(
        title: const Text('Tale Drafts'),
        actions: [
          IconButton(
            tooltip: 'New Tale',
            onPressed: () => context.push('/campfires/tales/create'),
            icon: const Icon(Icons.add_rounded),
          ),
        ],
      ),
      child: _loading
          ? const SingleChildScrollView(
              physics: NeverScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(16, 18, 16, 32),
              child: CampCardShimmer(tale: true, count: 2),
            )
          : RefreshIndicator(
              onRefresh: _loadDrafts,
              child: _drafts.isEmpty
                  ? ListView(
                      padding: const EdgeInsets.all(24),
                      children: [
                        const SizedBox(height: 80),
                        Icon(
                          Icons.drafts_outlined,
                          size: 64,
                          color: colors.primary,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'No Tale drafts yet',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Unfinished Tales stay here until you resume, publish or delete them.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: colors.onSurfaceVariant),
                        ),
                        const SizedBox(height: 24),
                        FilledButton.icon(
                          onPressed: () =>
                              context.push('/campfires/tales/create'),
                          icon: const Icon(Icons.menu_book_rounded),
                          label: const Text('Tell a Tale'),
                        ),
                      ],
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 18, 16, 32),
                      itemCount: _drafts.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 12),
                      itemBuilder: (context, index) {
                        final draft = _drafts[index];
                        final parts =
                            (draft['parts'] as List?)
                                ?.map((part) => part.toString())
                                .toList() ??
                            const <String>[];
                        final preview = parts
                            .join(' ')
                            .replaceAll(RegExp(r'\s+'), ' ')
                            .trim();
                        final updated = DateTime.tryParse(
                          '${draft['updatedAt'] ?? ''}',
                        );
                        return GriotBrandedContainer(
                          padding: const EdgeInsets.fromLTRB(16, 16, 10, 12),
                          borderRadius: 22,
                          backgroundColor: colors.surfaceContainerHighest
                              .withValues(alpha: .42),
                          child: ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(
                              Icons.edit_note_rounded,
                              color: colors.primary,
                              size: 30,
                            ),
                            title: const Text(
                              'Unpublished Tale',
                              style: TextStyle(fontWeight: FontWeight.w800),
                            ),
                            subtitle: Padding(
                              padding: const EdgeInsets.only(top: 5),
                              child: Text(
                                '${preview.isEmpty ? '${parts.length} parts' : preview}\n${updated == null ? 'Saved locally' : 'Saved ${_relative(updated)}'}',
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            isThreeLine: true,
                            trailing: PopupMenuButton<String>(
                              onSelected: (value) {
                                if (value == 'resume') {
                                  _resume(draft['id'].toString());
                                }
                                if (value == 'delete') {
                                  _delete(draft['id'].toString());
                                }
                              },
                              itemBuilder: (_) => const [
                                PopupMenuItem(
                                  value: 'resume',
                                  child: Text('Resume draft'),
                                ),
                                PopupMenuItem(
                                  value: 'delete',
                                  child: Text('Delete draft'),
                                ),
                              ],
                            ),
                            onTap: () => _resume(draft['id'].toString()),
                          ),
                        );
                      },
                    ),
            ),
    );
  }

  String _relative(DateTime value) {
    final difference = DateTime.now().difference(value);
    if (difference.inMinutes < 1) return 'just now';
    if (difference.inHours < 1) return '${difference.inMinutes}m ago';
    if (difference.inDays < 1) return '${difference.inHours}h ago';
    return '${difference.inDays}d ago';
  }
}
