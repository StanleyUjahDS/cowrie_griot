import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/ui/scaffolds/gradient_scaffold.dart';
import '../../../core/ui/widgets/griot_branded_container.dart';
import '../../../core/ui/widgets/griot_avatar.dart';
import '../services/messaging_api_service.dart';

class TaleBookmarksScreen extends StatefulWidget {
  const TaleBookmarksScreen({super.key});

  @override
  State<TaleBookmarksScreen> createState() => _TaleBookmarksScreenState();
}

class _TaleBookmarksScreenState extends State<TaleBookmarksScreen> {
  late Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    _future = context.read<MessagingApiService>().getTaleBookmarks();
  }

  @override
  Widget build(BuildContext context) {
    return GradientScaffold(
      appBar: AppBar(title: const Text('Bookmarked Tales')),
      child: FutureBuilder<List<Map<String, dynamic>>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: FilledButton.icon(
                onPressed: () => setState(() {
                  _future = context
                      .read<MessagingApiService>()
                      .getTaleBookmarks();
                }),
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Try again'),
              ),
            );
          }
          final items = snapshot.data ?? const <Map<String, dynamic>>[];
          if (items.isEmpty) {
            return const Center(
              child: Text('Tales you bookmark will appear here.'),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final tale = items[index];
              final author = tale['author'] is Map
                  ? Map<String, dynamic>.from(tale['author'] as Map)
                  : <String, dynamic>{};
              return InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () => context.push('/tale/${tale['id']}', extra: tale),
                child: GriotBrandedContainer(
                  padding: const EdgeInsets.all(14),
                  borderRadius: 20,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      GriotAvatar(
                        radius: 19,
                        avatarUrl:
                            author['avatarUrl']?.toString() ??
                            author['avatar_url']?.toString(),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${author['displayName'] ?? author['display_name'] ?? tale['displayName'] ?? 'Griot user'}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              '${tale['content'] ?? ''}',
                              maxLines: 5,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.bookmark_rounded),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
