import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:gal/gal.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../core/reel_api.dart';
import '../core/review.dart';
import '../theme.dart';
import '../ui/forest.dart';
import '../ui/kit.dart';
import '../widgets/haptics.dart';
import 'nav.dart';

class _Export {
  String? jobId, videoPath, file;
  double progress = 0;
  bool working = false;
  bool get ready => videoPath != null;
}

class _Target {
  const _Target(this.name, this.aspect, this.color, this.note);
  final String name, aspect, note;
  final Color color;
}

const _targets = [
  _Target('TikTok', '9:16', Color(0xFF1F1F25), '9:16 · full screen'),
  _Target('Instagram Reels', '9:16', Color(0xFFB4357A), '9:16 · full screen'),
  _Target('Instagram Post', '4:5', Color(0xFFC9583A), '4:5 · feed'),
  _Target('Facebook', '1:1', Color(0xFF2C55B8), '1:1 · feed'),
  _Target('YouTube', '16:9', Color(0xFFC5302B), '16:9 · wide'),
  _Target('More apps', '9:16', Color(0xFF3A4A42), 'WhatsApp, Messages…'),
];

/// Auto-resized sharing: the reel re-framed for every app (faces kept in shot), then the share sheet
/// opens with the right file for the app you picked.
class ShareScreen extends StatefulWidget {
  const ShareScreen({super.key, required this.status});
  final ReelStatus status;

  @override
  State<ShareScreen> createState() => _ShareScreenState();
}

class _ShareScreenState extends State<ShareScreen> {
  final _api = ReelApi();
  late final Map<String, _Export> _ex = {for (final s in ReelSize.all) s.id: _Export()};
  late String _shown = widget.status.aspect;
  Timer? _cycle;
  bool _userPicked = false;
  String? _busyTarget;

  @override
  void initState() {
    super.initState();
    _ex[widget.status.aspect]!
      ..jobId = widget.status.id
      ..videoPath = widget.status.videoPath;
    _cycle = Timer.periodic(const Duration(milliseconds: 2600), (_) {
      if (_userPicked || !mounted) return;
      final ids = [for (final s in ReelSize.all) s.id];
      setState(() => _shown = ids[(ids.indexOf(_shown) + 1) % ids.length]);
    });
  }

  @override
  void dispose() {
    _cycle?.cancel();
    super.dispose();
  }

  /// Makes sure the reel exists in [aspect] (starting an export if needed) and returns a local file.
  Future<String?> _file(String aspect) async {
    final e = _ex[aspect]!;
    if (!e.ready) {
      setState(() => e.working = true);
      try {
        e.jobId = await _api.export(widget.status.id, aspect);
        await for (final st in _api.watch(e.jobId!)) {
          if (!mounted) return null;
          setState(() => e.progress = st.progress);
          if (st.isFailed) throw ReelApiException(st.error ?? 'Could not make that size');
          if (st.isDone) e.videoPath = st.videoPath;
        }
      } catch (err) {
        if (mounted) setState(() => e.working = false);
        if (mounted) await handleApiError(context, err);
        return null;
      }
    }
    if (e.file == null) {
      final dir = await getTemporaryDirectory();
      final path = '${dir.path}/AtLast_${widget.status.id.substring(0, 8)}_${aspect.replaceAll(':', 'x')}.mp4';
      if (!await File(path).exists()) await _api.download(e.videoPath!, path);
      e.file = path;
    }
    if (mounted) setState(() => e.working = false);
    return e.file;
  }

  Future<void> _shareTo(_Target t) async {
    setState(() {
      _busyTarget = t.name;
      _userPicked = true;
      _shown = t.aspect;
    });
    try {
      final f = await _file(t.aspect);
      if (f == null || !mounted) return;
      Haptics.refinementReady();
      final box = context.findRenderObject() as RenderBox?;
      await SharePlus.instance.share(ShareParams(
        files: [XFile(f, mimeType: 'video/mp4')],
        sharePositionOrigin: box == null ? null : box.localToGlobal(Offset.zero) & box.size,
      ));
    } finally {
      if (mounted) setState(() => _busyTarget = null);
    }
  }

