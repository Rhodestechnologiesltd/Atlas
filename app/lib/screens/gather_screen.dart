import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../core/reel_api.dart';
import '../core/session.dart';
import '../theme.dart';
import '../ui/forest.dart';
import '../ui/kit.dart';
import '../widgets/haptics.dart';
import 'brewing_screen.dart';
import 'nav.dart';

const videoExt = {'mp4', 'mov', 'm4v', 'webm', 'mkv', '3gp', 'avi'};
const maxItems = 40;

/// Turns picker results into PickedMedia (photos and videos).
List<PickedMedia> toPicked(List<XFile> files) => [
      for (final f in files)
        PickedMedia(
          path: f.path,
          name: f.name,
          isVideo: videoExt.contains(f.name.split('.').last.toLowerCase()) || (f.mimeType ?? '').startsWith('video/'),
        )
    ];

/// Pick photos and videos, choose the vibe, length, size and music, then throw it all into the cauldron.
class GatherScreen extends StatefulWidget {
  const GatherScreen({super.key, this.initial = const []});
  final List<PickedMedia> initial;

  @override
  State<GatherScreen> createState() => _GatherScreenState();
}

class _GatherScreenState extends State<GatherScreen> {
  late final _media = <PickedMedia>[...widget.initial];
  final _title = TextEditingController();
  String _vibe = 'energetic';
  int _seconds = 30;
  String _aspect = '9:16';
  String? _songPath, _songName;
  bool _myOrder = false;

  @override
  void initState() {
    super.initState();
    if (_media.isEmpty) WidgetsBinding.instance.addPostFrameCallback((_) => _pick());
  }

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final left = maxItems - _media.length;
    if (left <= 0) return;
    final picked = await ImagePicker().pickMultipleMedia(limit: left >= 2 ? left : null);
    if (picked.isEmpty || !mounted) return;
    setState(() => _media.addAll(toPicked(picked).take(left)));
  }

  Future<void> _pickSong() async {
    if (_songPath != null) {
      setState(() => _songPath = _songName = null);
      return;
    }
    final files = await FilePicker.pickFiles(type: FileType.audio);
    if (files.isEmpty || files.first.path == null) return;
    setState(() {
      _songPath = files.first.path;
      _songName = files.first.name;
    });
  }

  bool get _pro => Session.instance.isPro;

  void _brew() {
    fadeTo(
      context,
      BrewingScreen(
        media: List.of(_media),
        settings: ReelSettings(
          vibe: _vibe,
          seconds: _seconds,
          aspect: _aspect,
          title: _title.text.trim().isEmpty ? null : _title.text.trim(),
          songPath: _songPath,
          edit: EditOptions(order: _myOrder ? 'manual' : 'smart', manualOrder: _myOrder ? List.generate(_media.length, (i) => i) : null),
        ),
      ),
      replace: true,
    );
  }

  void _move(int from, int to) {
    if (from == to) return;
    Haptics.sliderDetent();
    setState(() {
      _media.insert(to, _media.removeAt(from));
      _myOrder = true; // dragging means "keep my order"
    });
  }

  @override
  Widget build(BuildContext context) {
    final videos = _media.where((m) => m.isVideo).length;
    final w = (MediaQuery.sizeOf(context).width - 40 - 16) / 3;
    return ForestScaffold(
      glowStrength: 1,
      child: SafeArea(
        child: Column(children: [
          TopBar(
            title: 'Gather the ingredients',
            subtitle: _media.isEmpty
                ? 'Pick the photos and videos for your reel'
                : '${_media.length} picked · $videos video${videos == 1 ? '' : 's'} · hold and drag to reorder',
            onBack: () => Navigator.of(context).pop(),
          ),
          Expanded(
            child: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 20), physics: const BouncingScrollPhysics(), children: [
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (var i = 0; i < _media.length; i++)
                  PopIn(
                    key: ValueKey(_media[i].path),
                    delay: Duration(milliseconds: 50 * (i % 9)),
                    child: _Tile(
                      media: _media[i],
                      index: i,
                      size: w,
                      onRemove: () => setState(() => _media.removeAt(i)),
                      onMove: _move,
                    ),
                  ),
                if (_media.length < maxItems) _AddTile(size: w, onTap: _pick),
              ]),
              const SizedBox(height: 18),
              Glass(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('The recipe', style: AtText.titleSmall),
                  const SizedBox(height: 12),
                  _label('VIBE'),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final v in Vibe.all)
                      AtChip(label: v.label, selected: _vibe == v.id, onTap: () => setState(() => _vibe = v.id)),
                  ]),
                  const SizedBox(height: 14),
                  _label('LENGTH'),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final s in const [15, 30, 60, 0])
                      AtChip(
                        label: s == 0 ? 'Auto' : '$s s',
                        selected: _seconds == s,
                        pro: s == 60 && !_pro,
                        onTap: () => setState(() => _seconds = s),
                      ),
                  ]),
                  const SizedBox(height: 14),
                  _label('SIZE'),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final s in ReelSize.all)
                      AtChip(
                        label: s.id,
                        selected: _aspect == s.id,
                        pro: s.id != '9:16' && !_pro,
                        leading: _RatioIcon(s),
                        onTap: () => setState(() => _aspect = s.id),
                      ),
                  ]),
                  const SizedBox(height: 6),
                  const Text('You can export the other sizes for each app after it is made.', style: AtText.small),
                  const SizedBox(height: 14),
                  _label('MUSIC & ORDER'),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    AtChip(
                      label: _songName == null ? 'Your song' : _songName!,
                      selected: _songPath != null,
                      leading: Icon(_songPath == null ? Icons.library_music_outlined : Icons.close_rounded),
                      onTap: _pickSong,
                    ),
                    AtChip(
                      label: _myOrder ? 'My order' : 'Smart order',
                      selected: _myOrder,
                      leading: Icon(_myOrder ? Icons.format_list_numbered_rounded : Icons.auto_awesome_rounded),
                      onTap: () => setState(() => _myOrder = !_myOrder),
                    ),
                  ]),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _title,
                    maxLength: 40,
                    style: AtText.body,
                    decoration: InputDecoration(
                      hintText: 'Add a title (optional)',
                      counterText: '',
                      prefixIcon: const Icon(Icons.title_rounded, color: AtColors.teal),
                      filled: true,
                      fillColor: const Color(0x14EAF6F2),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                    ),
                  ),
                ]),
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
            child: TealButton(label: 'Throw into the cauldron', flame: true, onTap: _media.isEmpty ? null : _brew),
          ),
        ]),
      ),
    );
  }

  Widget _label(String t) => Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(t, style: Theme.of(context).textTheme.labelSmall));
}

