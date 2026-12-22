# AtLast 2.0

Throw your photos and videos into the cauldron and get a reel cut to the beat. It comes out
re-framed for TikTok, Instagram, Facebook and YouTube, from 50 ready-made **Recipes**. Add a
selfie for any of the 100 **AI looks**. Sign in with Apple, Google or email. Free plan plus
**AtLast Pro**.

```
app/       Flutter app for iOS and Android (campfire theme, witch-fire teal)
backend/   The studio: FastAPI + ffmpeg (reels, recipes, sizes, AI looks, plans)
```

The app runs **right away** in test mode, with guest sign-in, no limits and the offline AI-look
effects. Sign-in, subscriptions and the real AI model switch on when you add their keys (steps 3–5).

---

## 1. Run the studio (backend) on your Mac

```bash
cd ~/Downloads/AtLast/reel/backend
source .venv/bin/activate                 # the venv you made before
pip install -r requirements.txt           # new: opencv (face framing), PyJWT (sign-in tokens)
pip install -r requirements-ai.txt        # optional: cleaner cut-outs for offline AI looks
.venv/bin/python -m uvicorn app.main:app --host 0.0.0.0 --port 8000
```

Check it at http://localhost:8000/api/health and http://localhost:8000/api/recipes.

Tests (they render real reels, about 5 minutes): `pytest -q`

## 2. Run the app on your iPhone

```bash
cd ~/Downloads/AtLast/reel/app
flutter pub get
dart run flutter_native_splash:create     # the launch screen now uses the forest colour
flutter run --release --dart-define=REELS_API=http://<your-mac-ip>:8000
```

That's all you need for a working app in guest mode. Tap **Look around first** on the sign-in screen.

## 3. Sign in (Firebase): Apple, Google, email

1. Go to https://console.firebase.google.com and create the project **AtLast**.
2. Add an iOS app with your bundle id and an Android app with your package name.
   - Download `GoogleService-Info.plist` and drag it into Xcode under `Runner/`.
   - Put `google-services.json` in `app/android/app/`.
   - Or skip both files and pass the `FIREBASE_*` values with `--dart-define` (see `lib/core/config.dart`).
3. Go to **Authentication → Sign-in method** and enable **Apple**, **Google** and **Email/Password**.
4. **Apple:** in Xcode, open Runner → Signing & Capabilities → **+ Sign in with Apple**. This needs
   the paid Apple Developer Program. App Store rules require Sign in with Apple when you offer Google.
5. **Google on iOS:** add the reversed iOS client id (`com.googleusercontent.apps.…`) as a URL scheme
   (Runner → Info → URL Types). Pass `--dart-define=GOOGLE_IOS_CLIENT_ID=…` and
   `--dart-define=GOOGLE_SERVER_CLIENT_ID=<web client id>`.
6. **Studio:** start it with `FIREBASE_PROJECT_ID=<your project id>` so it only accepts signed-in users.

## 4. Plans and payments (RevenueCat)

| Plan | Price (set in the stores) | What's included |
|---|---|---|
| Free | $0 | 4 AI pictures and 3 watermarked reels a month (9:16, up to 30 s) |
| **Pro** | $9.99 a month, or $59.99 a year with a 7-day free trial | 100 AI pictures a month, unlimited reels, no watermark, every size, all looks and recipes |
| **Studio** | $29.99 a month, or $299.99 a year with a 7-day free trial | 500 AI pictures a month, everything in Pro, 8 versions per look |
| Picture pack | $3.99 once (20 pictures); optional $9.99 (60) | used after the monthly allowance; never expires |

1. **Before anything else:** enrol in Apple's App Store Small Business Program
   (developer.apple.com/app-store/small-business-program). It cuts Apple's fee from 30% to 15%.
   Google Play subscriptions are 15% already.
2. **Create the products** in App Store Connect and Google Play Console:
   - Subscription group "AtLast": `atlast_pro_monthly`, `atlast_pro_yearly` (7-day free trial),
     `atlast_studio_monthly`, `atlast_studio_yearly` (7-day free trial). Put Studio above Pro in the
     group so moving up is an upgrade.
   - Consumables: `atlast_pack_20` (and `atlast_pack_60` if you want it).
   - Use the stores' local prices per country. Lower prices in India, Africa and the Gulf sell far more.
3. **In RevenueCat** (app.revenuecat.com): add both apps, then create:
   - Entitlements: **pro** (attach all four subscriptions) and **studio** (attach the two Studio ones).
   - Offerings: **default** with the Pro monthly and yearly packages, **studio** with the Studio
     monthly and yearly packages, and **packs** with the pack products.
4. Run the app with `--dart-define=REVENUECAT_IOS_KEY=appl_…` and `--dart-define=REVENUECAT_ANDROID_KEY=goog_…`.
5. Start the studio with `REVENUECAT_SECRET_KEY=sk_…` and `ENFORCE_LIMITS=1`. The allowances can be
   changed with `FREE_AI_PICTURES`, `PRO_AI_PICTURES`, `STUDIO_AI_PICTURES`, `FREE_REELS_PER_MONTH` and
   `PACK_PRODUCTS` (product id:pictures). Pictures that fail to brew are given back automatically.

## 5. Real AI looks (Replicate)

Without a key, AI looks use the studio's offline effects. These work, but they are simpler: your
cut-out goes into a drawn scene. For the real thing, where you appear as a knight or an astronaut
with your face kept:

```bash
export REPLICATE_API_TOKEN=r8_…           # https://replicate.com/account/api-tokens
# optional, the default is google/nano-banana-2.1 (best at keeping the person's face)
export REPLICATE_MODEL=google/nano-banana-2.1
```

