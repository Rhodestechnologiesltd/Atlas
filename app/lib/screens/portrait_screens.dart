import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:gal/gal.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../core/reel_api.dart';
import '../core/review.dart';
import '../core/session.dart';
import '../theme.dart';
import '../ui/cauldron.dart';
import '../ui/forest.dart';
import '../ui/kit.dart';
import '../widgets/haptics.dart';
import 'gather_screen.dart';
import 'looks_screens.dart';
import 'nav.dart';

/// The selfie goes into the cauldron; the new looks rise out of it.
class PortraitBrewingScreen extends StatefulWidget {
  const PortraitBrewingScreen({super.key, required this.look, required this.selfie, required this.count, required this.consent});
  final Look look;
  final String selfie;
  final int count;
  final bool consent;

  @override
  State<PortraitBrewingScreen> createState() => _PortraitBrewingScreenState();
}

class _PortraitBrewingScreenState extends State<PortraitBrewingScreen> {
  final _api = ReelApi();
  final _pot = CauldronController();
  StreamSubscription<PortraitStatus>? _sub;
  Timer? _again;
  String _message = 'Heating the cauldron';
  double _progress = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _sub?.cancel();
    _again?.cancel();
    super.dispose();
  }

  Future<void> _start() async {
    setState(() {
      _error = null;
      _progress = 0;
      _message = 'Sending your selfie';
    });
    Future.delayed(const Duration(milliseconds: 500), () => _pot.throwIn(FileImage(File(widget.selfie))));
    _again = Timer.periodic(const Duration(milliseconds: 3400), (_) => _pot.flare(1.0));
    try {
      final id = await _api.createPortrait(selfiePath: widget.selfie, look: widget.look.id, count: widget.count, consent: widget.consent);
      _sub = _api.watchPortrait(id).listen(_onStatus, onError: (Object e) => _fail(e));
    } catch (e) {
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
    _again?.cancel();
    if (!mounted) return;
    Haptics.error();
    setState(() => _error = '$e'.replaceFirst('Exception: ', ''));
  }

  void _onStatus(PortraitStatus s) {
    if (!mounted) return;
    setState(() {
      _progress = s.progress;
      _message = s.message;
    });
    if (s.isFailed) return _fail(s.error ?? 'Something went wrong');
    if (!s.isDone) return;
    _again?.cancel();
    Haptics.refinementReady();
    Session.instance.addBrew(Brew(
      id: s.id,
      kind: 'portrait',
      title: widget.look.name,
      created: DateTime.now(),
      posterUrl: s.images.isEmpty ? null : s.images.first,
      lookId: widget.look.id,
      imageCount: s.images.length,
    ));
    Session.instance.refreshAccount();
    for (var i = 0; i < s.images.length && i < 4; i++) {
      Future.delayed(Duration(milliseconds: 350 * i), () => _pot.emerge(NetworkImage(_api.url(s.images[i]))));
    }
    _pot.flare(1.6);
    Future.delayed(Duration(milliseconds: 1600 + 250 * s.images.length.clamp(0, 4)), () {
      if (mounted) fadeTo(context, PortraitResultScreen(status: s, look: widget.look, selfiePath: widget.selfie), replace: true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final k = MediaQuery.sizeOf(context).width / 390;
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
                      Text(_error == null ? 'Brewing your look…' : 'The cauldron spilled', style: AtText.title.copyWith(fontSize: 25)),
                      const SizedBox(height: 4),
                      Text(_error ?? '${widget.look.name} · $_message', style: AtText.goldNote, maxLines: 2),
                    ]),
                  ),
                  RoundIcon(
                    icon: Session.instance.soundOn ? Icons.volume_up_rounded : Icons.volume_off_rounded,
                    label: 'Fire sound',
                    onTap: () => Session.instance.setSound(!Session.instance.soundOn),
                  ),
                ]),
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
                        TweenAnimationBuilder<double>(
                          tween: Tween(end: _progress),
                          duration: AtMotion.slow,
                          builder: (_, v, __) => ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(value: v.clamp(0.03, 1.0), minHeight: 8, backgroundColor: const Color(0x24EAF6F2), color: AtColors.teal),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text('${widget.count} version${widget.count == 1 ? '' : 's'} · usually under a minute', style: AtText.small),
                      ]),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// The new looks: a big reveal (hold to see the selfie), the versions, other looks, save and share.
class PortraitResultScreen extends StatefulWidget {
  const PortraitResultScreen({super.key, required this.status, this.look, this.selfiePath});
  final PortraitStatus status;
  final Look? look;
  final String? selfiePath;

