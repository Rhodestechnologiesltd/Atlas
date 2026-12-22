import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'config.dart';
import 'reel_api.dart';

/// Everything about the person using the app: who they are, their plan, their brews.
///
/// Sign-in (Firebase) and subscriptions (RevenueCat) switch on when they are configured
/// (see Config and the README). Until then the app runs in guest mode against the studio.
class Session extends ChangeNotifier {
  Session._();
  static final instance = Session._();

  late SharedPreferences _prefs;
  late String deviceId;
  bool firebaseReady = false;
  bool storeReady = false;
  bool guest = false;
  bool soundOn = true;
  Account? account;
  String _storePlan = 'free'; // from RevenueCat on this device: free | pro | studio
  final brews = <Brew>[];
  final _api = ReelApi();

  User? get user => firebaseReady ? FirebaseAuth.instance.currentUser : null;
  bool get signedIn => user != null || guest;
  /// free | pro | studio. The store on this device wins; the studio's answer covers other devices.
  String get plan {
    if (_storePlan != 'free') return _storePlan;
    final a = account;
    return a != null && a.enforced ? a.plan : 'free';
  }

  bool get isPro => plan != 'free';
  bool get isStudio => plan == 'studio';
  String get displayName {
    final u = user;
    final name = u?.displayName?.trim();
    if (name != null && name.isNotEmpty) return name.split(' ').first;
    final mail = u?.email;
    if (mail != null && mail.isNotEmpty) return mail.split('@').first;
    return 'there';
  }

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    deviceId = _prefs.getString('device_id') ?? _newId();
    await _prefs.setString('device_id', deviceId);
    guest = _prefs.getBool('guest') ?? false;
    soundOn = _prefs.getBool('sound') ?? true;
    _loadBrews();

    ReelApi.authHeaders = () async {
      final h = {'X-Device-Id': deviceId};
      final token = await user?.getIdToken();
      if (token != null) h['Authorization'] = 'Bearer $token';
      return h;
    };

