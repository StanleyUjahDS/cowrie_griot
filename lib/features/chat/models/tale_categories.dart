/// Categories shared by Tale publishing, Camp browsing, and personalisation.
///
/// Keep this list in one place so a category can never be publishable but
/// impossible to discover (or appear in preferences but not in the feed).
abstract final class TaleCategories {
  static const all = <String>[
    'All',
    'Personal',
    'Finance',
    'Crypto',
    'Football',
    'Sports',
    'Technology',
    'Health',
    'Education',
    'Lessons',
    'Culture',
    'Community',
    'Ideas',
    'History',
    'Music',
  ];

  static List<String> get publishable => all.skip(1).toList(growable: false);

  /// Returns the canonical display value for a category returned by an older
  /// API/client, regardless of casing or surrounding whitespace.
  static String? canonical(String? value) {
    final normalized = value?.trim().toLowerCase();
    if (normalized == null || normalized.isEmpty) return null;
    for (final category in publishable) {
      if (category.toLowerCase() == normalized) return category;
    }
    return null;
  }
}
