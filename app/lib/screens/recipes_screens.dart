import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../core/reel_api.dart';
import '../core/session.dart';
import '../theme.dart';
import '../ui/kit.dart';
import '../widgets/haptics.dart';
import 'brewing_screen.dart';
import 'gather_screen.dart' show toPicked;
import 'nav.dart';

Future<List<Recipe>>? _recipesCache;
Future<List<Recipe>> loadRecipes({bool refresh = false}) {
  if (refresh || _recipesCache == null) {
    _recipesCache = ReelApi().recipes()..catchError((Object _) {
        _recipesCache = null;
        return <Recipe>[];
      });
  }
  return _recipesCache!;
}

/// 50 ready-made themes: browse by category, search, tap one to fill its slots.
class RecipesTab extends StatefulWidget {
  const RecipesTab({super.key});

  @override
  State<RecipesTab> createState() => _RecipesTabState();
}

class _RecipesTabState extends State<RecipesTab> {
  String _cat = 'Trending';
  String _q = '';
  late Future<List<Recipe>> _f = loadRecipes();

  static const _cats = ['Trending', 'Travel', 'Love', 'Birthday', 'Party', 'Friends', 'Cinematic', 'Retro', 'Fitness', 'Food', 'Kids', 'Wedding', 'Nature', 'City'];

  List<Recipe> _filter(List<Recipe> all) {
    final q = _q.trim().toLowerCase();
    if (q.isNotEmpty) {
      return all.where((r) => r.name.toLowerCase().contains(q) || r.category.toLowerCase().contains(q) || r.blurb.toLowerCase().contains(q)).toList();
    }
    if (_cat == 'Trending') return ([...all]..sort((a, b) => b.uses.compareTo(a.uses))).take(16).toList();
    return all.where((r) => r.category == _cat).toList();
  }

  @override
  Widget build(BuildContext context) => SafeArea(
        bottom: false,
        child: FutureBuilder<List<Recipe>>(
          future: _f,
          builder: (context, snap) {
            final all = snap.data ?? const <Recipe>[];
            final list = _filter(all);
            final cols = [<Recipe>[], <Recipe>[]];
            for (var i = 0; i < list.length; i++) {
              cols[i % 2].add(list[i]);
            }
            return CustomScrollView(physics: const BouncingScrollPhysics(), slivers: [
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(22, 14, 22, 0),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Recipes', style: AtText.title),
                    SizedBox(height: 2),
                    Text('50 ready-made themes · add your shots, we sync them to the beat', style: AtText.goldNote),
                  ]),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                  child: TextField(
                    onChanged: (v) => setState(() => _q = v),
                    style: AtText.body,
                    decoration: InputDecoration(
                      hintText: 'Search birthday, travel, love…',
                      prefixIcon: const Icon(Icons.search_rounded, color: AtColors.textLo),
                      filled: true,
                      fillColor: const Color(0xB808110E),
                      contentPadding: EdgeInsets.zero,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: AtColors.stroke)),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: AtColors.stroke)),
                    ),
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 54,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
                    itemCount: _cats.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (_, i) => AtChip(label: _cats[i], selected: _q.isEmpty && _cat == _cats[i], onTap: () => setState(() => _cat = _cats[i])),
                  ),
                ),
              ),
              if (snap.connectionState != ConnectionState.done)
                const SliverToBoxAdapter(child: Padding(padding: EdgeInsets.all(60), child: Center(child: FlameGlyph(size: 48))))
              else if (all.isEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(children: [
                      const Text("Couldn't reach the studio to load the recipes.", textAlign: TextAlign.center, style: AtText.body),
                      const SizedBox(height: 12),
                      GhostButton(label: 'Try again', expand: false, onTap: () => setState(() => _f = loadRecipes(refresh: true))),
                    ]),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 130),
                  sliver: SliverToBoxAdapter(
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      for (var c = 0; c < 2; c++) ...[
                        if (c == 1) const SizedBox(width: 12),
                        Expanded(
                          child: Column(children: [
                            for (var i = 0; i < cols[c].length; i++)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 14),
                                child: PopIn(
                                  key: ValueKey('${cols[c][i].id}$_cat$_q'),
                                  delay: Duration(milliseconds: 70 * (i * 2 + c).clamp(0, 10)),
                                  child: _RecipeCard(recipe: cols[c][i], height: const [236.0, 180.0, 200.0][(i + c * 2) % 3]),
                                ),
                              ),
                          ]),
                        ),
                      ],
                    ]),
                  ),
                ),
            ]);
          },
        ),
      );
}