  Future<void> _saveAll() async {
    if (!await Gal.hasAccess(toAlbum: true) && !await Gal.requestAccess(toAlbum: true)) {
      if (mounted) toast(context, 'Allow Photos access in Settings to save your reels.');
      return;
    }
    setState(() => _busyTarget = 'all');
    var saved = 0;
    try {
      for (final s in ReelSize.all) {
        if (!mounted) return;
        setState(() {
          _userPicked = true;
          _shown = s.id;
        });
        final f = await _file(s.id);
        if (f == null) break;
        await Gal.putVideo(f, album: 'AtLast');
        saved++;
      }
      if (mounted && saved > 0) {
        Haptics.refinementReady();
        toast(context, 'Saved $saved size${saved == 1 ? '' : 's'} to your Photos');
        ReviewPrompt.happyMoment();
      }
    } on GalException catch (e) {
      if (mounted) toast(context, e.type.message);
    } finally {
      if (mounted) setState(() => _busyTarget = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final size = ReelSize.of(_shown);
    final box = Size(screen.width - 60, screen.height * 0.3);
    var w = box.height * size.ratio, h = box.height;
    if (w > box.width) {
      w = box.width;
      h = box.width / size.ratio;
    }
    final poster = widget.status.posterPath == null ? null : NetworkImage(_api.url(widget.status.posterPath!));
    final shownEx = _ex[_shown]!;
    return ForestScaffold(
      child: SafeArea(
        child: Column(children: [
          TopBar(title: 'Share everywhere', subtitle: 'Re-framed for every app, faces kept in shot', onBack: () => Navigator.of(context).pop()),
          SizedBox(
            height: box.height + 16,
            child: Center(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 700),
                curve: Curves.easeInOutCubic,
                width: w,
                height: h,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AtColors.teal, width: 2),
                  boxShadow: [BoxShadow(color: AtColors.teal.withValues(alpha: 0.4), blurRadius: 40)],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Stack(fit: StackFit.expand, children: [
                    if (poster != null) Image(image: poster, fit: BoxFit.cover, alignment: const Alignment(0, -0.2)) else const ColoredBox(color: AtColors.surfaceHigh),
                    if (shownEx.working)
                      ColoredBox(
                        color: const Color(0x99040907),
                        child: Center(
                          child: Column(mainAxisSize: MainAxisSize.min, children: [
                            SizedBox(width: 46, height: 46, child: CircularProgressIndicator(value: shownEx.progress == 0 ? null : shownEx.progress, color: AtColors.teal, strokeWidth: 3)),
                            const SizedBox(height: 8),
                            const Text('Re-framing…', style: AtText.label),
                          ]),
                        ),
                      ),
                  ]),
                ),
              ),
            ),
          ),
          AnimatedSwitcher(
            duration: AtMotion.medium,
            child: Text('${size.where.toUpperCase()}  ${size.id}',
                key: ValueKey(_shown), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12, letterSpacing: 1, color: AtColors.gold)),
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(children: [
              for (final s in ReelSize.all) ...[
                if (s != ReelSize.all.first) const SizedBox(width: 8),
                Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() {
                      _userPicked = true;
                      _shown = s.id;
                    }),
                    child: AnimatedContainer(
                      duration: AtMotion.medium,
                      height: 92,
                      decoration: BoxDecoration(
                        color: const Color(0xB808110E),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: _shown == s.id ? AtColors.teal : AtColors.stroke, width: _shown == s.id ? 1.6 : 1),
                        boxShadow: _shown == s.id ? [BoxShadow(color: AtColors.teal.withValues(alpha: 0.45), blurRadius: 16)] : null,
                      ),
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Container(
                          width: s.ratio >= 1 ? 52 : 52 * s.ratio,
                          height: s.ratio >= 1 ? 52 / s.ratio : 52,
                          decoration: BoxDecoration(borderRadius: BorderRadius.circular(4), border: Border.all(color: AtColors.textLo)),
                          clipBehavior: Clip.antiAlias,
                          child: poster == null ? null : Image(image: poster, fit: BoxFit.cover),
                        ),
                        const SizedBox(height: 6),
                        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                          Text(s.id, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                          if (_ex[s.id]!.ready) const Text(' ✓', style: TextStyle(fontSize: 11, color: AtColors.success, fontWeight: FontWeight.w800)),
                        ]),
                      ]),
                    ),
                  ),
                ),
              ],
            ]),
          ),
          const SizedBox(height: 14),
          Expanded(
            child: GridView.count(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              crossAxisCount: 2,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 3.1,
              physics: const BouncingScrollPhysics(),
              children: [
                for (var i = 0; i < _targets.length; i++)
                  PopIn(rise: true, delay: Duration(milliseconds: 60 * i), child: _TargetButton(t: _targets[i], busy: _busyTarget == _targets[i].name, onTap: () => _shareTo(_targets[i]))),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
            child: TealButton(label: 'Save all 4 sizes to Photos', icon: Icons.download_rounded, busy: _busyTarget == 'all', onTap: _busyTarget == null ? _saveAll : null),
          ),
        ]),
      ),
    );
  }
}

class _TargetButton extends StatelessWidget {
  const _TargetButton({required this.t, required this.onTap, this.busy = false});
  final _Target t;
  final VoidCallback onTap;
  final bool busy;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: 'Share to ${t.name}',
        child: GestureDetector(
          onTap: busy ? null : onTap,
          child: Glass(
            radius: 15,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(children: [
              Container(
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: t.color, borderRadius: BorderRadius.circular(9)),
                child: busy
                    ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : Text(t.name.characters.first, style: const TextStyle(fontWeight: FontWeight.w800, color: Colors.white)),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(t.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                  Text(t.note, maxLines: 1, overflow: TextOverflow.ellipsis, style: AtText.small.copyWith(fontSize: 10)),
                ]),
              ),
            ]),
          ),
        ),
      );
}
