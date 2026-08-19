# 🎵 Looped

**Looped** is a mobile app that turns dancing into a social competition. Track how much you dance at parties, compete with friends, climb the global ranking, and share your sessions on Instagram.

---

## 📱 Features

- **Dance Tracking** — Uses the phone's built-in pedometer and motion sensors to measure your movement on the dance floor in real time.
- **Anti-cheat System** — Smart detection to ensure rankings stay fair and movement is genuine.
- **Global Party Ranking** — Every party has its own leaderboard. See who danced the most across all events.
- **Party Feed** — Browse all active and upcoming parties from the main menu.
- **Private Events** — Create or join private competitions with friends.
- **Friend Requests** — Add friends and compare sessions.
- **Organizer Dashboard** — Event creators get live stats for their parties.
- **Instagram Sharing** — Share your session summary to Stories. Goes straight
  into the Stories composer once a Facebook App ID is set; falls back to the
  system share sheet until then.
- **Push Notifications** — Event reminders and social alerts. Requires Firebase
  (see [Configuration](#-configuration)).

---

## 🛠️ Tech Stack

| Layer | Technology |
|-------|------------|
| Mobile Frontend | Flutter 3.38.5 (Dart 3.10) |
| Backend | Node.js 22 + Express 5 (REST) |
| Database | MongoDB Atlas |
| Deployment | Render (`server/`) |
| Push | Firebase Cloud Messaging (HTTP v1) |
| Images | Cloudinary (optional; local disk otherwise) |
| Email | Resend (optional) |

---

## 🚀 Getting Started

### Prerequisites

- [Flutter 3.38.5](https://flutter.dev/docs/get-started/install) — pinned; newer
  SDKs do not resolve the plugin set in `pubspec.lock`
- [Node.js](https://nodejs.org/) 18+ (22 in CI)
- A [MongoDB](https://www.mongodb.com/) instance (local or Atlas)
- Android SDK 36 + build-tools 36.1.0

### Clone

```bash
git clone https://github.com/geroveglia/looped-mvp.git
cd looped-mvp
```

### Backend

```bash
cd server
npm install
cp .env.example .env      # then fill it in
npm start
```

`MONGODB_URI` and `JWT_SECRET` are mandatory — the process exits on startup
without them. Everything else is optional and degrades gracefully.

```bash
npm test                  # node:test, no database needed
```

### App

```bash
cd frontend
flutter pub get
flutter run --dart-define=API_URL=http://10.0.2.2:3000   # emulator
```

`AppConfig.baseUrl` defaults to the deployed API, so release builds need no
flags. Override with `--dart-define=API_URL=...` to point at a local server.

```bash
flutter test
flutter analyze
```

---

## 🔐 Configuration

Everything below is optional — the app and API run without any of it — but each
one is required before a store release.

| What | Where | Without it |
|---|---|---|
| **Release signing** | `frontend/android/key.properties` | Release builds use debug keys; Play rejects them. See [README-signing.md](frontend/android/README-signing.md). |
| **Firebase** | `frontend/android/app/google-services.json` + `FIREBASE_SERVICE_ACCOUNT` | Every push is a silent no-op. See [README-firebase.md](frontend/android/README-firebase.md). |
| **Cloudinary** | `CLOUDINARY_*` env vars | Images land on the container's disk and are wiped on every deploy. |
| **Resend** | `RESEND_API_KEY`, `MAIL_FROM` | Password-reset codes cannot be delivered in production. |
| **Facebook App ID** | `AppConfig.facebookAppId` | Instagram sharing falls back to the system share sheet. |
| **Google OAuth** | `GOOGLE_CLIENT_ID` + the signing SHA-1 registered in Google Cloud | Google Sign-In fails in release with `ApiException: 10`. |

Server variables are documented in [`server/.env.example`](server/.env.example).

---

## 📁 Project Structure

```
looped-mvp/
├── frontend/            # Flutter mobile app
│   ├── lib/             # Dart sources
│   ├── test/            # Unit and widget tests
│   ├── tool/            # generate_icon.js — regenerates assets/logo*.png
│   └── android/         # Signing and Firebase setup docs live here
├── server/              # Node.js REST API
│   ├── routes/          # 44 endpoints
│   ├── utils/           # Ranks, streaks, push, mail, media
│   └── test/            # node:test suites
├── .github/workflows/   # CI
├── nixpacks.toml        # Railway build config (legacy)
├── railway.json         # Railway settings (legacy)
└── render.yaml          # Render service definition (current)
```

---

## ✅ CI

[`.github/workflows/ci.yml`](.github/workflows/ci.yml) runs on every push and PR:

- **Backend** — `npm ci` + `npm test`
- **App** — `flutter analyze`, `flutter test`, and a release APK build
  (unsigned; CI has no keystore)

---

## 🗺️ Roadmap

- [x] Push notifications for events *(code complete; needs a Firebase project)*
- [x] In-app friend requests
- [x] DJ/organizer dashboard
- [ ] **Sign in with Apple** — Apple requires it wherever Google Sign-In is
      offered. The button in `login_screen.dart` is still a no-op, which is an
      automatic App Store rejection.
- [ ] **iOS build** — the target has never been compiled. Needs a Mac: the
      Podfile is generated on the first `flutter build ios`, and the iOS OAuth
      reversed client ID is still commented out in `Info.plist`.
- [ ] iOS & Android store release

---

## 👤 Author

**Geronimo Veglia** — [@geroveglia](https://github.com/geroveglia) · [LinkedIn](https://linkedin.com/in/geronimo-veglia-78a77a189)