class _RecipeCard extends StatelessWidget {
  const _RecipeCard({required this.recipe, required this.height});
  final Recipe recipe;
  final double height;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: '${recipe.name}, ${recipe.clips} clips, ${recipe.seconds.round()} seconds',
        child: GestureDetector(
          onTap: () => fadeTo(context, RecipeScreen(recipe: recipe)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              height: height,
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: AtColors.stroke)),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(15),
                child: Stack(fit: StackFit.expand, children: [
                  RecipeArt(recipe: recipe),
                  if (recipe.pro) const Positioned(left: 8, top: 8, child: ProBadge()),
                  Positioned(
                    left: 8,
                    bottom: 7,
                    child: Row(children: [
                      const FlameGlyph(size: 13),
                      const SizedBox(width: 3),
                      Text(recipe.usesLabel, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                    ]),
                  ),
                ]),
              ),
            ),
            const SizedBox(height: 7),
            Text(recipe.name, style: AtText.label),
            const SizedBox(height: 1),
            Text('${recipe.clips} clips · 0:${recipe.seconds.round().toString().padLeft(2, '0')} · ${recipe.category}', style: AtText.small.copyWith(fontSize: 11)),
          ]),
        ),
      );
}

/// A recipe up close: its preview plays, the beat pulses, and you fill its clip slots.
class RecipeScreen extends StatefulWidget {
  const RecipeScreen({super.key, required this.recipe});
  final Recipe recipe;

  @override
  State<RecipeScreen> createState() => _RecipeScreenState();
}

class _RecipeScreenState extends State<RecipeScreen> with SingleTickerProviderStateMixin {
  late final List<PickedMedia?> _slots = List.filled(widget.recipe.clips, null);
  late final _beat = AnimationController(vsync: this, duration: Duration(microseconds: (60e6 / widget.recipe.bpm).round()))..repeat();

  Recipe get r => widget.recipe;
  int get _filled => _slots.whereType<PickedMedia>().length;

  @override
  void dispose() {
    _beat.dispose();
    super.dispose();
  }

  Future<void> _pickSlot(int i) async {
    final f = await ImagePicker().pickMedia();
    if (f == null || !mounted) return;
    setState(() => _slots[i] = toPicked([f]).first);
  }

  Future<void> _autoFill() async {
    final empty = [for (var i = 0; i < _slots.length; i++) if (_slots[i] == null) i];
    if (empty.isEmpty) return;
    final picked = await ImagePicker().pickMultipleMedia(limit: empty.length >= 2 ? empty.length : null);
    if (picked.isEmpty || !mounted) return;
    final media = toPicked(picked);
    setState(() {
      for (var k = 0; k < media.length && k < empty.length; k++) {
        _slots[empty[k]] = media[k];
      }
    });
    Haptics.refinementReady();
  }

