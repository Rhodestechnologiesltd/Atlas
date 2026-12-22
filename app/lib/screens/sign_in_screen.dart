import 'dart:async';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../core/session.dart';
import '../theme.dart';
import '../ui/cauldron.dart';
import '../ui/forest.dart';
import '../ui/kit.dart';

/// First screen: the cauldron brewing demo shots (dull in, vivid out) and the sign-in buttons.
class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key});

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _pot = CauldronController();
  Timer? _demo;
  int _n = 0;
  String? _busy;

  @override
  void initState() {
    super.initState();
    _demo = Timer.periodic(const Duration(milliseconds: 2600), (_) {
      final k = _n++ % 5;
      _pot.throwIn(AssetImage('assets/images/demo_${k}_before.jpg'));
      Future.delayed(const Duration(milliseconds: 1300), () => _pot.emerge(AssetImage('assets/images/demo_${k}_after.jpg')));
    });
  }

  @override
  void dispose() {
    _demo?.cancel();
    super.dispose();
  }

  Future<void> _run(String which, Future<void> Function() f) async {
    setState(() => _busy = which);
    try {
      await f();
    } on FirebaseAuthException catch (e) {
      if (mounted && e.code != 'canceled' && e.code != 'web-context-canceled') toast(context, e.message ?? e.code);
    } catch (e) {
      final msg = '$e'.replaceFirst('Exception: ', '');
      if (mounted && !msg.toLowerCase().contains('cancel')) toast(context, msg);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = Session.instance;
    final w = MediaQuery.sizeOf(context).width;
    return ForestScaffold(
      glowAt: const Offset(0.5, 0.75),
      glowStrength: 0.6,
      shade: false,
      child: Stack(children: [
        Positioned(
          left: w * 0.21,
          right: w * 0.21,
          top: MediaQuery.sizeOf(context).height * 0.25,
          child: Cauldron(controller: _pot),
        ),
        const IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xC0040907), Color(0x00040907), Color(0x00040907), Color(0xF5040907)],
                stops: [0, 0.24, 0.62, 0.8],
              ),
            ),
            child: SizedBox.expand(),
          ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 18, 24, 18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              PopIn(
                rise: true,
                child: Row(children: [
                  Image.asset('assets/icon/mark_on_dark.png', height: 26, semanticLabel: 'AtLast'),
                  const SizedBox(width: 9),
                  const Text('ATLAST', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, letterSpacing: 2.4, color: AtColors.gold)),
                ]),
              ),
              const SizedBox(height: 16),
              PopIn(
                rise: true,
                delay: const Duration(milliseconds: 120),
                child: Text.rich(
                  TextSpan(children: [
                    const TextSpan(text: 'Throw in your shots.\n'),
                    TextSpan(
                      text: 'Get a reel worth sharing.',
                      style: TextStyle(
                        foreground: Paint()
                          ..shader = const LinearGradient(colors: [AtColors.aqua, AtColors.teal, AtColors.gold])
                              .createShader(const Rect.fromLTWH(0, 0, 320, 40)),
                      ),
                    ),
                  ]),
                  style: AtText.title.copyWith(fontSize: 33),
                ),
              ),
              const Spacer(),
              if (Platform.isIOS) ...[
                PopIn(
                  rise: true,
                  delay: const Duration(milliseconds: 250),
                  child: _SignButton(
                    label: 'Continue with Apple',
                    icon: Icons.apple,
                    light: true,
                    busy: _busy == 'apple',
                    onTap: () => _run('apple', s.signInWithApple),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              PopIn(
                rise: true,
                delay: const Duration(milliseconds: 330),
                child: _SignButton(
                  label: 'Continue with Google',
                  icon: Icons.g_mobiledata_rounded,
                  busy: _busy == 'google',
                  onTap: () => _run('google', s.signInWithGoogle),
                ),
              ),
              const SizedBox(height: 4),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                TextButton(
                  onPressed: () => showModalBottomSheet<void>(
                    context: context,
                    isScrollControlled: true,
                    backgroundColor: Colors.transparent,
                    builder: (_) => const _EmailSheet(),
                  ),
                  child: const Text('Use email', style: TextStyle(color: AtColors.gold, fontWeight: FontWeight.w700, fontSize: 15)),
                ),
                const Text('·', style: TextStyle(color: AtColors.textLo)),
                TextButton(
                  onPressed: s.continueAsGuest,
                  child: const Text('Look around first', style: TextStyle(color: AtColors.textLo, fontWeight: FontWeight.w700, fontSize: 15)),
                ),
              ]),
              const Text(
                'By continuing you agree to the Terms and Privacy Policy.\nYour photos stay private and are deleted from our studio within 24 hours.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11, height: 1.5, color: AtColors.textLo),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}

class _SignButton extends StatelessWidget {
  const _SignButton({required this.label, required this.icon, required this.onTap, this.light = false, this.busy = false});
  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool light, busy;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        child: GestureDetector(
          onTap: busy ? null : onTap,
          child: Container(
            height: 54,
            decoration: BoxDecoration(
              color: light ? AtColors.textHi : const Color(0x99081110),
              borderRadius: BorderRadius.circular(16),
              border: light ? null : Border.all(color: const Color(0x59EAF6F2)),
            ),
            child: busy
                ? Center(
                    child: SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2.4, color: light ? AtColors.onTeal : AtColors.teal)))
                : Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(icon, size: 26, color: light ? Colors.black : AtColors.textHi),
                    const SizedBox(width: 8),
                    Text(label, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: light ? Colors.black : AtColors.textHi)),
                  ]),
          ),
        ),
      );
}

