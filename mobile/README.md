# Heisenberg OS - Mobile

The Flutter client of Heisenberg OS, built for Android first: cook, open front businesses, launder
money, read the DEA file and consult Saul. State is held with Provider, calls go through `http`,
and the sign-in token is kept with `shared_preferences`.

## Requirements

- Flutter 3.47.5 (it ships Dart 3.13; `sdk: ^3.10.7` in `pubspec.yaml`). The app is developed and
  checked in CI with this version, and CI also tries the latest stable release.
  The UI comes from the standalone `material_ui` package (Flutter's Material library moved out of
  the SDK in 3.47), so every file imports `package:material_ui/material_ui.dart`. Do not import
  `package:flutter/material.dart`: newer Flutter releases deprecate it and `flutter analyze`
  reports it.
- Android Studio and an emulator, or a phone with USB debugging
- The API running (see the root `README.md`)

## Run it

```bash
flutter pub get
flutter run
```

The app needs to know where the API is. The default is `http://10.0.2.2:8080/api/v1`, which is how
the **Android emulator** reaches the computer it runs on.

On a **physical phone**, use the computer's address on your network and pass it at start-up:

```bash
flutter run --dart-define=API_BASE_URL=http://192.168.1.5:8080/api/v1
```

- The phone and the computer must be on the same Wi-Fi, and the computer's firewall must allow the
  port (8080 for `go run`, 8180 for the Docker stack).
- With the Docker stack from the repository root, use port **8180**:
  `--dart-define=API_BASE_URL=http://192.168.1.5:8180/api/v1`.
- Plain `http://` only works in **debug** builds: cleartext traffic is allowed in
  `android/app/src/debug/AndroidManifest.xml` and nowhere else. A release build needs an `https://`
  address.

The API accepts requests without an `Origin` header, which is what a native app sends, so no CORS
setting is needed for the phone.

## Build a release

1. Create a signing key once, and keep it (and its passwords) somewhere safe. An app signed with a
   different key cannot update an installed one.

   ```bash
   keytool -genkey -v -keystore android/release.jks -keyalg RSA -keysize 2048 -validity 10000 -alias heisenberg
   ```

2. Describe it in `android/key.properties`. Both files are git-ignored.

   ```properties
   storeFile=release.jks
   storePassword=...
   keyAlias=heisenberg
   keyPassword=...
   ```

3. Build with the public `https://` address of the API. Without it the app looks for the API on the
   emulator's `10.0.2.2` and cannot connect.

   ```bash
   flutter build appbundle --dart-define=API_BASE_URL=https://game.example.com/api/v1
   ```

Without `key.properties` a release build is signed with the debug key, which the stores refuse.

## Check it

```bash
flutter analyze    # must say: No issues found!  (info-level findings fail it too)
flutter test       # 218 tests
```

## How it is built

```
lib/
  main.dart                  app root: the shared ApiService, AuthProvider and, per session, the
                             game providers
  models/game.dart           typed models (Empire, FrontBusiness, Rules, DeaThreat, LegalCase,
                             Transaction, LaunderResult, ...) and the parsing helpers
  services/                  ApiService (typed errors, Bearer token) and the token stores
  providers/                 AuthProvider and GameProvider, LedgerProvider, DeaProvider,
                             LegalProvider (all built on SafeNotifier)
  screens/                   auth_gate, splash, login, register, dashboard, empire, fronts,
                             launder, dea, legal
  widgets/                   Panel, ErrorBanner, RiskBadge, SuspicionBar, ThreatChart, StatCard
  utils/                     format, validation (mirrors the server's rules), dea (chart helpers)
test/                        unit tests for everything above plus widget smoke tests
```

Things worth knowing before changing code:

- **The server owns the rules.** The numbers for laundering, effort limits and fronts come from
  `rules` in `GET /game/state`; screens read them from `GameProvider` and never hard-code them.
- **One session, one set of providers.** The game providers are created above `MaterialApp`, keyed
  by the sign-in state, so signing out or in rebuilds all of them. No number from one player can
  show up for the next. Screens that await something must check `mounted` before using
  `Navigator` or `context` afterwards.
- **Loads never throw.** A failed refresh keeps the last numbers and sets an error the screen shows
  with a retry button; actions (cook, launder, ...) throw `ApiException` with a message that is
  safe to show.
- **Errors are readable.** `ApiException.message` is the server's own sentence when there is one,
  never HTML or a stack trace.
- **Tests and the UI toolkit.** Widget tests use `MockClient` and `MemoryTokenStore`. Never call
  `pumpAndSettle` while a `CircularProgressIndicator` is on screen; it never settles. Use
  `pump(Duration)`.
- `Color.withOpacity` is deprecated here: use `withValues(alpha: ...)`.
