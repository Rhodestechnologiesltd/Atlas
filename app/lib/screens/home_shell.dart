import 'package:flutter/material.dart';

import '../core/reel_api.dart';
import '../core/session.dart';
import '../theme.dart';
import '../ui/forest.dart';
import '../ui/kit.dart';
import '../widgets/haptics.dart';
import 'gather_screen.dart';
import 'looks_screens.dart';
import 'me_tab.dart';
import 'nav.dart';
import 'portrait_screens.dart';
import 'recipes_screens.dart';
import 'result_screen.dart';

/// The four tabs (Brews, Recipes, AI looks, Me) with the flame button in the middle for a new brew.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;

  void _go(int i) {
    Haptics.tileTap();
    setState(() => _tab = i);
  }

  @override
  Widget build(BuildContext context) => ForestScaffold(
        bottomBar: _TabBar(
          index: _tab,
          onTab: _go,
          onNew: () => fadeTo(context, const GatherScreen()),
        ),
        child: IndexedStack(index: _tab, children: [
          BrewsTab(onOpenTab: _go),
          const RecipesTab(),
          const LooksTab(),
          const MeTab(),
        ]),
      );
}

class _TabBar extends StatelessWidget {
  const _TabBar({required this.index, required this.onTab, required this.onNew});
  final int index;
  final ValueChanged<int> onTab;
  final VoidCallback onNew;

  Widget _item(int i, IconData icon, String label) {
    final on = i == index;
    return Expanded(
      child: Semantics(
        button: true,
        selected: on,
        label: label,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => onTab(i),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            AnimatedScale(
              scale: on ? 1.12 : 1,
              duration: AtMotion.medium,
              curve: AtMotion.spring,
              child: Icon(icon, size: 23, color: on ? AtColors.teal : AtColors.textLo),
            ),
            const SizedBox(height: 3),
            Text(label, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: on ? AtColors.teal : AtColors.textLo)),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => SafeArea(
        top: false,
        minimum: const EdgeInsets.only(bottom: 8),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: SizedBox(
            height: 74,
            child: Stack(clipBehavior: Clip.none, alignment: Alignment.bottomCenter, children: [
              Glass(
                radius: 24,
                padding: EdgeInsets.zero,
                child: SizedBox(
                  height: 66,
                  child: Row(children: [
                    _item(0, Icons.movie_filter_outlined, 'Brews'),
                    _item(1, Icons.menu_book_rounded, 'Recipes'),
                    const SizedBox(width: 70),
                    _item(2, Icons.face_retouching_natural_rounded, 'AI looks'),
                    _item(3, Icons.person_outline_rounded, 'Me'),
                  ]),
                ),
              ),
              Positioned(
                top: -14,
                child: Semantics(
                  button: true,
                  label: 'New brew',
                  child: GestureDetector(
                    onTap: () {
                      Haptics.tileTap();
                      onNew();
                    },
                    child: Container(
                      width: 62,
                      height: 62,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: const LinearGradient(colors: [AtColors.aqua, AtColors.tealDeep], begin: Alignment.topLeft, end: Alignment.bottomRight),
                        border: Border.all(color: AtColors.bg, width: 3),
                        boxShadow: [BoxShadow(color: AtColors.teal.withValues(alpha: 0.55), blurRadius: 22)],
                      ),
                      child: const Center(child: FlameGlyph(size: 30, color: Color(0xFF053B37))),
                    ),
                  ),
                ),
              ),
            ]),
          ),
        ),
      );
}

/// Home: start a brew, see the free allowance, jump to recipes and AI looks, and the brews you made.
class BrewsTab extends StatelessWidget {
  const BrewsTab({super.key, required this.onOpenTab});
  final ValueChanged<int> onOpenTab;

