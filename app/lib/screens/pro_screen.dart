import 'package:flutter/material.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/config.dart';
import '../core/session.dart';
import '../theme.dart';
import '../ui/cauldron.dart';
import '../ui/forest.dart';
import '../ui/kit.dart';
import '../widgets/haptics.dart';

/// The paywall: Pro and Studio, monthly or yearly (yearly with a free trial), plus one-off picture
/// packs. Plans come from RevenueCat (App Store / Google Play). Pops with true when something was bought.
class ProScreen extends StatefulWidget {
  const ProScreen({super.key, this.reason});
  final String? reason; // why the user landed here ("You've used your 4 free AI pictures this month")

  @override
  State<ProScreen> createState() => _ProScreenState();
}

class _ProScreenState extends State<ProScreen> {
  Map<String, List<Package>> _offers = const {};
  bool _loading = true, _buying = false;
  late String _tier; // pro | studio
  bool _yearly = true;

  static const _features = {
    'pro': ['100 AI pictures a month', 'Unlimited reels, no watermark', 'All recipes and AI looks', 'Every size, up to 90 s'],
    'studio': ['500 AI pictures a month', 'Everything in Pro', '8 versions per look', 'Made for creators'],
  };

  @override
  void initState() {
    super.initState();
    // Already on Pro (and out of pictures)? Show Studio first.
    _tier = Session.instance.isPro ? 'studio' : 'pro';
    Session.instance.offerings().then((o) {
      if (mounted) setState(() => (_offers = o, _loading = false));
    }, onError: (Object _) {
      if (mounted) setState(() => _loading = false);
    });
  }

  List<Package> _tierPackages(String tier) => _offers[tier == 'studio' ? Config.studioOffering : Config.proOffering] ?? const [];

  Package? _package(String tier, bool yearly) {
    final ps = _tierPackages(tier);
    final want = yearly ? PackageType.annual : PackageType.monthly;
    return ps.where((p) => p.packageType == want).firstOrNull;
  }

  Package? get _pack => (_offers[Config.packsOffering] ?? const []).firstOrNull;

  Future<void> _purchase(Package? p, {bool pack = false}) async {
    if (p == null) {
      toast(context, 'The App Store is not connected yet. Add your RevenueCat keys (see README).');
      return;
    }
    setState(() => _buying = true);
    try {
      final ok = await Session.instance.buy(p);
      if (ok && mounted) {
        Haptics.refinementReady();
        if (pack) toast(context, 'Pictures added. Happy brewing!');
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (mounted && !'$e'.toLowerCase().contains('cancel')) toast(context, 'The purchase did not go through. $e');
    } finally {
      if (mounted) setState(() => _buying = false);
    }
  }

  Future<void> _restore() async {
    try {
      await Session.instance.restore();
      if (!mounted) return;
      if (Session.instance.isPro) {
        Navigator.of(context).pop(true);
      } else {
        toast(context, 'No active subscription found for this account.');
      }
    } catch (e) {
      if (mounted) toast(context, '$e');
    }
  }

  // ------------------------------------------------------------------ pieces

  Widget _tierCard(String tier) {
    final on = _tier == tier;
    final info = Config.plans[tier]!;
    final studio = tier == 'studio';
    return Expanded(
      child: GestureDetector(
        onTap: () {
          Haptics.tileTap();
          setState(() => _tier = tier);
        },
        child: AnimatedContainer(
          duration: AtMotion.medium,
          padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
          decoration: BoxDecoration(
            color: on ? (studio ? AtColors.gold : AtColors.teal).withValues(alpha: 0.12) : const Color(0x9908110E),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: on ? (studio ? AtColors.gold : AtColors.teal) : const Color(0x40EAF6F2), width: on ? 2 : 1),
          ),
          child: Stack(clipBehavior: Clip.none, children: [
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(studio ? 'Studio' : 'Pro', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              const SizedBox(height: 2),
              Text('${info.pictures} AI pictures', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: on ? AtColors.textHi : AtColors.textLo)),
              Text('a month', style: TextStyle(fontSize: 11, color: on ? AtColors.textHi : AtColors.textLo)),
            ]),
            Positioned(
              right: 0,
              top: -24,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  gradient: studio ? AtColors.goldGradient : null,
                  color: studio ? null : AtColors.teal,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(studio ? 'FOR CREATORS' : 'MOST POPULAR',
                    style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: studio ? const Color(0xFF2B1D02) : AtColors.onTeal)),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _billingRow({required bool yearly}) {
    final on = _yearly == yearly;
    final p = _package(_tier, yearly);
    final info = Config.plans[_tier]!;
    final intro = p?.storeProduct.introductoryPrice;
    final freeTrial = p == null ? yearly : intro != null && intro.price == 0;
    final price = p?.storeProduct.priceString ?? (yearly ? info.yearly : info.monthly);
    final note = yearly
        ? '${p?.storeProduct.pricePerMonthString ?? info.perMonth} a month${freeTrial ? ' · 7 days free' : ''}'
        : 'Cancel anytime';
    return GestureDetector(
      onTap: () {
        Haptics.tileTap();
        setState(() => _yearly = yearly);
      },
      child: AnimatedContainer(
        duration: AtMotion.fast,
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: on ? AtColors.teal.withValues(alpha: 0.10) : const Color(0x9908110E),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: on ? AtColors.teal : const Color(0x33EAF6F2), width: on ? 1.6 : 1),
        ),
        child: Row(children: [
          Icon(on ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded, size: 20, color: on ? AtColors.teal : AtColors.textLo),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(yearly ? 'Yearly' : 'Monthly', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
              Text(note, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: yearly && on ? AtColors.gold : AtColors.textLo)),
            ]),
          ),
          Text(price, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
        ]),
      ),
    );
  }