Each picture costs about $0.02–0.03 on Replicate. The looks are in `backend/engine/looks.py` and the
face-keeping instruction is `identity_prompt` in `backend/engine/aigen.py`. Sample pictures for the
look cards are made with `python tool/make_look_samples.py` (it only makes the missing ones, so run it
again after adding looks).

**Our own AI later:** from about 20,000 pictures a month, run the open model on your own GPU
instead: see `gpu-worker/README.md`, then set `SELFHOST_URL` and `SELFHOST_TOKEN`.

**Kids looks:** the app asks a parent or guardian to confirm. Selfies are deleted within 24 hours.
Before you publish, add this to your privacy policy and to the App Store privacy answers.

## What's new in 2.1

- **Plans:** Free, Pro and Studio (monthly or yearly, 7-day free trial on yearly) plus picture packs.
  New paywall, AI pictures counted per picture, failed pictures given back.
- **Better likeness:** portraits now use Nano Banana 2.1 with an instruction that keeps the exact face.
  The look screen shows selfie tips.
- **Seasonal:** 8 seasonal recipes (Diwali, Eid, Christmas, New Year, Valentine's, Holi, Graduation,
  Back to school) and 12 seasonal AI looks. Add more each month in `recipes.py` and `looks.py`.
- **Ratings:** the app asks for a store rating after a user saves a result (at most 3 times, 60 days apart).
- **Numbers:** `/api/admin/stats` shows active users, reels, AI pictures and estimated AI cost.
- **Own AI ready:** `gpu-worker/` runs Qwen-Image-Edit-2511 on your own GPU when volume justifies it.

## What's new in 2.0

- **Campfire design:** night forest, fireflies, mist and embers on every screen. The brewing screen
  has a real cauldron over a log fire. The flames surge and flare as each photo is thrown in, the
  potion bubbles, refined shots rise out of the steam, and you hear crackling wood. The sounds are
  synthesised, so nothing needs licensing.
- **Real before/after:** while brewing and on the result screen, your original photo wipes to the refined shot.
- **Sizes:** make any reel in 9:16, 4:5, 1:1 or 16:9. Faces are found (YuNet detector) and kept in
  frame, and wide shots get a blurred fill. On the Share screen, each app gets its own size, or tap
  **Save all 4 sizes**.
- **Recipes:** 50 themes in 14 categories. Each has fixed clip slots in beats, its own music style,
  colour look, cut style (cut, fade or white flash) and animated title (slam, script, stack,
  outline, minimal or retro). Fill the slots or tap Auto-fill.
- **AI looks:** 100 looks (40 men, 40 women, 20 kids). Choose 1, 4 or 8 versions, then hold to see
  the before. Tap **Put it in a reel** to use the results.
- **Accounts and plans:** Apple, Google and email sign-in, a usage meter, a Pro paywall with restore,
  and in-app account deletion (an App Store requirement).
- **Studio:** `/api/recipes`, `/api/looks`, `/api/portraits`, `/api/reels/{id}/export`, `/api/me`.
  All 10 end-to-end tests pass.

## Studio settings (environment variables)

| Variable | Default | What it does |
|---|---|---|
| `REELS_DATA` | `./data` | where jobs and files live (deleted after 24 h) |
| `REELS_API_KEY` | – | if set, the app must send it (`--dart-define=REELS_KEY=…`) |
| `FIREBASE_PROJECT_ID` | – | require signed-in users |
| `REVENUECAT_SECRET_KEY` | – | check who is Pro |
| `ENFORCE_LIMITS` | `0` | `1` turns on the free-plan limits and watermark |
| `REPLICATE_API_TOKEN` / `REPLICATE_MODEL` | – / `google/nano-banana-2.1` | real AI looks |
| `FREE_AI_PICTURES` / `PRO_AI_PICTURES` / `STUDIO_AI_PICTURES` | 4 / 100 / 500 | AI pictures a month per plan |
| `PACK_PRODUCTS` | `atlast_pack_20:20,atlast_pack_60:60` | picture packs (product id:pictures) |
| `SELFHOST_URL` / `SELFHOST_TOKEN` | – | use our own GPU worker for AI looks |
| `AI_PROVIDER` | auto | force `selfhost`, `openai`, `replicate` or `local` |
| `ADMIN_TOKEN` | – | turns on `/api/admin/stats` (header `X-Admin-Token`) |

## Going live

1. **Host the studio:** put any Linux server (2–4 CPU cores) behind a domain, then run `deploy/docker-compose.yml`. Fill in `deploy/.env` from `.env.example` first. Caddy adds HTTPS automatically.
2. **Point the app at it:** build with `--dart-define=REELS_API=https://<your domain>`. The privacy, terms and support pages are served by the studio at `/privacy`, `/terms` and `/support`. Set your contact address with `SUPPORT_EMAIL`. These pages are a sound starting point, not legal advice, so have them checked for your country.
3. **Remove the development allowances:**
   - Delete `NSAllowsArbitraryLoads` from `ios/Runner/Info.plist`.
   - Delete `android:usesCleartextTraffic="true"` from `AndroidManifest.xml`.
   - Both are only needed for plain `http://` to your Mac.
4. **Store listings:** the text, keywords and privacy answers are in `STORE.md`.
5. **Build:** `flutter build ipa --release --dart-define=...` for iOS (upload it with Xcode's Organizer or Transporter), and `flutter build appbundle --release --dart-define=...` for Android.