  String get _greeting {
    final h = DateTime.now().hour;
    return h < 5 ? 'Up late' : h < 12 ? 'Good morning' : h < 18 ? 'Good afternoon' : 'Good evening';
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Session.instance,
        builder: (context, _) {
          final s = Session.instance;
          final acc = s.account;
          final showAllowance = acc != null && acc.enforced && !s.isPro && acc.reelsLimit != null;
          return SafeArea(
            bottom: false,
            child: CustomScrollView(physics: const BouncingScrollPhysics(), slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(22, 14, 22, 0),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('$_greeting, ${s.displayName}', style: AtText.goldNote.copyWith(fontSize: 13.5, fontWeight: FontWeight.w700)),
                        const SizedBox(height: 2),
                        const Text('Your brews', style: AtText.title),
                      ]),
                    ),
                    GestureDetector(
                      onTap: () => onOpenTab(3),
                      child: Container(
                        width: 44,
                        height: 44,
                        alignment: Alignment.center,
                        decoration: const BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: [AtColors.aqua, AtColors.tealDeep])),
                        child: Text(s.displayName.characters.first.toUpperCase(),
                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17, color: AtColors.onTeal)),
                      ),
                    ),
                  ]),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
                  child: PopIn(child: _NewBrewCard(onTap: () => fadeTo(context, const GatherScreen()))),
                ),
              ),
              if (showAllowance)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                    child: Glass(
                      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
                      child: Row(children: [
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('${acc.reelsLeft} of ${acc.reelsLimit} free brews left this month', style: AtText.label),
                            const SizedBox(height: 8),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(3),
                              child: LinearProgressIndicator(
                                value: acc.reelsUsed / acc.reelsLimit!,
                                minHeight: 6,
                                backgroundColor: const Color(0x1FEAF6F2),
                                color: AtColors.teal,
                              ),
                            ),
                          ]),
                        ),
                        const SizedBox(width: 12),
                        SizedBox(width: 92, child: TealButton(label: 'Go Pro', height: 38, onTap: () => goPro(context))),
                      ]),
                    ),
                  ),
                ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                  child: Row(children: [
                    Expanded(
                      child: _Shortcut(
                          title: 'Recipes',
                          note: '50 ready-made themes',
                          icon: Icons.menu_book_rounded,
                          colors: const [Color(0xFF0E7C86), Color(0xFF0B3B3A)],
                          onTap: () => onOpenTab(1)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _Shortcut(
                          title: 'AI looks',
                          note: '112 looks for you',
                          icon: Icons.auto_awesome_rounded,
                          colors: const [Color(0xFF6B4A12), Color(0xFF2A1D07)],
                          onTap: () => onOpenTab(2)),
                    ),
                  ]),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(22, 22, 22, 10),
                  child: Text(s.brews.isEmpty ? '' : 'Recent', style: AtText.label.copyWith(fontSize: 15)),
                ),
              ),
              if (s.brews.isEmpty)
                const SliverToBoxAdapter(child: _Empty())
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 120),
                  sliver: SliverGrid(
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2, mainAxisSpacing: 12, crossAxisSpacing: 12, childAspectRatio: 0.62),
                    delegate: SliverChildBuilderDelegate(
                      (context, i) => PopIn(delay: Duration(milliseconds: 60 * i.clamp(0, 8)), child: _BrewCard(brew: s.brews[i])),
                      childCount: s.brews.length,
                    ),
                  ),
                ),
            ]),
          );
        },
      );
}

class _NewBrewCard extends StatefulWidget {
  const _NewBrewCard({required this.onTap});
  final VoidCallback onTap;

  @override
  State<_NewBrewCard> createState() => _NewBrewCardState();
}

class _NewBrewCardState extends State<_NewBrewCard> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 3200))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: 'Start a new brew',
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedBuilder(
            animation: _c,
            builder: (_, __) {
              final g = 0.5 + 0.5 * (1 - (2 * _c.value - 1).abs());
              return Container(
                height: 116,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(22),
                  gradient: const LinearGradient(colors: [Color(0xFF042925), Color(0xFF0A4742), Color(0xFF0E6A62)]),
                  boxShadow: [
                    BoxShadow(color: AtColors.aqua.withValues(alpha: 0.4 + 0.5 * g), spreadRadius: 1),
                    BoxShadow(color: AtColors.teal.withValues(alpha: 0.25 + 0.35 * g), blurRadius: 34),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(22),
                  child: Stack(children: [
                    Positioned.fill(
                      child: FractionallySizedBox(
                        widthFactor: 0.18,
                        alignment: Alignment(-1.4 + 3.2 * _c.value, 0),
                        child: Transform(
                          transform: Matrix4.skewX(-0.35),
                          child: const DecoratedBox(
                            decoration: BoxDecoration(gradient: LinearGradient(colors: [Color(0x00FFFFFF), Color(0x38FFFFFF), Color(0x00FFFFFF)])),
                          ),
                        ),
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.fromLTRB(18, 20, 100, 16),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('Start a new brew', style: TextStyle(fontFamily: AtFonts.serif, fontStyle: FontStyle.italic, fontSize: 24, fontWeight: FontWeight.w500)),
                        SizedBox(height: 6),
                        Text('Drop in photos and videos. We do the rest.', style: TextStyle(fontSize: 13, color: Color(0xFFC7F9F1), fontWeight: FontWeight.w600)),
                      ]),
                    ),
                    Positioned(
                      right: 18,
                      top: 24,
                      child: Container(
                        width: 66,
                        height: 66,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(colors: [AtColors.aqua, AtColors.teal, Color(0x0022D3C5)], stops: [0, 0.55, 1]),
                        ),
                        child: const Center(child: FlameGlyph(size: 34, color: Color(0xFFE6FFFB), core: AtColors.tealDeep)),
                      ),
                    ),
                  ]),
                ),
              );
            },
          ),
        ),
      );
}

