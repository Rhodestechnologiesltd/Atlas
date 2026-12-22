import 'dart:io';

import 'package:flutter/material.dart';
import 'package:gal/gal.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';

import '../core/reel_api.dart';
import '../core/review.dart';
import '../core/session.dart';
import '../theme.dart';
import '../ui/forest.dart';
import '../ui/kit.dart';
import '../widgets/haptics.dart';
import 'brewing_screen.dart';
import 'edit_sheet.dart';
import 'nav.dart';
import 'share_screen.dart';

/// The finished reel: plays it, shows what the cauldron did (tap to change it), real before/afters,
/// and Share / Edit / Save.
class ResultScreen extends StatefulWidget {
  const ResultScreen({super.key, required this.status, this.media = const [], this.settings});
  final ReelStatus status;
  final List<PickedMedia> media; // empty when opened from "Your brews"
  final ReelSettings? settings;

  /// Opens a reel from history by id.
  static Widget load(String id) => _ReelLoader(id);

  @override
  State<ResultScreen> createState() => _ResultScreenState();
}

class _ResultScreenState extends State<ResultScreen> {
  final _api = ReelApi();
  final _burst = ValueNotifier<Offset?>(null);
  late final VideoPlayerController _player;
  bool _muted = false;
  double? _saving;
  bool _saved = false;

  ReelStatus get s => widget.status;