    await _initFirebase();
    await _initStore();
    unawaited(refreshAccount());
  }

  Future<void> _initFirebase() async {
    try {
      final opts = Config.firebaseApiKey.isEmpty
          ? null
          : FirebaseOptions(
              apiKey: Config.firebaseApiKey,
              appId: Platform.isIOS ? Config.firebaseAppIdIos : Config.firebaseAppIdAndroid,
              messagingSenderId: Config.firebaseSenderId,
              projectId: Config.firebaseProjectId,
              iosBundleId: Config.firebaseIosBundleId.isEmpty ? null : Config.firebaseIosBundleId,
            );
      await Firebase.initializeApp(options: opts).timeout(const Duration(seconds: 8));
      firebaseReady = true;
      FirebaseAuth.instance.authStateChanges().listen((u) async {
        if (u != null && storeReady) {
          try {
            await Purchases.logIn(u.uid); // RevenueCat app user id = Firebase uid (the studio checks the same id)
          } catch (_) {}
        }
        await refreshAccount();
        notifyListeners();
      });
    } catch (e) {
      debugPrint('Firebase is not set up yet, guest mode only: $e');
      firebaseReady = false;
    }
  }

  Future<void> _initStore() async {
    final key = Platform.isIOS ? Config.revenueCatIos : Config.revenueCatAndroid;
    if (key.isEmpty) return;
    try {
      await Purchases.configure(PurchasesConfiguration(key));
      storeReady = true;
      Purchases.addCustomerInfoUpdateListener(_onCustomerInfo);
      _onCustomerInfo(await Purchases.getCustomerInfo());
    } catch (e) {
      debugPrint('RevenueCat not available: $e');
    }
  }

  void _onCustomerInfo(CustomerInfo info) {
    final active = info.entitlements.active;
    _storePlan = active.containsKey(Config.studioEntitlement)
        ? 'studio'
        : active.containsKey(Config.proEntitlement)
            ? 'pro'
            : 'free';
    notifyListeners();
  }

  Future<void> refreshAccount() async {
    try {
      account = await _api.me();
      notifyListeners();
    } catch (_) {
      // Offline or the studio is not running: keep what we had.
    }
  }

  // ------------------------------------------------------------------ sign in

  Future<void> signInWithApple() async {
    _needFirebase();
    final provider = AppleAuthProvider()
      ..addScope('email')
      ..addScope('name');
    await FirebaseAuth.instance.signInWithProvider(provider);
    await _signedIn();
  }

  bool _googleReady = false;

  Future<void> signInWithGoogle() async {
    _needFirebase();
    final google = GoogleSignIn.instance;
    if (!_googleReady) {
      await google.initialize(
        clientId: Config.googleIosClientId.isEmpty ? null : Config.googleIosClientId,
        serverClientId: Config.googleServerClientId.isEmpty ? null : Config.googleServerClientId,
      );
      _googleReady = true;
    }
    final account = await google.authenticate();
    final idToken = account.authentication.idToken;
    if (idToken == null) throw Exception('Google did not return a sign-in token');
    await FirebaseAuth.instance.signInWithCredential(GoogleAuthProvider.credential(idToken: idToken));
    await _signedIn();
  }

  /// Signs in, or creates the account when [create] is true.
  Future<void> signInWithEmail(String email, String password, {required bool create}) async {
    _needFirebase();
    final auth = FirebaseAuth.instance;
    if (create) {
      await auth.createUserWithEmailAndPassword(email: email, password: password);
    } else {
      await auth.signInWithEmailAndPassword(email: email, password: password);
    }
    await _signedIn();
  }

  Future<void> resetPassword(String email) async {
    _needFirebase();
    await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
  }

  Future<void> continueAsGuest() async {
    guest = true;
    await _prefs.setBool('guest', true);
    notifyListeners();
  }

  Future<void> signOut() async {
    if (firebaseReady) {
      await FirebaseAuth.instance.signOut();
      try {
        await GoogleSignIn.instance.signOut();
      } catch (_) {}
    }
    if (storeReady) {
      try {
        await Purchases.logOut();
      } catch (_) {}
    }
    guest = false;
    await _prefs.setBool('guest', false);
    notifyListeners();
  }

  /// App Store rule: people who can create an account must be able to delete it in the app.
  Future<void> deleteAccount() async {
    await user?.delete();
    brews.clear();
    await _saveBrews();
    await signOut();
  }

  Future<void> _signedIn() async {
    guest = false;
    await _prefs.setBool('guest', false);
    await refreshAccount();
    notifyListeners();
  }

  void _needFirebase() {
    if (!firebaseReady) {
      throw Exception('Sign-in is not connected yet. Add your Firebase project (see README), '
          'or continue as a guest for now.');
    }
  }

  // ------------------------------------------------------------------ subscriptions

  /// The store's offerings by id (Config.proOffering, studioOffering, packsOffering). Empty until
  /// RevenueCat is connected; the paywall then shows placeholder prices.
  Future<Map<String, List<Package>>> offerings() async {
    if (!storeReady) return const {};
    final o = await Purchases.getOfferings();
    return {for (final e in o.all.entries) e.key: e.value.availablePackages};
  }

  /// Buys a plan or a picture pack. Returns true when it went through.
  Future<bool> buy(Package p) async {
    final res = await Purchases.purchase(PurchaseParams.package(p));
    _onCustomerInfo(res.customerInfo);
    await refreshAccount();
    return true;
  }

  Future<bool> restore() async {
    if (!storeReady) return false;
    _onCustomerInfo(await Purchases.restorePurchases());
    await refreshAccount();
    return isPro;
  }

  // ------------------------------------------------------------------ settings + brews

  Future<void> setSound(bool on) async {
    soundOn = on;
    await _prefs.setBool('sound', on);
    notifyListeners();
  }

  void _loadBrews() {
    brews.clear();
    final raw = _prefs.getString('brews');
    if (raw == null) return;
    try {
      for (final b in jsonDecode(raw) as List) {
        brews.add(Brew.fromJson((b as Map).cast<String, dynamic>()));
      }
    } catch (_) {}
  }

  Future<void> _saveBrews() =>
      _prefs.setString('brews', jsonEncode([for (final b in brews.take(60)) b.toJson()]));

  Future<void> addBrew(Brew b) async {
    brews.removeWhere((x) => x.id == b.id);
    brews.insert(0, b);
    await _saveBrews();
    notifyListeners();
  }

  Future<void> removeBrew(String id) async {
    brews.removeWhere((x) => x.id == id);
    await _saveBrews();
    notifyListeners();
  }

  static String _newId() {
    final r = Random.secure();
    return List.generate(16, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
  }
}