  String get _cta {
    final p = _package(_tier, _yearly);
    final intro = p?.storeProduct.introductoryPrice;
    final trial = p == null ? _yearly : intro != null && intro.price == 0;
    final name = _tier == 'studio' ? 'Studio' : 'Pro';
    return trial ? 'Try $name free for 7 days' : 'Get $name';
  }

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final pack = _pack;
    final features = _features[_tier]!;
    return ForestScaffold(
      moon: false,
      shade: false,
      glowStrength: 0.4,
      child: Stack(children: [
        Positioned(left: w * 0.3, right: w * 0.3, top: 40, child: const Cauldron(potion: AtColors.gold)),
        const IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x8C040907), Color(0x00040907), Color(0x00040907), Color(0xF0040907)],
                stops: [0, 0.1, 0.3, 0.42],
              ),
            ),
            child: SizedBox.expand(),
          ),
        ),
        SafeArea(
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 6, 8, 0),
              child: Row(children: [
                const ProBadge(label: 'ATLAST PRO'),
                const Spacer(),
                IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.of(context).pop(false),
                  icon: const Icon(Icons.close_rounded, color: AtColors.textHi),
                ),
              ]),
            ),
            const Spacer(),
            Expanded(
              flex: 5,
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(children: [
                  const Text('Brew without limits', style: AtText.title, textAlign: TextAlign.center),
                  if (widget.reason != null) ...[
                    const SizedBox(height: 6),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      child: Text(widget.reason!, textAlign: TextAlign.center, style: AtText.goldNote),
                    ),
                  ],
                  const SizedBox(height: 34),
                  Row(children: [_tierCard('pro'), const SizedBox(width: 10), _tierCard('studio')]),
                  const SizedBox(height: 14),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Wrap(runSpacing: 8, children: [
                      for (var i = 0; i < features.length; i++)
                        SizedBox(
                          width: (w - 44) / 2,
                          child: PopIn(
                            key: ValueKey('$_tier$i'),
                            rise: true,
                            delay: Duration(milliseconds: 60 * i),
                            child: Row(children: [
                              Container(
                                width: 18,
                                height: 18,
                                decoration: BoxDecoration(shape: BoxShape.circle, color: AtColors.teal.withValues(alpha: 0.2)),
                                child: const Icon(Icons.check_rounded, size: 13, color: AtColors.teal),
                              ),
                              const SizedBox(width: 7),
                              Flexible(child: Text(features[i], style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5))),
                            ]),
                          ),
                        ),
                    ]),
                  ),
                  const SizedBox(height: 14),
                  if (_loading)
                    const SizedBox(height: 110, child: Center(child: CircularProgressIndicator(color: AtColors.teal)))
                  else ...[
                    _billingRow(yearly: true),
                    _billingRow(yearly: false),
                  ],
                ]),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
              child: TealButton(label: _cta, busy: _buying, onTap: () => _purchase(_package(_tier, _yearly))),
            ),
            TextButton(
              onPressed: _buying ? null : () => _purchase(pack, pack: true),
              child: Text(
                'Just a few? Get 20 AI pictures for ${pack?.storeProduct.priceString ?? r'$3.99'}, no subscription',
                textAlign: TextAlign.center,
                style: const TextStyle(color: AtColors.gold, fontSize: 12.5, fontWeight: FontWeight.w700),
              ),
            ),
            Wrap(alignment: WrapAlignment.center, children: [
              TextButton(onPressed: _restore, child: const Text('Restore purchases', style: TextStyle(color: AtColors.textLo, fontSize: 12))),
              TextButton(onPressed: () => launchUrl(Uri.parse(Config.termsUrl)), child: const Text('Terms', style: TextStyle(color: AtColors.textLo, fontSize: 12))),
              TextButton(onPressed: () => launchUrl(Uri.parse(Config.privacyUrl)), child: const Text('Privacy', style: TextStyle(color: AtColors.textLo, fontSize: 12))),
            ]),
            const Padding(
              padding: EdgeInsets.fromLTRB(24, 0, 24, 10),
              child: Text(
                  'Renews automatically until cancelled. After a free trial the yearly price is charged unless you cancel at least 24 hours before it ends. Manage or cancel in your App Store or Google Play settings.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 10, color: AtColors.textLo)),
            ),
          ]),
        ),
      ]),
    );
  }
}