class _RatioIcon extends StatelessWidget {
  const _RatioIcon(this.size);
  final ReelSize size;

  @override
  Widget build(BuildContext context) {
    final scale = 15 / (size.w > size.h ? size.w : size.h);
    return Container(
      width: size.w * scale,
      height: size.h * scale,
      decoration: BoxDecoration(border: Border.all(color: IconTheme.of(context).color ?? AtColors.textHi, width: 1.5), borderRadius: BorderRadius.circular(2)),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.media, required this.index, required this.size, required this.onRemove, required this.onMove});
  final PickedMedia media;
  final int index;
  final double size;
  final VoidCallback onRemove;
  final void Function(int from, int to) onMove;

  Widget _face({bool lifted = false}) => Container(
        width: size,
        height: size * 1.2,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          boxShadow: lifted ? [BoxShadow(color: AtColors.teal.withValues(alpha: 0.6), blurRadius: 20)] : null,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: Stack(fit: StackFit.expand, children: [
            if (media.isVideo)
              const DecoratedBox(
                decoration: BoxDecoration(gradient: LinearGradient(colors: [AtColors.surfaceHigh, AtColors.forest], begin: Alignment.topLeft, end: Alignment.bottomRight)),
                child: Icon(Icons.play_circle_fill_rounded, size: 34, color: AtColors.teal),
              )
            else
              Image.file(File(media.path), fit: BoxFit.cover, cacheWidth: 300),
            Positioned(
              right: 6,
              top: 6,
              child: Container(
                width: 23,
                height: 23,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: AtColors.teal, shape: BoxShape.circle, boxShadow: [BoxShadow(color: AtColors.teal.withValues(alpha: 0.7), blurRadius: 10)]),
                child: Text('${index + 1}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AtColors.onTeal)),
              ),
            ),
            if (media.isVideo)
              const Positioned(
                left: 6,
                bottom: 6,
                child: DecoratedBox(
                  decoration: BoxDecoration(color: Color(0x99000000), borderRadius: BorderRadius.all(Radius.circular(7))),
                  child: Padding(padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2), child: Text('VIDEO', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800))),
                ),
              ),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) => DragTarget<int>(
        onWillAcceptWithDetails: (d) => d.data != index,
        onAcceptWithDetails: (d) => onMove(d.data, index),
        builder: (context, cand, _) => LongPressDraggable<int>(
          data: index,
          hapticFeedbackOnStart: true,
          feedback: Transform.scale(scale: 1.08, child: Material(color: Colors.transparent, child: _face(lifted: true))),
          childWhenDragging: Opacity(opacity: 0.25, child: _face()),
          child: Stack(children: [
            AnimatedScale(scale: cand.isNotEmpty ? 0.92 : 1, duration: AtMotion.fast, child: _face()),
            Positioned(
              left: 4,
              top: 4,
              child: Semantics(
                button: true,
                label: 'Remove ${media.name}',
                child: GestureDetector(
                  onTap: onRemove,
                  child: Container(
                    padding: const EdgeInsets.all(5),
                    decoration: const BoxDecoration(color: Color(0x99000000), shape: BoxShape.circle),
                    child: const Icon(Icons.close_rounded, size: 13),
                  ),
                ),
              ),
            ),
          ]),
        ),
      );
}

class _AddTile extends StatefulWidget {
  const _AddTile({required this.size, required this.onTap});
  final double size;
  final VoidCallback onTap;

  @override
  State<_AddTile> createState() => _AddTileState();
}

class _AddTileState extends State<_AddTile> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400))..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: 'Add photos and videos',
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedBuilder(
            animation: _c,
            builder: (_, __) => Container(
              width: widget.size,
              height: widget.size * 1.2,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AtColors.aqua.withValues(alpha: 0.35 + 0.4 * _c.value), width: 1.5),
                color: AtColors.teal.withValues(alpha: 0.05 + 0.06 * _c.value),
              ),
              child: const Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(Icons.add_rounded, color: AtColors.aqua, size: 26),
                SizedBox(height: 2),
                Text('Add more', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AtColors.aqua)),
              ]),
            ),
          ),
        ),
      );
}
