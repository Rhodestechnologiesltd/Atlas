import 'dart:io';

import 'package:flutter/material.dart';

import '../core/reel_api.dart';
import '../theme.dart';
import '../widgets/haptics.dart';
import '../widgets/neon_button.dart';
import '../widgets/media_thumb.dart';

enum EditSection { order, items, light, look, fineTune, video, music }

class EditResult {
  EditResult(this.settings, this.useSong);
  final ReelSettings settings;
  final bool useSong;
}

/// Opens the "Edit reel" panel, scrolled to [section]. Returns the new settings, or null if closed.
Future<EditResult?> showEditSheet(
  BuildContext context, {
  required List<PickedMedia> media,
  required ReelSettings settings,
  required bool hasSong,
  EditSection section = EditSection.order,
}) =>
    showModalBottomSheet<EditResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _EditSheet(media: media, settings: settings, hasSong: hasSong, section: section),
    );

class _EditSheet extends StatefulWidget {
  const _EditSheet({required this.media, required this.settings, required this.hasSong, required this.section});
  final List<PickedMedia> media;
  final ReelSettings settings;
  final bool hasSong;
  final EditSection section;

  @override
  State<_EditSheet> createState() => _EditSheetState();
}

class _EditSheetState extends State<_EditSheet> {
  late final EditOptions _e = widget.settings.edit.copy();
  late String _vibe = widget.settings.vibe;
  late int _seconds = widget.settings.seconds;
  late final _title = TextEditingController(text: widget.settings.title ?? '');
  late bool _useSong = widget.hasSong;
  late List<int> _order; // indices into media, in the user's order
  late Set<int> _included;
  final _keys = {for (final s in EditSection.values) s: GlobalKey()};