  Future<void> _use() async {
    final s = Session.instance;
    if (r.pro && (s.account?.enforced ?? false) && !s.isPro) {
      final ok = await goPro(context, reason: '${r.name} is part of AtLast Pro');
      if (!ok || !mounted) return;
    }
    final media = _slots.whereType<PickedMedia>().toList();
    fadeTo(
      context,
      BrewingScreen(
        media: media,
        settings: ReelSettings(
          vibe: r.vibe,
          seconds: r.seconds.round(),
          recipe: r,
          edit: EditOptions(order: 'manual', manualOrder: List.generate(media.length, (i) => i)),
        ),
      ),
      replace: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.sizeOf(context).height;
    final nextEmpty = _slots.indexWhere((m) => m == null);
    final secs = r.slotSeconds;
    return Scaffold(
      backgroundColor: AtColors.bg,
      body: Stack(children: [
        Positioned(left: 0, right: 0, top: 0, height: h * 0.64, child: RecipeArt(recipe: r, big: true)),
        Positioned(
          left: 0,
          right: 0,
          top: h * 0.42,
          height: h * 0.22,
          child: const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x00040907), AtColors.bg]))),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
            child: Row(children: [
              RoundIcon(icon: Icons.close_rounded, label: 'Close', onTap: () => Navigator.of(context).pop()),
              const Spacer(),
              if (r.pro) const ProBadge(),
            ]),
          ),
        ),
        Positioned(
          left: 20,
          right: 20,
          top: h * 0.6,
          height: 28,
          child: AnimatedBuilder(
            animation: _beat,
            builder: (_, __) => Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              for (var i = 0; i < 32; i++)
                Expanded(
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 1.5),
                    height: 28 * (0.25 + 0.75 * math.pow(1 - ((_beat.value + (i % 4) * 0.25) % 1), 3)),
                    decoration: BoxDecoration(color: i % 4 == 0 ? AtColors.gold : AtColors.aqua.withValues(alpha: 0.55), borderRadius: BorderRadius.circular(2)),
                  ),
                ),
            ]),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          top: h * 0.645,
          child: Container(
            decoration: const BoxDecoration(
              color: Color(0xFF06100D),
              borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
              border: Border(top: BorderSide(color: AtColors.stroke)),
            ),
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(child: Text(r.name, style: AtText.title.copyWith(fontSize: 25))),
                    const FlameGlyph(size: 14),
                    Text(' ${r.usesLabel} brews', style: AtText.goldNote.copyWith(fontWeight: FontWeight.w700)),
                  ]),
                  const SizedBox(height: 3),
                  Text('${r.clips} clips · ${r.seconds.toStringAsFixed(0)} s · ${r.bpm.round()} BPM · music included', style: AtText.small),
                  const SizedBox(height: 14),
                  SizedBox(
                    height: 86,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: _slots.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 7),
                      itemBuilder: (_, i) => _Slot(
                        media: _slots[i],
                        seconds: secs[i],
                        next: i == nextEmpty,
                        onTap: () => _pickSlot(i),
                        onClear: _slots[i] == null ? null : () => setState(() => _slots[i] = null),
                      ),
                    ),
                  ),
                  Text('$_filled of ${r.clips} filled · tap a slot to choose, videos are trimmed to fit', style: AtText.small.copyWith(fontSize: 11)),
                  const Spacer(),
                  Row(children: [
                    Expanded(child: GhostButton(label: '✦ Auto-fill', onTap: _autoFill)),
                    const SizedBox(width: 10),
                    Expanded(flex: 2, child: TealButton(label: 'Use this recipe', height: 54, onTap: _filled == 0 ? null : _use)),
                  ]),
                ]),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

class _Slot extends StatelessWidget {
  const _Slot({required this.media, required this.seconds, required this.next, required this.onTap, this.onClear});
  final PickedMedia? media;
  final double seconds;
  final bool next;
  final VoidCallback onTap;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: media == null ? 'Empty slot, ${seconds.toStringAsFixed(1)} seconds' : 'Slot with ${media!.name}',
        child: GestureDetector(
          onTap: onTap,
          onLongPress: onClear,
          child: Column(children: [
            Container(
              width: 48,
              height: 64,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: media != null || next ? AtColors.teal : const Color(0x4DEAF6F2), width: media != null ? 1.5 : 1),
                boxShadow: next ? [BoxShadow(color: AtColors.teal.withValues(alpha: 0.5), blurRadius: 12)] : null,
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(9),
                child: media == null
                    ? Center(child: Icon(Icons.add_rounded, color: next ? AtColors.teal : AtColors.textLo))
                    : media!.isVideo
                        ? const ColoredBox(color: AtColors.surfaceHigh, child: Icon(Icons.play_arrow_rounded, color: AtColors.teal))
                        : PopIn(child: Image.file(File(media!.path), fit: BoxFit.cover, cacheWidth: 150, width: 48, height: 64)),
              ),
            ),
            const SizedBox(height: 4),
            Text('${seconds.toStringAsFixed(1)}s', style: AtText.small.copyWith(fontSize: 10)),
          ]),
        ),
      );
}
