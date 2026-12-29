import 'models.dart';

/// A capture the installer paused ("held") mid-way so they could start a
/// different site, then resume this one later exactly where they left off.
///
/// It is a serialisable snapshot of the live `SurveyController` state: the page
/// the installer was on, the navigation history, every answer given so far and
/// every photo already captured. Held sites are persisted to disk by
/// `HoldStore` so they survive app restarts and work fully offline, and are
/// only removed once the site is finally submitted (or explicitly discarded).
class HeldSite {
  final String id;
  final String code; // short human-readable id shown to the installer (e.g. "A3F9C1")
  final String owner; // per-user key (sha256 of login token) that owns it
  final String label; // human-readable site name shown in the Hold list
  final DateTime heldAt;
  final int pageIndex;
  final List<int> history;
  final Map<int, dynamic> answers; // controlId -> value
  final Map<int, List<CapturedPhoto>> photos; // controlId -> captured photos

  const HeldSite({
    required this.id,
    required this.code,
    required this.owner,
    required this.label,
    required this.heldAt,
    required this.pageIndex,
    required this.history,
    required this.answers,
    required this.photos,
  });

  /// Total photos captured across every control — shown as a hint in the list.
  int get photoCount => photos.values.fold(0, (sum, list) => sum + list.length);

  /// Local path of the first captured photo (by control id) — used as a
  /// thumbnail in the Hold list so the installer recognises the site.
  String? get firstPhotoPath {
    final keys = photos.keys.toList()..sort();
    for (final k in keys) {
      final list = photos[k];
      if (list != null && list.isNotEmpty) return list.first.localPath;
    }
    return null;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'code': code,
        'owner': owner,
        'label': label,
        'heldAt': heldAt.toIso8601String(),
        'pageIndex': pageIndex,
        'history': history,
        // JSON object keys must be strings, so control ids are stringified.
        'answers': answers.map((k, v) => MapEntry(k.toString(), v)),
        'photos': photos.map((k, v) =>
            MapEntry(k.toString(), v.map((p) => p.toJson()).toList())),
      };

  /// A short, human-readable code derived from the (uuid) id — used for held
  /// sites saved before the code field existed.
  static String codeFromId(String id) {
    final hex = id.replaceAll('-', '');
    final n = hex.length < 6 ? hex.length : 6;
    return (n > 0 ? hex.substring(0, n) : id).toUpperCase();
  }

  factory HeldSite.fromJson(Map<String, dynamic> m) => HeldSite(
        id: m['id'].toString(),
        code: ((m['code'] ?? '').toString().isNotEmpty)
            ? m['code'].toString()
            : HeldSite.codeFromId(m['id'].toString()),
        owner: (m['owner'] ?? '').toString(),
        label: (m['label'] ?? '').toString(),
        heldAt:
            DateTime.tryParse(m['heldAt']?.toString() ?? '') ?? DateTime.now(),
        pageIndex: (m['pageIndex'] as num?)?.toInt() ?? 0,
        history: ((m['history'] as List?) ?? const [])
            .map((e) => (e as num).toInt())
            .toList(),
        answers: ((m['answers'] as Map?) ?? const {}).map(
          (k, v) => MapEntry(int.parse(k.toString()), v),
        ),
        photos: ((m['photos'] as Map?) ?? const {}).map(
          (k, v) => MapEntry(
            int.parse(k.toString()),
            ((v as List?) ?? const [])
                .map(
                    (e) => CapturedPhoto.fromJson(Map<String, dynamic>.from(e)))
                .toList(),
          ),
        ),
      );
}
