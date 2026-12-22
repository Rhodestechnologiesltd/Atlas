# AtLast 2.1: developer handoff

AtLast turns photos and videos into beat-synced reels, and selfies into AI portraits ("AI looks").
It has two parts:

| Folder | What it is | Tech |
|---|---|---|
| `app/` | The iOS + Android app | Flutter 3.47+ / Dart 3.11+ |
| `backend/` | "The studio": the API the app talks to. It renders reels and makes AI portraits. | Python 3.12, FastAPI, ffmpeg, OpenCV |
| `deploy/` | Production setup for the studio: Docker Compose + Caddy (automatic HTTPS) | Docker |
| `gpu-worker/` | Optional, for later: our own AI portrait engine on a GPU | PyTorch, diffusers |

`README.md` has the full setup guide and `STORE.md` has the store listing text, privacy answers and
App Review notes.

## Identifiers

| | Value |
|---|---|
| App name | AtLast (store name: "AtLast: Reels & AI Looks") |
| iOS bundle ID | `com.atlast.atlastReels` |
| Android package | `com.atlast.atlast_reels` (cannot change after the first Play upload) |
| Version | `2.1.0+3` in `app/pubspec.yaml`. Raise the `+N` build number for every upload. |

## 1. Put the studio online first

The app is useless without a reachable studio. The app on the owner's phone currently points at a Mac
on home Wi-Fi.

1. A Linux server with 4 vCPU and 8 GB RAM (no GPU needed), Docker installed, and a domain (e.g.
   `studio.example.com`) pointing at it.
2. `cp deploy/.env.example deploy/.env` and fill it in. At minimum: `DOMAIN`,
   `REPLICATE_API_TOKEN` (the owner will give it to you directly), `SUPPORT_EMAIL`, a random
   `ADMIN_TOKEN`. Keep `ENFORCE_LIMITS=0` for beta testing.
3. `cd deploy && docker compose up -d --build`
4. Check: `https://<domain>/api/me` returns JSON, and `https://<domain>/privacy` shows the policy.
5. Copy the AI look sample pictures: `backend/assets/looks/*.jpg` are included in this package. If any
   look is missing a picture, run `python tool/make_look_samples.py` with `REPLICATE_API_TOKEN` set.

**Secrets:** API keys (Replicate, RevenueCat secret, admin token) live only in `deploy/.env` on the
server. Never put them in the app, in git, or in chat.

## 2. Build the app

```bash
cd app
flutter pub get
# all builds take the studio address at build time:
DEFINES="--dart-define=REELS_API=https://<studio domain>"
```

Optional defines, needed before the public launch (see README sections 3–4):
`FIREBASE_API_KEY`, `FIREBASE_APP_ID_IOS`, `FIREBASE_APP_ID_ANDROID`, `FIREBASE_SENDER_ID`,
`FIREBASE_PROJECT_ID`, `FIREBASE_IOS_BUNDLE_ID`, `GOOGLE_SERVER_CLIENT_ID`, `GOOGLE_IOS_CLIENT_ID`,
`REVENUECAT_IOS_KEY`, `REVENUECAT_ANDROID_KEY`. Without them the app runs in guest mode with no
payments, which is fine for beta testing.

### iOS → TestFlight
1. Apple Developer Program membership is required. Open `app/ios/Runner.xcworkspace` in Xcode, then
   under Signing & Capabilities pick the team and keep automatic signing.
2. App Store Connect → Apps → + New App, using the bundle ID above.
3. `flutter build ipa --release $DEFINES`
4. Upload `build/ios/ipa/*.ipa` with Transporter (or Xcode Organizer).
   `ITSAppUsesNonExemptEncryption = NO` is already set in Info.plist.
5. TestFlight → Internal Testing (instant, up to 100 people). External testing and public links
   need a one-time beta review.

### Android → Google Play testing
1. Create an upload key once and keep it safe (losing it is painful):
   `keytool -genkey -v -keystore ~/atlast-upload.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload`
2. Create `app/android/key.properties` (already git-ignored):
   ```
   storePassword=...
   keyPassword=...
   keyAlias=upload
   storeFile=/absolute/path/to/atlast-upload.jks
   ```
   `android/app/build.gradle.kts` already uses it for release builds.
3. `flutter build appbundle --release $DEFINES` → upload `build/app/outputs/bundle/release/app-release.aab`
   in Play Console → Testing → Internal testing (then Closed testing).
4. **Important:** a personal Play developer account created after 13 Nov 2023 must run a **closed test
   with at least 12 testers for 14 continuous days** before it can publish to production. Start the
   closed test early.

## 3. Check before uploading

- `flutter analyze`: should report no issues in `lib/`.
- On a real device, test: sign-in screen → "Look around first" (guest), make a reel (Gather →
  Brewing → Result → Share), a Recipe, an AI look (1 version), Me tab, the Pro screen opens.
- Studio tests: `cd backend && pip install -r requirements.txt -r requirements-dev.txt && pytest -q tests`
  (11 tests, about 5 minutes; needs ffmpeg).

## 4. Not done yet (needed before the public launch, not for beta)

1. Firebase project for sign-in (Apple, Google, email): README section 3.
2. Store products and RevenueCat (Pro / Studio monthly + yearly, picture packs): README section 4.
   Then set `REVENUECAT_SECRET_KEY` and `ENFORCE_LIMITS=1` on the studio.
3. Apple Small Business Program enrolment (15% fee).
4. Legal review of the privacy policy and terms (`backend/app/legal/`), especially kids' photos.
5. App icons and splash are in place; store screenshots and the preview video still need making
   (tips in STORE.md).