  @override
  void initState() {
    super.initState();
    final all = List.generate(widget.media.length, (i) => i);
    if (_e.order == 'manual' && _e.manualOrder.isNotEmpty) {
      _order = [..._e.manualOrder.where((i) => i < all.length), ...all.where((i) => !_e.manualOrder.contains(i))];
      _included = _e.manualOrder.toSet();
    } else {
      _order = all;
      _included = all.toSet();
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _keys[widget.section]?.currentContext;
      if (ctx != null) Scrollable.ensureVisible(ctx, duration: AtMotion.medium, curve: AtMotion.curve);
    });
  }

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  void _done() {
    if (_e.order == 'manual') {
      _e.manualOrder = [for (final i in _order) if (_included.contains(i)) i];
    }
    Navigator.of(context).pop(EditResult(
      ReelSettings(
        vibe: _vibe,
        seconds: _seconds,
        title: _title.text.trim().isEmpty ? null : _title.text.trim(),
        edit: _e,
      ),
      _useSong,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final manualOk = _e.order != 'manual' || _included.isNotEmpty;
    return DraggableScrollableSheet(
      initialChildSize: 0.88,
      maxChildSize: 0.95,
      minChildSize: 0.5,
      builder: (_, scroll) => Container(
        decoration: const BoxDecoration(
          color: AtColors.surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          border: Border(top: BorderSide(color: AtColors.stroke)),
        ),
        child: Column(children: [
          const SizedBox(height: 10),
          Container(width: 44, height: 5, decoration: BoxDecoration(color: AtColors.stroke, borderRadius: BorderRadius.circular(3))),
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 14, 12, 4),
            child: Row(children: [
              Text('Edit reel', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
              const Spacer(),
              TextButton(
                onPressed: () => setState(() {
                  _e
                    ..light = 'auto'
                    ..look = 'none'
                    ..brightness = 0
                    ..contrast = 0
                    ..saturation = 0
                    ..warmth = 0
                    ..denoise = true
                    ..stabilize = false;
                }),
                child: const Text('Reset look'),
              ),
            ]),
          ),
          Expanded(
            child: ListView(controller: scroll, padding: const EdgeInsets.fromLTRB(18, 0, 18, 24), children: [
              _header(EditSection.order, 'ORDER', 'Choose the sequence, or leave some out'),
              _Choice(
                options: const [('smart', 'Smart order'), ('manual', 'My order')],
                value: _e.order,
                onChanged: (v) => setState(() => _e.order = v),
              ),
              if (_e.order == 'manual') ...[
                const SizedBox(height: 8),
                const Text('Hold and drag to reorder. Switch off to leave an item out.',
                    style: TextStyle(color: AtColors.textLo, fontSize: 12)),
                const SizedBox(height: 8),
                ReorderableListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: _order.length,
                  onReorder: (from, to) => setState(() {
                    if (to > from) to -= 1;
                    _order.insert(to, _order.removeAt(from));
                  }),
                  itemBuilder: (_, k) {
                    final i = _order[k];
                    final on = _included.contains(i);
                    return Padding(
                      key: ValueKey(i),
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(children: [
                        SizedBox(
                          height: 56,
                          child: MediaThumb(media: widget.media[i], width: 56, dimmed: !on),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            on ? '${[for (final j in _order) if (_included.contains(j)) j].indexOf(i) + 1}. '
                                '${widget.media[i].isVideo ? 'Video' : 'Photo'}' : 'Left out',
                            style: TextStyle(color: on ? AtColors.textHi : AtColors.textLo, fontWeight: FontWeight.w600),
                          ),
                        ),
                        Switch(
                          value: on,
                          activeThumbColor: AtColors.cyan,
                          onChanged: (v) => setState(() => v ? _included.add(i) : _included.remove(i)),
                        ),
                        const Icon(Icons.drag_handle_rounded, color: AtColors.textLo),
                      ]),
                    );
                  },
                ),
              ] else
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text('Moments follow the time they were taken; Energetic reels open with the best shot.',
                      style: TextStyle(color: AtColors.textLo, fontSize: 12)),
                ),

              _header(EditSection.items, 'EACH PHOTO & VIDEO', 'Tap one to adjust it on its own'),
              SizedBox(
                height: 112,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _order.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 10),
                  itemBuilder: (_, k) {
                    final i = _order[k];
                    final edited = !(_e.perItem[i]?.isEmpty ?? true);
                    return GestureDetector(
                      onTap: () async {
                        Haptics.tileTap();
                        final res = await showItemEditor(context, widget.media[i], _e.perItem[i] ?? ItemEdit(), k + 1);
                        if (res == null) return;
                        setState(() {
                          if (res.isEmpty) {
                            _e.perItem.remove(i);
                          } else {
                            _e.perItem[i] = res;
                          }
                        });
                      },
                      child: Stack(clipBehavior: Clip.none, children: [
                        SizedBox(height: 112, child: MediaThumb(media: widget.media[i], width: 64, index: k + 1)),
                        if (edited)
                          Positioned(
                            right: -4,
                            bottom: -4,
                            child: Container(
                              padding: const EdgeInsets.all(4),
                              decoration: const BoxDecoration(gradient: AtColors.brandGradient, shape: BoxShape.circle),
                              child: const Icon(Icons.tune_rounded, size: 12),
                            ),
                          ),
                      ]),
                    );
                  },
                ),
              ),

              _header(EditSection.light, 'LIGHT', 'How night, evening and morning shots are corrected'),
              _Tiles(
                options: const [
                  ('auto', 'Auto', 'Fixes each shot for its time of day', Icons.auto_awesome_rounded),
                  ('natural', 'Natural', 'Keep the light as shot', Icons.camera_alt_rounded),
                  ('bright', 'Brighter', 'Lift every shot a little more', Icons.wb_sunny_rounded),
                  ('moody', 'Moody', 'Deeper shadows, richer contrast', Icons.nights_stay_rounded),
                ],
                value: _e.light,
                onChanged: (v) => setState(() => _e.light = v),
              ),
              _Toggle(
                title: 'Clean up night grain',
                subtitle: 'Smooths noise in dark shots before brightening them',
                value: _e.denoise,
                onChanged: (v) => setState(() => _e.denoise = v),
              ),

              _header(EditSection.look, 'LOOK', 'A colour style for the whole reel'),
              SizedBox(
                height: 96,
                child: ListView(scrollDirection: Axis.horizontal, children: [
                  for (final (id, label, colors) in _looks)
                    Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: _LookTile(
                        label: label,
                        colors: colors,
                        selected: _e.look == id,
                        onTap: () => setState(() => _e.look = id),
                      ),
                    ),
                ]),
              ),

              _header(EditSection.fineTune, 'FINE-TUNE', 'Applied on top of the automatic fix'),
              _Slider(label: 'Brightness', value: _e.brightness, onChanged: (v) => setState(() => _e.brightness = v)),
              _Slider(label: 'Contrast', value: _e.contrast, onChanged: (v) => setState(() => _e.contrast = v)),
              _Slider(label: 'Saturation', value: _e.saturation, onChanged: (v) => setState(() => _e.saturation = v)),
              _Slider(label: 'Warmth', value: _e.warmth, onChanged: (v) => setState(() => _e.warmth = v)),

              _header(EditSection.video, 'VIDEO', null),
              _Toggle(
                title: 'Steady shaky videos',
                subtitle: 'Stabilises handheld clips (takes a little longer)',
                value: _e.stabilize,
                onChanged: (v) => setState(() => _e.stabilize = v),
              ),

              _header(EditSection.music, 'MUSIC & PACE', null),
              _Choice(
                options: const [('energetic', 'Energetic'), ('chill', 'Chill'), ('cinematic', 'Cinematic')],
                value: _vibe,
                onChanged: (v) => setState(() => _vibe = v),
              ),
              const SizedBox(height: 10),
              _Choice(
                options: const [('15', '15s'), ('30', '30s'), ('60', '60s'), ('0', 'Auto')],
                value: '$_seconds',
                onChanged: (v) => setState(() => _seconds = int.parse(v)),
              ),
              if (widget.hasSong)
                _Toggle(
                  title: 'Use my song',
                  subtitle: 'Off = AtLast composes music for this vibe',
                  value: _useSong,
                  onChanged: (v) => setState(() => _useSong = v),
                ),
              const SizedBox(height: 8),
              TextField(
                controller: _title,
                maxLength: 40,
                decoration: InputDecoration(
                  counterText: '',
                  hintText: 'Title (optional)',
                  prefixIcon: const Icon(Icons.title_rounded, color: AtColors.cyan),
                  filled: true,
                  fillColor: Colors.white.withValues(alpha: 0.05),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
                ),
              ),
            ]),
          ),
          SafeArea(
            top: false,
            minimum: const EdgeInsets.fromLTRB(18, 8, 18, 12),
            child: NeonButton(
              label: manualOk ? 'Remake reel' : 'Keep at least one item',
              icon: Icons.auto_awesome_rounded,
              onTap: manualOk ? _done : null,
            ),
          ),
        ]),
      ),
    );
  }

  static const _looks = [
    ('none', 'Original', [Color(0xFF3A4A6B), Color(0xFF8E9AC0)]),
    ('vivid', 'Vivid', [Color(0xFFFF3D7F), Color(0xFF1AA8F0)]),
    ('warm', 'Warm', [Color(0xFFFFB347), Color(0xFFE0603C)]),
    ('cool', 'Cool', [Color(0xFF6EC6FF), Color(0xFF3557D6)]),
    ('film', 'Film', [Color(0xFFCDB89A), Color(0xFF6E8A7A)]),
    ('bw', 'B & W', [Color(0xFFEDEDED), Color(0xFF222222)]),
    ('neon', 'Neon', [Color(0xFF7B5CF0), Color(0xFF1AA8F0)]),
  ];

  Widget _header(EditSection s, String label, String? hint) => Padding(
        key: _keys[s],
        padding: const EdgeInsets.fromLTRB(4, 24, 4, 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: Theme.of(context).textTheme.labelSmall),
          if (hint != null) ...[
            const SizedBox(height: 2),
            Text(hint, style: const TextStyle(color: AtColors.textLo, fontSize: 12)),
          ],
        ]),
      );
}