class _EmailSheet extends StatefulWidget {
  const _EmailSheet();

  @override
  State<_EmailSheet> createState() => _EmailSheetState();
}

class _EmailSheetState extends State<_EmailSheet> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _create = false, _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    final email = _email.text.trim(), pass = _password.text;
    if (!email.contains('@') || pass.length < 6) {
      setState(() => _error = 'Enter your email and a password of at least 6 characters.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await Session.instance.signInWithEmail(email, pass, create: _create);
      if (mounted) Navigator.of(context).pop();
    } on FirebaseAuthException catch (e) {
      setState(() => _error = switch (e.code) {
            'invalid-credential' || 'wrong-password' || 'user-not-found' => 'That email and password do not match.',
            'email-already-in-use' => 'There is already an account with this email. Sign in instead.',
            'weak-password' => 'Choose a longer password.',
            _ => e.message ?? e.code,
          });
    } catch (e) {
      setState(() => _error = '$e'.replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reset() async {
    final email = _email.text.trim();
    if (!email.contains('@')) {
      setState(() => _error = 'Type your email first.');
      return;
    }
    try {
      await Session.instance.resetPassword(email);
      if (mounted) toast(context, 'Check your inbox for a reset link');
    } catch (e) {
      setState(() => _error = '$e'.replaceFirst('Exception: ', ''));
    }
  }

  InputDecoration _field(String label, IconData icon) => InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, color: AtColors.teal),
        filled: true,
        fillColor: const Color(0x14EAF6F2),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
      );

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: Container(
          padding: const EdgeInsets.fromLTRB(22, 12, 22, 28),
          decoration: const BoxDecoration(
            color: AtColors.surface,
            borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
            border: Border(top: BorderSide(color: AtColors.stroke)),
          ),
          child: SafeArea(
            top: false,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Center(child: Container(width: 44, height: 5, decoration: BoxDecoration(color: AtColors.stroke, borderRadius: BorderRadius.circular(3)))),
              const SizedBox(height: 16),
              Text(_create ? 'Create your account' : 'Sign in with email', style: AtText.titleSmall.copyWith(fontSize: 22)),
              const SizedBox(height: 16),
              TextField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email],
                  decoration: _field('Email', Icons.mail_outline_rounded)),
              const SizedBox(height: 10),
              TextField(
                  controller: _password,
                  obscureText: true,
                  autofillHints: [_create ? AutofillHints.newPassword : AutofillHints.password],
                  onSubmitted: (_) => _go(),
                  decoration: _field('Password', Icons.lock_outline_rounded)),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(_error!, style: const TextStyle(color: AtColors.danger, fontWeight: FontWeight.w600)),
              ],
              const SizedBox(height: 16),
              TealButton(label: _create ? 'Create account' : 'Sign in', busy: _busy, onTap: _go),
              const SizedBox(height: 6),
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                TextButton(
                  onPressed: () => setState(() => _create = !_create),
                  child: Text(_create ? 'I have an account' : 'New here? Create an account',
                      style: const TextStyle(color: AtColors.gold, fontWeight: FontWeight.w700)),
                ),
                if (!_create)
                  TextButton(onPressed: _reset, child: const Text('Forgot password', style: TextStyle(color: AtColors.textLo))),
              ]),
            ]),
          ),
        ),
      );
}
