# Guess It

A party guessing game for Android, built with Flutter. One player holds the
phone to their forehead while the others describe the word on screen.

- **Tilt down**: correct. **Tilt up**: pass. **Swipe**: end the round early.
- Decks download from Firebase and are stored on the device, so the game works offline.
- Players can make their own decks, with words from the AI (Gemini via Firebase AI Logic) or pasted in. They stay on the device and are never removed by sync.
- Players can share a deck for review. The admin approves or rejects it (Manage Decks → inbox icon); approved decks join the online decks.
- An admin account (Firebase email/password sign-in) can edit the online decks.
- Phones without a motion sensor fall back to tap controls.

## Project layout

| Path | What's there |
| --- | --- |
| `lib/main.dart` | App entry: starts Firebase, shows the UI, syncs decks in the background |
| `lib/screens/` | Screens: home (`home_page.dart`), game, results, store, settings, deck editors |
| `lib/game/tilt_detector.dart` | Turns accelerometer readings into correct / pass / next-word |
| `lib/repositories/category_repository.dart` | Decks on the device and syncing them with Firebase |
| `lib/services/database_helper.dart` | SQLite schema and queries (`schemaVersion`, migrations) |
| `lib/services/firebase_service.dart` | Firestore reads and admin writes |
| `lib/services/ai_word_generator.dart` | Asks Gemini for deck words (model name and prompt) |
| `lib/services/submission_service.dart` | Shared decks: send, list, approve, reject |
| `lib/utils/icon_mapping.dart` | Deck icon names and the icons they stand for |
| `lib/game/game_feedback.dart` | Sound, vibration and keep-screen-awake (swappable in tests) |
| `lib/utils/error_reporter.dart` | Logs errors the app recovers from (debug output only) |
| `firestore.rules` | Database security rules: anyone reads decks and can send a shared deck; only the admin writes |
| `test/` | Tests for tilt detection, deck sync and the game screen |

## Running

```sh
flutter pub get
flutter run            # on a connected Android phone (needs a real accelerometer)
flutter test           # unit tests, no device needed
```

Tilt thresholds and timings live in `lib/utils/game_constants.dart`.

## AI deck words

The deck creator calls Gemini through Firebase AI Logic (Gemini Developer API,
free tier); there is no API key in the app. It must be switched on once in the
Firebase console (AI Logic → Get started → Gemini Developer API). If the AI is
unavailable, the creator offers to copy the prompt for any chatbot instead.
To change the model, edit `AiWordGenerator.model`.

## Online deck data

Each deck is a document in `categories` with `name`, `icon`, `lastUpdated`
and `words`, a list of strings. The app reads `words` from the deck document,
so a whole deck costs one Firestore read (the free plan allows 50,000 a day).
The deck list in `metadata/version.decks` (name, icon and lastUpdated for
every deck) lets phones check every deck in one read, so any script that edits
a deck must update its entry there too.

Decks used to keep one document per word in a `categories/{id}/words`
subcollection. Versions from 1.1.7 no longer read or write it (1.1.5 and 1.1.6
fall back to it only for decks without a `words` list), and
`tool/delete_old_word_docs.py` deletes those old documents.

## Admin access

Admin mode is a Firebase Auth email/password sign-in (Settings → Admin Mode).
The app only uses it to show admin screens; the real protection is
`firestore.rules`, which accepts writes only from the admin's user ID.
Deploy rule changes with:

```sh
firebase deploy --only firestore:rules
```

## Release builds

Release builds are signed with the upload key in `android/app/upload-keystore.jks`,
configured by `android/key.properties`. **Neither file is in git**: keep backups
of both somewhere safe. Without them you can't publish updates on Google Play.
A fresh clone without `key.properties` falls back to the debug key.

```sh
flutter build appbundle   # for Google Play (Play sends each phone only what it needs)

# Small APK for direct download (64-bit ARM, nearly every current phone):
flutter build apk --release --split-per-abi --target-platform android-arm64
# -> build/app/outputs/flutter-apk/app-arm64-v8a-release.apk
```
