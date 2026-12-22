import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../core/reel_api.dart';
import '../core/session.dart';
import '../theme.dart';
import '../ui/cauldron.dart';
import '../ui/forest.dart';
import '../ui/kit.dart';
import '../widgets/haptics.dart';
import 'nav.dart';
import 'result_screen.dart';

/// The cauldron at work: photos are thrown in as the studio reads them, each finished shot rises out
/// of the steam, and the "fresh from the pot" card wipes from the original to the refined shot.
class BrewingScreen extends StatefulWidget {
  const BrewingScreen({super.key, required this.media, required this.settings, this.remixOf, this.useSong = true});
  final List<PickedMedia> media;
  final ReelSettings settings;
  final String? remixOf; // remake from an existing reel's uploads
  final bool useSong;

  @override
  State<BrewingScreen> createState() => _BrewingScreenState();
}

class _BrewingScreenState extends State<BrewingScreen> {
  final _api = ReelApi();
  final _pot = CauldronController();
  final _cancel = CancelToken();
  StreamSubscription<ReelStatus>? _sub;
  Timer? _uploadShow;
  double _progress = 0;
  String _message = 'Heating the cauldron';
  String? _error;
  int? _lastItem;
  int _previews = 0;
  ImageProvider? _before, _after;
  String _chip = '✦ Reading your shots';
  late final DateTime _started = DateTime.now();