  static Widget load(String id) => _PortraitLoader(id);

  @override
  State<PortraitResultScreen> createState() => _PortraitResultScreenState();
}

class _PortraitResultScreenState extends State<PortraitResultScreen> {
  final _api = ReelApi();
  final _burst = ValueNotifier<Offset?>(null);
  int _shown = 0;
  bool _peek = false;
  bool _busy = false;

  PortraitStatus get s => widget.status;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final size = MediaQuery.sizeOf(context);
      Future.delayed(const Duration(milliseconds: 900), () => _burst.value = Offset(size.width / 2, size.height * 0.33));
    });
  }

  @override
  void dispose() {
    _burst.dispose();
    super.dispose();
  }

  Future<String> _file(int i) async {
    final dir = await getTemporaryDirectory();
    final path = '${dir.path}/AtLast_${s.id.substring(0, 8)}_$i.jpg';
    if (!await File(path).exists()) await _api.downloadUrl(s.images[i], path);
    return path;
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    try {
      if (!await Gal.hasAccess(toAlbum: true) && !await Gal.requestAccess(toAlbum: true)) {
        if (mounted) toast(context, 'Allow Photos access in Settings to save.');
        return;
      }
      await Gal.putImage(await _file(_shown), album: 'AtLast');
      Haptics.refinementReady();
      if (mounted) toast(context, 'Saved to your Photos');
      ReviewPrompt.happyMoment();
    } catch (e) {
      if (mounted) toast(context, '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _share() async {
    final f = await _file(_shown);
    if (!mounted) return;
    final box = context.findRenderObject() as RenderBox?;
    await SharePlus.instance.share(ShareParams(
      files: [XFile(f, mimeType: 'image/jpeg')],
      sharePositionOrigin: box == null ? null : box.localToGlobal(Offset.zero) & box.size,
    ));
  }

  Future<void> _toReel() async {
    setState(() => _busy = true);
    try {
      final files = [for (var i = 0; i < s.images.length; i++) await _file(i)];
      if (!mounted) return;
      fadeTo(context, GatherScreen(initial: [for (final f in files) PickedMedia(path: f, name: f.split('/').last, isVideo: false)]));
    } catch (e) {
      if (mounted) toast(context, '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final bigW = w * 0.68;
    final selfie = widget.selfiePath != null
        ? FileImage(File(widget.selfiePath!)) as ImageProvider
        : (s.selfieUrl != null ? NetworkImage(_api.url(s.selfieUrl!)) : null);
    return ForestScaffold(
      burst: _burst,
      glowAt: const Offset(0.5, 0.35),
      glowStrength: 0.8,
      child: SafeArea(
        child: Column(children: [
          TopBar(
            title: 'Fresh from the cauldron',
            subtitle: '${widget.look?.name ?? 'Your look'} · ${s.images.length} version${s.images.length == 1 ? '' : 's'}',
            close: true,
            onBack: () => Navigator.of(context).popUntil((r) => r.isFirst),
          ),
          Expanded(
            child: ListView(physics: const BouncingScrollPhysics(), children: [
              const SizedBox(height: 6),
              Center(
                child: Sparkles(
                  count: 6,
                  child: GestureDetector(
                    onLongPressStart: (_) => setState(() => _peek = true),
                    onLongPressEnd: (_) => setState(() => _peek = false),
                    child: Container(
                      width: bigW,
                      height: bigW * 4 / 3,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: AtColors.gold.withValues(alpha: 0.7), width: 1.5),
                        boxShadow: [
                          const BoxShadow(color: Color(0x99000000), blurRadius: 40, offset: Offset(0, 20)),
                          BoxShadow(color: AtColors.teal.withValues(alpha: 0.35), blurRadius: 50),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(19),
                        child: Stack(fit: StackFit.expand, children: [
                          if (selfie != null) Image(image: selfie, fit: BoxFit.cover),
                          AnimatedOpacity(
                            opacity: _peek ? 0 : 1,
                            duration: AtMotion.fast,
                            child: TweenAnimationBuilder<double>(
                              key: ValueKey(_shown),
                              tween: Tween(begin: 0, end: 1),
                              duration: const Duration(milliseconds: 1300),
                              curve: Curves.easeOutCubic,
                              builder: (_, v, child) => ClipPath(clipper: _CircleReveal(v), child: child),
                              child: Image.network(_api.url(s.images[_shown]), fit: BoxFit.cover),
                            ),
                          ),
                          if (selfie != null)
                            Positioned(
                              left: 10,
                              bottom: 10,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                                decoration: BoxDecoration(color: const Color(0x8C000000), borderRadius: BorderRadius.circular(9)),
                                child: Text(_peek ? 'Before' : 'Hold to see before', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                              ),
                            ),
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              if (s.images.length > 1)
                SizedBox(
                  height: 72,
                  child: Center(
                    child: ListView.separated(
                      shrinkWrap: true,
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      itemCount: s.images.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 8),
                      itemBuilder: (_, i) => PopIn(
                        delay: Duration(milliseconds: 700 + 100 * i),
                        child: GestureDetector(
                          onTap: () {
                            Haptics.tileTap();
                            setState(() => _shown = i);
                          },
                          child: AnimatedContainer(
                            duration: AtMotion.medium,
                            width: 54,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: i == _shown ? AtColors.teal : AtColors.stroke, width: i == _shown ? 2 : 1),
                            ),
                            child: ClipRRect(borderRadius: BorderRadius.circular(9), child: Image.network(_api.url(s.images[i]), fit: BoxFit.cover)),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              if (widget.look != null && widget.selfiePath != null) _Others(look: widget.look!, selfie: widget.selfiePath!),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
            child: Row(children: [
              RoundIcon(size: 56, icon: Icons.download_rounded, label: 'Save to Photos', onTap: _busy ? null : _save),
              const SizedBox(width: 10),
              RoundIcon(size: 56, icon: Icons.ios_share_rounded, label: 'Share', onTap: _share),
              const SizedBox(width: 10),
              Expanded(child: TealButton(label: 'Put it in a reel', height: 56, busy: _busy, onTap: _toReel)),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _CircleReveal extends CustomClipper<Path> {
  _CircleReveal(this.v);
  final double v;
  @override
  Path getClip(Size size) => Path()..addOval(Rect.fromCircle(center: Offset(size.width / 2, size.height * 0.4), radius: size.longestSide * 0.85 * v));
  @override
  bool shouldReclip(_CircleReveal old) => old.v != v;
}

class _Others extends StatelessWidget {
  const _Others({required this.look, required this.selfie});
  final Look look;
  final String selfie;

  @override
  Widget build(BuildContext context) => FutureBuilder<LookCatalog>(
        future: loadLooks(),
        builder: (context, snap) {
          final others = (snap.data?.looks ?? const <Look>[]).where((l) => l.group == look.group && l.id != look.id).take(8).toList();
          if (others.isEmpty) return const SizedBox.shrink();
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Padding(padding: EdgeInsets.fromLTRB(22, 16, 22, 8), child: Text('Same selfie, another look', style: AtText.label)),
            SizedBox(
              height: 118,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                itemCount: others.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (_, i) => GestureDetector(
                  onTap: () => fadeTo(context, LookScreen(look: others[i], selfie: selfie)),
                  child: SizedBox(
                    width: 72,
                    child: Column(children: [
                      Expanded(child: ClipRRect(borderRadius: BorderRadius.circular(12), child: LookCover(look: others[i]))),
                      const SizedBox(height: 4),
                      Text(others[i].name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700)),
                    ]),
                  ),
                ),
              ),
            ),
          ]);
        },
      );
}

class _PortraitLoader extends StatefulWidget {
  const _PortraitLoader(this.id);
  final String id;

  @override
  State<_PortraitLoader> createState() => _PortraitLoaderState();
}

class _PortraitLoaderState extends State<_PortraitLoader> {
  String? _error;

  @override
  void initState() {
    super.initState();
    ReelApi().portrait(widget.id).then((s) async {
      if (!mounted) return;
      if (!s.isDone || s.images.isEmpty) {
        setState(() => _error = s.isFailed ? (s.error ?? 'This look did not finish.') : 'Still brewing. Try again in a moment.');
        return;
      }
      Look? look;
      try {
        look = (await loadLooks()).looks.where((l) => l.id == s.look).firstOrNull;
      } catch (_) {}
      if (mounted) fadeTo(context, PortraitResultScreen(status: s, look: look), replace: true);
    }, onError: (Object e) {
      if (!mounted) return;
      if (e is ReelApiException && e.statusCode == 404) Session.instance.removeBrew(widget.id);
      setState(() => _error = e is ReelApiException && e.statusCode == 404 ? 'This look has left the studio.' : '$e');
    });
  }

  @override
  Widget build(BuildContext context) => ForestScaffold(
        child: SafeArea(
          child: Column(children: [
            TopBar(title: 'Opening your look', onBack: () => Navigator.of(context).pop()),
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