class _Shortcut extends StatelessWidget {
  const _Shortcut({required this.title, required this.note, required this.icon, required this.colors, required this.onTap});
  final String title, note;
  final IconData icon;
  final List<Color> colors;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Container(
          height: 76,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            gradient: LinearGradient(colors: colors, begin: Alignment.topLeft, end: Alignment.bottomRight),
            border: Border.all(color: AtColors.stroke),
          ),
          child: Row(children: [
            Icon(icon, color: AtColors.gold, size: 26),
            const SizedBox(width: 10),
            Expanded(
              child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: AtText.label.copyWith(fontSize: 15)),
                Text(note, style: AtText.small.copyWith(fontSize: 11), maxLines: 1, overflow: TextOverflow.ellipsis),
              ]),
            ),
          ]),
        ),
      );
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) => const Padding(
        padding: EdgeInsets.fromLTRB(32, 20, 32, 140),
        child: Column(children: [
          Sparkles(child: SizedBox(width: 90, height: 90, child: Center(child: FlameGlyph(size: 64)))),
          SizedBox(height: 14),
          Text('The cauldron is waiting', style: AtText.titleSmall, textAlign: TextAlign.center),
          SizedBox(height: 6),
          Text('Your reels and AI looks will appear here. They stay in the studio for 24 hours, so save the ones you love.',
              textAlign: TextAlign.center, style: AtText.small),
        ]),
      );
}

class _BrewCard extends StatefulWidget {
  const _BrewCard({required this.brew});
  final Brew brew;

  @override
  State<_BrewCard> createState() => _BrewCardState();
}

class _BrewCardState extends State<_BrewCard> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(seconds: 7))..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _open() {
    final b = widget.brew;
    if (b.expired) {
      toast(context, 'This one has left the studio (after 24 hours). Saved copies are in your Photos.');
      Session.instance.removeBrew(b.id);
      return;
    }
    if (b.kind == 'portrait') {
      fadeTo(context, PortraitResultScreen.load(b.id));
    } else {
      fadeTo(context, ResultScreen.load(b.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.brew;
    final api = ReelApi();
    final poster = b.posterUrl == null ? null : NetworkImage(api.url(b.posterUrl!));
    final age = DateTime.now().difference(b.created);
    final left = 24 - age.inHours;
    return Semantics(
      button: true,
      label: '${b.title}, ${b.kind}',
      child: GestureDetector(
        onTap: _open,
        onLongPress: () => Session.instance.removeBrew(b.id),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: Stack(fit: StackFit.expand, children: [
            if (poster != null)
              AnimatedBuilder(
                animation: _c,
                builder: (_, child) => Transform.scale(scale: 1.02 + 0.12 * Curves.easeInOut.transform(_c.value), child: child),
                child: Image(
                  image: poster,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => const ColoredBox(color: AtColors.surfaceHigh),
                ),
              )
            else
              const ColoredBox(color: AtColors.surfaceHigh),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x00000000), Color(0xC0000000)], stops: [0.5, 1]),
              ),
            ),
            DecoratedBox(decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), border: Border.all(color: AtColors.stroke))),
            Positioned(
              right: 8,
              top: 8,
              child: Container(
                width: 30,
                height: 30,
                decoration: const BoxDecoration(color: Color(0x99040907), shape: BoxShape.circle),
                child: Icon(b.kind == 'portrait' ? Icons.auto_awesome_rounded : Icons.play_arrow_rounded, size: 16, color: AtColors.textHi),
              ),
            ),
            Positioned(
              left: 10,
              right: 10,
              bottom: 10,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(b.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: AtText.label.copyWith(fontSize: 14)),
                Text(
                  b.kind == 'portrait'
                      ? '${b.imageCount ?? 1} looks · ${left > 0 ? '${left}h left' : 'expired'}'
                      : '${b.seconds?.round() ?? '–'} s · ${b.aspect} · ${left > 0 ? '${left}h left' : 'expired'}',
                  style: AtText.small.copyWith(fontSize: 11),
                ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}
