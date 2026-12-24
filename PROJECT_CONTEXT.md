Read PROJECT_CONTEXT.md, pubspec.yaml, lib/main.dart, lib/usp_features.dart, and lib/extra_features.dart first.
Do NOT edit any files yet.
Give me:
1) A concise audit from `flutter analyze` (real errors/warnings vs info hints).
2) Exact spots where double math should move to integer paise and where SharedPreferences couples to the UI.
3) Any leftover demo buttons/text (including Quick Demo Pins in lib/extra_features.dart).
4) A safe, small-step plan to fix the release APK lock/build check and start Phase 1 (Android release keystore, version bump, unit tests, Drift/SQLite migration) without breaking existing features.
- Rebuilt and updated release APK (TripTab.apk) after demo cleanup.