class _Choice extends StatelessWidget {
  const _Choice({required this.options, required this.value, required this.onChanged});
  final List<(String, String)> options;
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AtColors.stroke),
        ),
        child: Row(children: [
          for (final (id, label) in options)
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  Haptics.tileTap();
                  onChanged(id);
                },
                child: AnimatedContainer(
                  duration: AtMotion.medium,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    gradient: id == value ? AtColors.brandGradient : null,
                  ),
                  child: Text(label,
                      style: TextStyle(fontWeight: FontWeight.w700, color: id == value ? Colors.white : AtColors.textLo)),
                ),
              ),
            ),
        ]),
      );
}

class _Tiles extends StatelessWidget {
  const _Tiles({required this.options, required this.value, required this.onChanged});
  final List<(String, String, String, IconData)> options;
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => GridView.count(
        crossAxisCount: 2,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 2.1,
        children: [
          for (final (id, label, blurb, icon) in options)
            GestureDetector(
              onTap: () {
                Haptics.tileTap();
                onChanged(id);
              },
              child: AnimatedContainer(
                duration: AtMotion.medium,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  color: id == value ? AtColors.surfaceHigh : Colors.white.withValues(alpha: 0.04),
                  border: Border.all(color: id == value ? AtColors.cyan : AtColors.stroke, width: id == value ? 1.5 : 1),
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Icon(icon, size: 18, color: AtColors.cyan),
                    const SizedBox(width: 6),
                    Text(label, style: const TextStyle(fontWeight: FontWeight.w800)),
                  ]),
                  const Spacer(),
                  Text(blurb, maxLines: 2, style: const TextStyle(color: AtColors.textLo, fontSize: 11, height: 1.2)),
                ]),
              ),
            ),
        ],
      );
}

