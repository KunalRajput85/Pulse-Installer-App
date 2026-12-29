import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_state.dart';
import '../../core/models/held_site.dart';
import '../branding/brand.dart';
import 'survey_screen.dart';

/// Lists the sites the installer has put ON HOLD (paused mid-capture). Tapping
/// Resume reopens the capture exactly where they stopped, with every answer and
/// photo already captured preserved. A held site leaves this list only once it
/// is finally submitted or explicitly discarded here.
class HoldSitesScreen extends StatefulWidget {
  const HoldSitesScreen({super.key});

  @override
  State<HoldSitesScreen> createState() => _HoldSitesScreenState();
}

class _HoldSitesScreenState extends State<HoldSitesScreen> {
  late Future<List<HeldSite>> _future;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    _future = context.read<AppState>().heldSites();
  }

  Future<void> _resume(HeldSite site) async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => SurveyScreen(resume: site)),
    );
    // Back here: the site may have been submitted (removed) or re-held
    // (updated) — refresh the list either way.
    if (mounted) setState(_reload);
  }

  Future<void> _discard(HeldSite site) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('Discard draft?'),
        content: Text(
            'This removes "${site.label}" and the ${site.photoCount} photo(s) '
            'captured so far. This cannot be undone.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Discard', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await context.read<AppState>().holdStore.remove(site.id);
    if (mounted) setState(_reload);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Brand.surface,
      body: Column(
        children: [
          const AuroraStepHeader(
            kicker: 'Saved Drafts',
            title: 'Paused captures',
            showStepper: false,
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () async => setState(_reload),
              child: FutureBuilder<List<HeldSite>>(
                future: _future,
                builder: (context, snap) {
                  if (snap.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final sites = snap.data ?? const <HeldSite>[];
                  if (sites.isEmpty) return _empty();
                  return ListView(
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(left: 4, bottom: 8),
                        child: Text('Saved drafts (${sites.length})',
                            style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: Brand.inkNavy)),
                      ),
                      for (final s in sites) _holdCard(s),
                    ],
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _empty() => ListView(
        children: [
          const SizedBox(height: 90),
          Icon(Icons.drafts_outlined,
              size: 60, color: Brand.indigo.withOpacity(0.4)),
          const SizedBox(height: 12),
          const Center(
            child: Text('No saved drafts',
                style: TextStyle(color: Brand.mutedInk, fontSize: 15)),
          ),
          const SizedBox(height: 6),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 32),
            child: Center(
              child: Text(
                'Save a site as a draft during capture to continue it later.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Brand.mutedInk, fontSize: 12.5),
              ),
            ),
          ),
        ],
      );

  Widget _holdCard(HeldSite site) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: Brand.cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                    color: const Color(0xFFFFF6E9),
                    borderRadius: BorderRadius.circular(20)),
                child: const Text('Draft',
                    style: TextStyle(
                        color: Color(0xFF8A5A12),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700)),
              ),
              const SizedBox(width: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                    color: const Color(0xFFEFF4FA),
                    borderRadius: BorderRadius.circular(20)),
                child: Text('ID ${site.code}',
                    style: const TextStyle(
                        color: Brand.inkNavy,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800)),
              ),
              const Spacer(),
              Text(_ago(site.heldAt),
                  style:
                      const TextStyle(fontSize: 11.5, color: Brand.mutedInk)),
            ],
          ),
          const SizedBox(height: 10),
          Text(site.label.isEmpty ? 'Held site' : site.label,
              style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: Brand.inkNavy)),
          if (site.firstPhotoPath != null &&
              File(site.firstPhotoPath!).existsSync()) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.file(
                File(site.firstPhotoPath!),
                height: 130,
                width: double.infinity,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => const SizedBox.shrink(),
              ),
            ),
          ],
          const SizedBox(height: 6),
          Row(
            children: [
              const Icon(Icons.photo_camera_outlined,
                  size: 15, color: Brand.mutedInk),
              const SizedBox(width: 5),
              Text('${site.photoCount} photo(s) captured',
                  style:
                      const TextStyle(fontSize: 12.5, color: Brand.mutedInk)),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: GradientButton(
                  label: 'Resume',
                  icon: Icons.play_arrow,
                  height: 46,
                  onPressed: () => _resume(site),
                ),
              ),
              const SizedBox(width: 10),
              OutlinedButton(
                onPressed: () => _discard(site),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(46, 46),
                  foregroundColor: const Color(0xFFD64545),
                  side: const BorderSide(color: Brand.fieldBorder),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                child: const Icon(Icons.delete_outline),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _ago(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return 'just now';
    if (d.inMinutes < 60) return '${d.inMinutes}m ago';
    if (d.inHours < 24) return '${d.inHours}h ago';
    return '${d.inDays}d ago';
  }
}