  static const _chips = {
    'night': '✦ Night shot brightened',
    'golden': '✦ Evening light kept warm',
    'morning': '✦ Morning light balanced',
    'day': '✦ Light and colour balanced',
  };

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _sub?.cancel();
    _uploadShow?.cancel();
    if (_progress < 1) _cancel.cancel();
    super.dispose();
  }

  List<int> get _photoIdx => [for (var i = 0; i < widget.media.length; i++) if (!widget.media[i].isVideo) i];

  Future<void> _start() async {
    setState(() {
      _error = null;
      _progress = 0;
      _message = widget.remixOf == null ? 'Sending your shots to the studio' : 'Remaking from your shots';
    });
    // While the files upload, throw the photos in one by one.
    var k = 0;
    _uploadShow = Timer.periodic(const Duration(milliseconds: 1600), (_) {
      final photos = _photoIdx;
      if (photos.isEmpty) return;
      _pot.throwIn(FileImage(File(widget.media[photos[k++ % photos.length]].path)));
    });
    try {
      final s = widget.settings;
      final id = widget.remixOf != null
          ? await _api.remix(widget.remixOf!, s, useSong: widget.useSong)
          : await _api.createReel(
              media: widget.media,
              vibe: s.vibe,
              seconds: s.seconds,
              title: s.title,
              songPath: s.songPath,
              edit: s.edit,
              aspect: s.aspect,
              recipe: s.recipe?.id,
              cancel: _cancel,
              onUpload: (p) {
                if (mounted) setState(() => _progress = 0.12 * p);
              },
            );
      _uploadShow?.cancel();
      _sub = _api.watch(id).listen(_onStatus, onError: (Object e) => _fail(e));
    } catch (e) {
      _uploadShow?.cancel();
      if (e is ReelApiException && e.needsPro && mounted) {
        final ok = await goPro(context, reason: e.message);
        if (ok && mounted) return _start();
        if (mounted) Navigator.of(context).pop();
        return;
      }
      _fail(e);
    }
  }

  void _fail(Object e) {
    if (!mounted) return;
    Haptics.error();
    setState(() => _error = '$e'.replaceFirst('Exception: ', ''));
  }

  void _onStatus(ReelStatus s) {
    if (!mounted) return;
    final item = s.currentItem;
    if (item != null && item != _lastItem && item < widget.media.length) {
      _lastItem = item;
      final m = widget.media[item];
      if (!m.isVideo) _pot.throwIn(FileImage(File(m.path)));
    }
    while (_previews < s.previews.length) {
      final pv = s.previews[_previews++];
      final after = NetworkImage(_api.previewUrl(s.id, pv.shot));
      _pot.emerge(after);
      final it = pv.item;
      if (it != null && it < widget.media.length && !widget.media[it].isVideo) {
        _before = FileImage(File(widget.media[it].path));
        _after = after;
      } else {
        _before = null;
        _after = after;
      }
      _chip = _chips[pv.light] ?? _chip;
      Haptics.sliderDetent();
    }
    setState(() {
      _progress = 0.12 + 0.88 * s.progress;
      _message = s.message;
    });
    if (s.isFailed) {
      _fail(s.error ?? 'Something went wrong');
    } else if (s.isDone) {
      Haptics.refinementReady();
      final summary = s.summary;
      Session.instance.addBrew(Brew(
        id: s.id,
        kind: 'reel',
        title: s.title?.isNotEmpty == true ? s.title! : (widget.settings.recipe?.name ?? 'Reel'),
        created: DateTime.now(),
        aspect: s.aspect,
        posterUrl: s.posterPath,
        seconds: summary?.duration,
        shots: summary == null ? null : summary.cuts + 1,
      ));
      Session.instance.refreshAccount();
      _pot.flare(1.6);
      Future.delayed(const Duration(milliseconds: 900), () {
        if (mounted) fadeTo(context, ResultScreen(status: s, media: widget.media, settings: widget.settings), replace: true);
      });
    }
  }

  String get _eta {
    final secs = DateTime.now().difference(_started).inSeconds;
    if (_progress < 0.2 || secs < 4) return 'warming up';
    final left = (secs / _progress * (1 - _progress)).round();
    return left < 10 ? 'almost there' : 'about ${left < 60 ? '$left s' : '${(left / 60).ceil()} min'} left';
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final k = size.width / 390;
    return ListenableBuilder(
      listenable: Session.instance,
      builder: (context, _) => ForestScaffold(
        moon: false,
        shade: false,
        glowStrength: 0.4,
        child: Stack(children: [
          Positioned(left: 0, right: 0, top: 180 * k, child: Cauldron(controller: _pot, sound: Session.instance.soundOn && _error == null)),
          const IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xB3040907), Color(0x00040907), Color(0x00040907), Color(0xE6040907)],
                  stops: [0, 0.16, 0.84, 1],
                ),
              ),
              child: SizedBox.expand(),
            ),
          ),
          SafeArea(
            child: Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 16, 0),
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(_error == null ? 'Brewing your reel…' : 'The cauldron spilled', style: AtText.title.copyWith(fontSize: 25)),
                      const SizedBox(height: 4),
                      AnimatedSwitcher(
                        duration: AtMotion.medium,
                        child: Text(_error ?? _message, key: ValueKey(_error ?? _message), style: AtText.goldNote, maxLines: 2),
                      ),
                    ]),
                  ),
                  RoundIcon(
                    icon: Session.instance.soundOn ? Icons.volume_up_rounded : Icons.volume_off_rounded,
                    label: Session.instance.soundOn ? 'Turn fire sound off' : 'Turn fire sound on',
                    onTap: () => Session.instance.setSound(!Session.instance.soundOn),
                  ),
                ]),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: 100 * k,
                height: 178 * k,
                child: AnimatedSwitcher(
                  duration: AtMotion.slow,
                  child: _after == null
                      ? const SizedBox.shrink()
                      : Column(key: ValueKey(_previews), children: [
                          const Text('Fresh from the pot', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AtColors.gold)),
                          const SizedBox(height: 5),
                          Expanded(
                            child: Container(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: AtColors.aqua.withValues(alpha: 0.7), width: 1.5),
                                boxShadow: [BoxShadow(color: AtColors.teal.withValues(alpha: 0.35), blurRadius: 24)],
                              ),
                              child: _before == null
                                  ? ClipRRect(borderRadius: BorderRadius.circular(15), child: Image(image: _after!, fit: BoxFit.cover))
                                  : BeforeAfter(before: _before!, after: _after!, radius: 15, labels: false, period: 3.2),
                            ),
                          ),
                        ]),
                ),
              ),
              const Spacer(),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
                child: _error != null
                    ? Row(children: [
                        Expanded(child: GhostButton(label: 'Back', onTap: () => Navigator.of(context).pop())),
                        const SizedBox(width: 10),
                        Expanded(child: TealButton(label: 'Try again', icon: Icons.refresh_rounded, onTap: _start)),
                      ])
                    : Column(children: [
                        AnimatedSwitcher(
                          duration: AtMotion.medium,
                          transitionBuilder: (c, a) => FadeTransition(opacity: a, child: SlideTransition(position: Tween(begin: const Offset(0, 0.4), end: Offset.zero).animate(a), child: c)),
                          child: Container(
                            key: ValueKey(_chip),
                            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
                            decoration: BoxDecoration(
                              color: const Color(0xB3040907),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: AtColors.teal.withValues(alpha: 0.6)),
                            ),
                            child: Text(_chip, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFFCFFAF4))),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TweenAnimationBuilder<double>(
                          tween: Tween(end: _progress),
                          duration: AtMotion.slow,
                          builder: (_, v, __) => Container(
                            height: 8,
                            decoration: BoxDecoration(color: const Color(0x24EAF6F2), borderRadius: BorderRadius.circular(4)),
                            alignment: Alignment.centerLeft,
                            child: FractionallySizedBox(
                              widthFactor: v.clamp(0.02, 1.0),
                              child: Container(
                                decoration: BoxDecoration(
                                  gradient: AtColors.brandGradient,
                                  borderRadius: BorderRadius.circular(4),
                                  boxShadow: [BoxShadow(color: AtColors.teal.withValues(alpha: 0.8), blurRadius: 12)],
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(children: [
                          Text(
                              widget.settings.recipe != null
                                  ? '${widget.settings.recipe!.name} · ${widget.settings.recipe!.bpm.round()} BPM'
                                  : 'Cutting to the beat · ${widget.settings.aspect}',
                              style: AtText.small),
                          const Spacer(),
                          Text(_eta, style: AtText.small),
                        ]),
                      ]),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}