class _LookTile extends StatelessWidget {
  const _LookTile({required this.label, required this.colors, required this.selected, required this.onTap});
  final String label;
  final List<Color> colors;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: () {
          Haptics.tileTap();
          onTap();
        },
        child: Column(children: [
          AnimatedContainer(
            duration: AtMotion.medium,
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              gradient: LinearGradient(colors: colors, begin: Alignment.topLeft, end: Alignment.bottomRight),
              border: Border.all(color: selected ? AtColors.cyan : Colors.transparent, width: 2.5),
              boxShadow: selected ? [BoxShadow(color: AtColors.cyan.withValues(alpha: 0.45), blurRadius: 14)] : null,
            ),
            child: selected ? const Icon(Icons.check_rounded, color: Colors.white) : null,
          ),
          const SizedBox(height: 6),
          Text(label, style: TextStyle(fontSize: 12, fontWeight: selected ? FontWeight.w800 : FontWeight.w500)),
        ]),
      );
}

class _Slider extends StatelessWidget {
  const _Slider({required this.label, required this.value, required this.onChanged});
  final String label;
  final double value; // -1..1
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) => Row(children: [
        SizedBox(width: 92, child: Text(label, style: const TextStyle(fontWeight: FontWeight.w600))),
        Expanded(
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: AtColors.cyan,
              inactiveTrackColor: Colors.white12,
              thumbColor: Colors.white,
              overlayColor: AtColors.cyan.withValues(alpha: 0.2),
            ),
            child: Slider(value: value, min: -1, max: 1, divisions: 40, onChanged: onChanged),
          ),
        ),
        SizedBox(
          width: 40,
          child: Text('${value >= 0 ? '+' : ''}${(value * 100).round()}',
              textAlign: TextAlign.right, style: const TextStyle(color: AtColors.textLo, fontSize: 12)),
        ),
      ]);
}

class _Toggle extends StatelessWidget {
  const _Toggle({required this.title, required this.subtitle, required this.value, required this.onChanged});
  final String title, subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => SwitchListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 4),
        activeThumbColor: AtColors.cyan,
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(subtitle, style: const TextStyle(color: AtColors.textLo, fontSize: 12)),
        value: value,
        onChanged: onChanged,
      );
}


/// Approximate colour matrix for an instant on-phone preview of slider changes.
/// The studio renders the exact result; this only has to look close.
List<double> previewMatrix({double brightness = 0, double contrast = 0, double saturation = 0, double warmth = 0,
    String? light}) {
  var b = 1 + 0.30 * brightness, c = 1 + 0.25 * contrast, s = 1 + 0.5 * saturation;
  if (light == 'bright') b *= 1.10;
  if (light == 'moody') {
    b *= 0.92;
    c *= 1.1;
    s *= 0.92;
  }
  final w = 0.08 * warmth;
  const lr = 0.2126, lg = 0.7152, lb = 0.0722;
  final sr = (1 - s) * lr, sg = (1 - s) * lg, sb = (1 - s) * lb;
  final off = 128 * (1 - c);
  List<double> row(double gain, double r, double g, double bl) => [r * gain, g * gain, bl * gain, 0, off];
  return [
    ...row(b * c * (1 + w), sr + s, sg, sb),
    ...row(b * c, sr, sg + s, sb),
    ...row(b * c * (1 - w), sr, sg, sb + s),
    0, 0, 0, 1, 0,
  ];
}

