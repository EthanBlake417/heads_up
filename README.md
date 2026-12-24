# Guess It

A party guessing game for Android, built with Flutter. One player holds the
phone to their forehead while the others describe the word on screen.

- **Tilt down**: correct. **Tilt up**: pass. **Swipe**: end the round early.
- Decks download from Firebase and are stored on the device, so the game works offline.
- Players can make their own decks (they stay on the device and are never removed by sync).
- An admin mode can edit the online decks.

## Project layout

| Path | What's there |
| --- | --- |
| `lib/main.dart` | App entry: starts Firebase, shows the UI, syncs decks in the background |
| `lib/screens/` | Screens: home (`home_page.dart`), game, results, store, settings, deck editors |
| `lib/game/tilt_detector.dart` | Turns accelerometer readings into correct / pass / next-word |
| `lib/repositories/category_repository.dart` | Decks on the device and syncing them with Firebase |
| `lib/services/database_helper.dart` | SQLite schema and queries (`schemaVersion`, migrations) |
| `lib/services/firebase_service.dart` | Firestore reads and admin writes |
| `test/` | Unit tests for tilt detection and deck sync |

## Running

```sh
flutter pub get
flutter run            # on a connected Android phone (needs a real accelerometer)
flutter test           # unit tests, no device needed
```

Tilt thresholds and timings live in `lib/utils/game_constants.dart`.