  @override
  void initState() {
    super.initState();
    _player = VideoPlayerController.networkUrl(Uri.parse(_api.url(s.videoPath!)))
      ..setLooping(true)
      ..initialize().then((_) {
        if (!mounted) return;
        setState(() {});
        _player.play();
      });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final size = MediaQuery.sizeOf(context);
      Future.delayed(const Duration(milliseconds: 450), () => _burst.value = Offset(size.width / 2, size.height * 0.32));
    });
  }

  @override
  void dispose() {
    _player.dispose();
    _burst.dispose();
    super.dispose();
  }

  Future<String> _download() async {
    final dir = await getTemporaryDirectory();
    final path = '${dir.path}/AtLast_${s.id.substring(0, 8)}_${s.aspect.replaceAll(':', 'x')}.mp4';
    if (await File(path).exists()) return path;
    setState(() => _saving = 0);
    try {
      await _api.download(s.videoPath!, path, onProgress: (p) {
        if (mounted) setState(() => _saving = p);
      });
    } finally {
      if (mounted) setState(() => _saving = null);
    }
    return path;
  }

  Future<void> _save() async {
    try {
      if (!await Gal.hasAccess(toAlbum: true) && !await Gal.requestAccess(toAlbum: true)) {
        if (mounted) toast(context, 'Allow Photos access in Settings to save your reel.');
        return;
      }
      await Gal.putVideo(await _download(), album: 'AtLast');
      Haptics.refinementReady();
      if (!mounted) return;
      setState(() => _saved = true);
      toast(context, 'Saved to your Photos');
      ReviewPrompt.happyMoment();
    } on GalException catch (e) {
      Haptics.error();
      if (mounted) toast(context, e.type.message);
    } catch (e) {
      Haptics.error();
      if (mounted) toast(context, '$e');
    }
  }

  Future<void> _edit(EditSection section) async {
    if (widget.media.isEmpty) {
      toast(context, 'Editing works on reels made on this phone in the last 24 hours.');
      return;
    }
    _player.pause();
    final current = (widget.settings ?? ReelSettings(vibe: 'energetic', seconds: 30))..edit = s.edit;
    final res = await showEditSheet(context, media: widget.media, settings: current, hasSong: s.hasSong, section: section);
    if (res == null || !mounted) {
      _player.play();
      return;
    }
    fadeTo(context, BrewingScreen(media: widget.media, settings: res.settings, remixOf: s.id, useSong: res.useSong), replace: true);
  }

  @override
  Widget build(BuildContext context) {
    final sum = s.summary;
    final size = ReelSize.of(s.aspect);
    final screen = MediaQuery.sizeOf(context);
    final maxH = screen.height * 0.45;
    final maxW = screen.width - 60;
    var pw = maxH * size.ratio, ph = maxH;
    if (pw > maxW) {
      pw = maxW;
      ph = maxW / size.ratio;
    }
    final chips = <(String, EditSection)>[
      if (sum != null && sum.colorCorrected > 0) ('✦ Colour fixed on ${sum.colorCorrected} shot${sum.colorCorrected == 1 ? '' : 's'}', EditSection.light),
      if (sum != null && (sum.lighting['night'] ?? 0) > 0) ('✦ ${sum.lighting['night']} night shot${sum.lighting['night'] == 1 ? '' : 's'} brightened', EditSection.light),
      if (sum != null && sum.duplicatesRemoved > 0) ('✦ ${sum.duplicatesRemoved} duplicate${sum.duplicatesRemoved == 1 ? '' : 's'} left out', EditSection.order),
      if (sum != null) ('✦ Cut to ${sum.bpm.round()} BPM', EditSection.music),
      ('✦ Try a different look', EditSection.look),
      ('✦ Change the order', EditSection.order),
    ];
    final pairs = <(ImageProvider, ImageProvider)>[];
    for (final pv in s.previews) {
      final it = pv.item;
      if (it != null && it < widget.media.length && !widget.media[it].isVideo && pairs.length < 3) {
        pairs.add((FileImage(File(widget.media[it].path)), NetworkImage(_api.previewUrl(s.id, pv.shot))));
      }
    }
    return ForestScaffold(
      burst: _burst,
      glowAt: const Offset(0.5, 0.38),
      glowStrength: 0.8,
      child: SafeArea(
        child: Column(children: [
          TopBar(
            title: 'Your reel is ready',
            subtitle: [
              if (s.title?.isNotEmpty == true) s.title!,
              if (sum != null) '${sum.duration.round()} s',
              s.aspect,
            ].join(' · '),
            close: true,
            onBack: () => Navigator.of(context).popUntil((r) => r.isFirst),
          ),
          Expanded(
            child: ListView(physics: const BouncingScrollPhysics(), padding: const EdgeInsets.only(bottom: 16), children: [
              const SizedBox(height: 6),
              Center(
                child: PopIn(
                  child: Sparkles(
                    count: 6,
                    child: GestureDetector(
                      onTap: () => setState(() => _player.value.isPlaying ? _player.pause() : _player.play()),
                      child: Container(
                        width: pw,
                        height: ph,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(color: AtColors.aqua.withValues(alpha: 0.6), width: 1.5),
                          boxShadow: [
                            const BoxShadow(color: Color(0x99000000), blurRadius: 40, offset: Offset(0, 20)),
                            BoxShadow(color: AtColors.teal.withValues(alpha: 0.35), blurRadius: 50),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(21),
                          child: Stack(fit: StackFit.expand, children: [
                            if (_player.value.isInitialized)
                              FittedBox(
                                fit: BoxFit.cover,
                                child: SizedBox(width: _player.value.size.width, height: _player.value.size.height, child: VideoPlayer(_player)),
                              )
                            else if (s.posterPath != null)
                              Image.network(_api.url(s.posterPath!), fit: BoxFit.cover)
                            else
                              const ColoredBox(color: AtColors.surfaceHigh),
                            Positioned(
                              right: 10,
                              top: 10,
                              child: RoundIcon(
                                size: 34,
                                icon: _muted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                                label: _muted ? 'Sound on' : 'Mute',
                                onTap: () => setState(() {
                                  _muted = !_muted;
                                  _player.setVolume(_muted ? 0 : 1);
                                }),
                              ),
                            ),
                            Positioned(
                              left: 12,
                              right: 12,
                              bottom: 10,
                              child: ValueListenableBuilder(
                                valueListenable: _player,
                                builder: (_, v, __) {
                                  final d = v.duration.inMilliseconds;
                                  return ClipRRect(
                                    borderRadius: BorderRadius.circular(2),
                                    child: LinearProgressIndicator(
                                      value: d == 0 ? 0 : v.position.inMilliseconds / d,
                                      minHeight: 3,
                                      backgroundColor: const Color(0x40FFFFFF),
                                      color: AtColors.gold,
                                    ),
                                  );
                                },
                              ),
                            ),
                          ]),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                height: 38,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  itemCount: chips.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (_, i) => PopIn(
                    delay: Duration(milliseconds: 600 + 110 * i),
                    child: AtChip(label: chips[i].$1, onTap: () => _edit(chips[i].$2)),
                  ),
                ),
              ),
              if (pairs.isNotEmpty) ...[
                const Padding(
                  padding: EdgeInsets.fromLTRB(22, 18, 22, 8),
                  child: Text('Before → after, straight from the pot', style: AtText.label),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Row(children: [
                    for (var i = 0; i < pairs.length; i++) ...[
                      if (i > 0) const SizedBox(width: 10),
                      Expanded(
                        child: PopIn(
                          delay: Duration(milliseconds: 900 + 200 * i),
                          child: AspectRatio(
                            aspectRatio: 0.8,
                            child: BeforeAfter(before: pairs[i].$1, after: pairs[i].$2, radius: 12, labels: false, period: 4.5 + i * 0.4),
                          ),
                        ),
                      ),
                    ],
                  ]),
                ),
              ],
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
            child: Row(children: [
              Expanded(
                child: TealButton(
                  label: 'Share',
                  icon: Icons.ios_share_rounded,
                  height: 56,
                  onTap: () {
                    _player.pause();
                    fadeTo(context, ShareScreen(status: s));
                  },
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(width: 70, child: GhostButton(label: 'Edit', height: 56, onTap: () => _edit(EditSection.order))),
              const SizedBox(width: 10),
              SizedBox(
                width: 56,
                child: _saving != null
                    ? Center(child: CircularProgressIndicator(value: _saving, color: AtColors.teal, strokeWidth: 3))
                    : RoundIcon(
                        size: 56,
                        icon: _saved ? Icons.check_rounded : Icons.download_rounded,
                        label: 'Save to Photos',
                        onTap: _save,
                      ),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _ReelLoader extends StatefulWidget {
  const _ReelLoader(this.id);
  final String id;

  @override
  State<_ReelLoader> createState() => _ReelLoaderState();
}

class _ReelLoaderState extends State<_ReelLoader> {
  String? _error;

  @override
  void initState() {
    super.initState();
    ReelApi().status(widget.id).then((s) {
      if (!mounted) return;
      if (s.isDone) {
        fadeTo(context, ResultScreen(status: s), replace: true);
      } else {
        setState(() => _error = s.isFailed ? (s.error ?? 'This reel did not finish.') : 'Still brewing. Try again in a moment.');
      }
    }, onError: (Object e) {
      if (!mounted) return;
      if (e is ReelApiException && e.statusCode == 404) Session.instance.removeBrew(widget.id);
      setState(() => _error = e is ReelApiException && e.statusCode == 404 ? 'This reel has left the studio.' : '$e');
    });
  }

  @override
  Widget build(BuildContext context) => ForestScaffold(
        child: SafeArea(
          child: Column(children: [
            TopBar(title: 'Opening your reel', onBack: () => Navigator.of(context).pop()),
            Expanded(
              child: Center(
                child: _error == null
                    ? const FlameGlyph(size: 56)
                    : Padding(padding: const EdgeInsets.all(32), child: Text(_error!, textAlign: TextAlign.center, style: AtText.body)),
              ),
            ),
          ]),
        ),
      );
}
