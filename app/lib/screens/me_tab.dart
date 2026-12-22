import 'dart:io';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/config.dart';
import '../core/session.dart';
import '../theme.dart';
import '../ui/kit.dart';
import '../widgets/haptics.dart';
import 'nav.dart';

/// Account, plan, usage and settings. Includes in-app account deletion (an App Store requirement).
class MeTab extends StatelessWidget {
  const MeTab({super.key});

  Future<void> _delete(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: AtColors.surfaceHigh,
        title: const Text('Delete your account?'),
        content: const Text('Your sign-in and your brews list are removed for good. Reels you saved to Photos stay on your phone. '
            'If you subscribe to Pro, cancel it in your App Store or Google Play settings too.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep it')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Delete', style: TextStyle(color: AtColors.danger))),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      await Session.instance.deleteAccount();
    } catch (e) {
      if (context.mounted) toast(context, 'Please sign in again, then delete. ($e)');
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Session.instance,
        builder: (context, _) {
          final s = Session.instance;
          final u = s.user;
          final acc = s.account;
          return SafeArea(
            bottom: false,
            child: ListView(physics: const BouncingScrollPhysics(), padding: const EdgeInsets.fromLTRB(20, 14, 20, 140), children: [
              const Text('Me', style: AtText.title),
              const SizedBox(height: 16),
              Glass(
                child: Row(children: [
                  Container(
                    width: 52,
                    height: 52,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: [AtColors.aqua, AtColors.tealDeep])),
                    child: Text(s.displayName.characters.first.toUpperCase(), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 21, color: AtColors.onTeal)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(u?.displayName ?? (u?.email ?? 'Guest'), style: AtText.label.copyWith(fontSize: 16)),
                      const SizedBox(height: 2),
                      Text(u == null ? 'Sign in to keep your plan on every device' : (u.email ?? ''), style: AtText.small),
                    ]),
                  ),
                  if (s.isPro) const ProBadge(),
                ]),
              ),
              const SizedBox(height: 14),
              Glass(
                glow: !s.isPro,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Text(s.isStudio ? 'AtLast Studio' : s.isPro ? 'AtLast Pro' : 'Free plan', style: AtText.titleSmall),
                    const Spacer(),
                    if (!s.isStudio)
                      SizedBox(width: 112, child: TealButton(label: s.isPro ? 'Get more' : 'Go Pro', height: 38, onTap: () => goPro(context))),
                  ]),
                  if (acc != null && acc.enforced) ...[
                    const SizedBox(height: 12),
                    if (!s.isPro) ...[
                      _Meter(label: 'Brews this month', used: acc.reelsUsed, limit: acc.reelsLimit),
                      const SizedBox(height: 10),
                    ],
                    _Meter(label: 'AI pictures this month', used: acc.aiUsed, limit: acc.aiLimit),
                    if (acc.packsLeft > 0) ...[
                      const SizedBox(height: 6),
                      Text('+ ${acc.packsLeft} pictures from packs (never expire)', style: AtText.small.copyWith(color: AtColors.gold)),
                    ],
                  ] else if (acc != null && !acc.enforced) ...[
                    const SizedBox(height: 6),
                    const Text('Test mode: the studio is not enforcing plan limits yet.', style: AtText.small),
                  ],
                  if (s.isPro) ...[
                    const SizedBox(height: 6),
                    TextButton(
                      onPressed: () => launchUrl(Uri.parse(Platform.isIOS
                          ? 'https://apps.apple.com/account/subscriptions'
                          : 'https://play.google.com/store/account/subscriptions')),
                      child: const Text('Manage subscription', style: TextStyle(color: AtColors.gold, fontWeight: FontWeight.w700)),
                    ),
                  ],
                ]),
              ),
              const SizedBox(height: 14),
              Glass(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(children: [
                  SwitchListTile(
                    value: s.soundOn,
                    onChanged: s.setSound,
                    activeThumbColor: AtColors.teal,
                    title: const Text('Brewing sounds', style: AtText.label),
                    subtitle: const Text('Crackling fire and bubbling while you wait', style: AtText.small),
                  ),
                  SwitchListTile(
                    value: Haptics.enabled,
                    onChanged: (v) {
                      Haptics.enabled = v;
                      (context as Element).markNeedsBuild();
                    },
                    activeThumbColor: AtColors.teal,
                    title: const Text('Haptics', style: AtText.label),
                    subtitle: const Text('Little taps when things happen', style: AtText.small),
                  ),
                  ListTile(
                    leading: const Icon(Icons.auto_awesome_rounded, color: AtColors.gold),
                    title: const Text('AI looks engine', style: AtText.label),
                    subtitle: Text(acc == null || acc.aiProvider == 'local' ? 'Preview mode (quick effects, no AI model yet)' : 'AI model (keeps your face, new scene)', style: AtText.small),
                  ),
                ]),
              ),
              const SizedBox(height: 14),
              Glass(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(children: [
                  _Row(icon: Icons.restore_rounded, label: 'Restore purchases', onTap: () async {
                    final ok = await Session.instance.restore();
                    if (context.mounted) toast(context, ok ? 'Pro restored' : 'No active subscription found');
                  }),
                  _Row(icon: Icons.description_outlined, label: 'Terms', onTap: () => launchUrl(Uri.parse(Config.termsUrl))),
                  _Row(icon: Icons.privacy_tip_outlined, label: 'Privacy', onTap: () => launchUrl(Uri.parse(Config.privacyUrl))),
                  _Row(icon: Icons.logout_rounded, label: u == null ? 'Sign in' : 'Sign out', onTap: Session.instance.signOut),
                  if (u != null) _Row(icon: Icons.delete_outline_rounded, label: 'Delete account', danger: true, onTap: () => _delete(context)),
                ]),
              ),
              const SizedBox(height: 18),
              const Center(child: Text('AtLast 2.0 · made with fire', style: AtText.small)),
            ]),
          );
        },
      );
}

class _Meter extends StatelessWidget {
  const _Meter({required this.label, required this.used, required this.limit});
  final String label;
  final int used;
  final int? limit;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text(label, style: AtText.label),
          const Spacer(),
          Text(limit == null ? '$used' : '$used of $limit', style: AtText.small),
        ]),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: LinearProgressIndicator(
            value: limit == null || limit == 0 ? 0 : (used / limit!).clamp(0.0, 1.0),
            minHeight: 6,
            backgroundColor: const Color(0x1FEAF6F2),
            color: AtColors.teal,
          ),
        ),
      ]);
}

class _Row extends StatelessWidget {
  const _Row({required this.icon, required this.label, required this.onTap, this.danger = false});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) => ListTile(
        leading: Icon(icon, color: danger ? AtColors.danger : AtColors.teal),
        title: Text(label, style: AtText.label.copyWith(color: danger ? AtColors.danger : AtColors.textHi)),
        trailing: const Icon(Icons.chevron_right_rounded, color: AtColors.textLo),
        onTap: onTap,
      );
}