/// Adjust one photo or video. Returns the new tweaks, or null if cancelled.
Future<ItemEdit?> showItemEditor(BuildContext context, PickedMedia media, ItemEdit initial, int number) =>
    showModalBottomSheet<ItemEdit>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ItemEditor(media: media, initial: initial.copy(), number: number),
    );

class _ItemEditor extends StatefulWidget {
  const _ItemEditor({required this.media, required this.initial, required this.number});
  final PickedMedia media;
  final ItemEdit initial;
  final int number;

  @override
  State<_ItemEditor> createState() => _ItemEditorState();
}

class _ItemEditorState extends State<_ItemEditor> {
  late final ItemEdit _e = widget.initial;
  bool _showOriginal = false;

  @override
  Widget build(BuildContext context) {
    final m = widget.media;
    final preview = m.isVideo
        ? Container(
            color: AtColors.navy,
            child: const Center(child: Icon(Icons.movie_rounded, size: 56, color: AtColors.cyan)),
          )
        : Image.file(File(m.path), fit: BoxFit.cover, cacheWidth: 900);
    return Container(
      height: MediaQuery.of(context).size.height * 0.9,
      decoration: const BoxDecoration(
        color: AtColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        border: Border(top: BorderSide(color: AtColors.stroke)),
      ),
      child: SafeArea(
        top: false,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 18, 12, 8),
            child: Row(children: [
              Text('${m.isVideo ? 'Video' : 'Photo'} ${widget.number}',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
              const Spacer(),
              TextButton(
                onPressed: () => setState(() {
                  _e
                    ..light = null
                    ..brightness = 0
                    ..contrast = 0
                    ..saturation = 0
                    ..warmth = 0;
                }),
                child: const Text('Reset'),
              ),
            ]),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 22),
              child: GestureDetector(
                // Press and hold to compare with the original.
                onTapDown: (_) => setState(() => _showOriginal = true),
                onTapUp: (_) => setState(() => _showOriginal = false),
                onTapCancel: () => setState(() => _showOriginal = false),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: Stack(fit: StackFit.expand, children: [
                    _showOriginal
                        ? preview
                        : ColorFiltered(
                            colorFilter: ColorFilter.matrix(previewMatrix(
                                brightness: _e.brightness,
                                contrast: _e.contrast,
                                saturation: _e.saturation,
                                warmth: _e.warmth,
                                light: _e.light)),
                            child: preview,
                          ),
                    Positioned(
                      left: 10,
                      bottom: 10,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(10)),
                        child: Text(_showOriginal ? 'ORIGINAL' : 'HOLD TO COMPARE',
                            style: const TextStyle(fontSize: 11, letterSpacing: 1.2)),
                      ),
                    ),
                  ]),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 0),
            child: _Choice(
              options: const [('', 'Same as reel'), ('natural', 'Natural'), ('bright', 'Brighter'), ('moody', 'Moody')],
              value: _e.light ?? '',
              onChanged: (v) => setState(() => _e.light = v.isEmpty ? null : v),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
            child: Column(children: [
              _Slider(label: 'Brightness', value: _e.brightness, onChanged: (v) => setState(() => _e.brightness = v)),
              _Slider(label: 'Contrast', value: _e.contrast, onChanged: (v) => setState(() => _e.contrast = v)),
              _Slider(label: 'Saturation', value: _e.saturation, onChanged: (v) => setState(() => _e.saturation = v)),
              _Slider(label: 'Warmth', value: _e.warmth, onChanged: (v) => setState(() => _e.warmth = v)),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 12),
            child: NeonButton(label: 'Done', icon: Icons.check_rounded, onTap: () => Navigator.of(context).pop(_e)),
          ),
        ]),
      ),
    );
  }
}
