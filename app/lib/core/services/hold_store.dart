import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../models/held_site.dart';

/// Persists the installer's held (paused) sites to a single JSON file in the
/// app's documents directory, so they survive app restarts and remain
/// available fully offline. Each site is keyed by its `HeldSite.id`; saving a
/// site with an existing id replaces it (used to update progress on re-hold).
///
/// Nothing here deletes the captured photo files — those stay on disk so a
/// resumed capture still has every image it had before the hold.
class HoldStore {
  static const _fileName = 'held_sites.json';
  File? _cached;

  Future<File> _file() async {
    if (_cached != null) return _cached!;
    final dir = await getApplicationDocumentsDirectory();
    _cached = File('${dir.path}/$_fileName');
    return _cached!;
  }

  /// All held sites, newest first. Returns an empty list when nothing is held
  /// or the store can't be read (never throws).
  Future<List<HeldSite>> all() async {
    try {
      final f = await _file();
      if (!await f.exists()) return [];
      final raw = await f.readAsString();
      if (raw.trim().isEmpty) return [];
      final list = (jsonDecode(raw) as List)
          .map((e) => HeldSite.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      list.sort((a, b) => b.heldAt.compareTo(a.heldAt));
      return list;
    } catch (_) {
      return [];
    }
  }

  /// Adds or updates a held site (matched by id) and persists.
  Future<void> save(HeldSite site) async {
    final sites = await all();
    sites.removeWhere((s) => s.id == site.id);
    sites.add(site);
    await _write(sites);
  }

  /// Removes a held site by id (e.g. after it is finally submitted or the
  /// installer discards it).
  Future<void> remove(String id) async {
    final sites = await all();
    sites.removeWhere((s) => s.id == id);
    await _write(sites);
  }

  /// Number of sites currently on hold.
  Future<int> count() async => (await all()).length;

  /// Held sites belonging to [owner] (the per-user key), newest first — so one
  /// installer never sees another's paused sites on a shared device.
  Future<List<HeldSite>> allForOwner(String owner) async =>
      (await all()).where((s) => s.owner == owner).toList();

  /// Number of held sites belonging to [owner].
  Future<int> countForOwner(String owner) async =>
      (await allForOwner(owner)).length;

  /// Drops every held site NOT belonging to [owner]. Called at login so a
  /// different user never inherits the previous user's paused sites.
  Future<void> keepOnlyOwner(String owner) async {
    final sites = await all();
    final keep = sites.where((s) => s.owner == owner).toList();
    if (keep.length != sites.length) await _write(keep);
  }

  Future<void> _write(List<HeldSite> sites) async {
    try {
      final f = await _file();
      await f.writeAsString(jsonEncode(sites.map((s) => s.toJson()).toList()));
    } catch (_) {/* best-effort; holding is non-critical */}
  }
}
