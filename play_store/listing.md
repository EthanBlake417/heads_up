# Google Play listing: Guess It

Everything Play Console asks for, ready to paste.

## Store listing

**App name** (30 max): `Guess It`

**Short description** (80 max):

```
Hold the phone to your forehead, hear the clues, tilt to guess. Party game!
```

**Full description:**

```
Guess It is the party game where everyone gives the clues and you do the guessing.

Hold your phone up to your forehead so the word faces your friends. They shout clues, act it out or hum a tune, and you try to work out what's on the screen before the timer runs out.

• Tilt the phone down when you get it right
• Tilt it up to pass and get a new word
• See how many you got at the end of the round, then hand the phone to the next player

FEATURES
• Lots of ready-to-play decks, with more you can download for free
• Make your own decks: type a topic and let the AI come up with the words, or add your own: inside jokes, family names, anything
• Share your best decks so everyone can play them (every shared deck is reviewed first)
• Words you've already played don't repeat, so every round feels fresh
• Sound effects, vibration and a countdown to keep the energy up
• Works without a motion sensor too: just tap the left or right side of the screen
• No ads, no accounts

Great for parties, road trips, family game night, classrooms and holidays.
```

**App category:** Games → Word
**Tags:** Party, Word, Casual
**Contact email:** required by Play and shown publicly on the listing. Use one you're happy to publish.
**Privacy policy URL:** https://ethanblake-computerscientist.com/guess_it_privacy.html
**Website (optional):** https://ethanblake-computerscientist.com/projects.html

## Graphics

| Asset | File | Status |
| --- | --- | --- |
| App icon, 512×512 | `play_store/icon-512.png` | Ready |
| Feature graphic, 1024×500 | `play_store/feature-graphic.png` | Ready |
| Phone screenshots, 2–8 | — | Take on a phone: home screen, a word mid-round, the results screen, the deck editor |

## App content (Policy → App content)

- **Ads:** No, the app doesn't contain ads.
- **App access:** All functionality is available without special access. (The admin sign-in is for the developer only, so reviewers don't need it.)
- **Target audience:** 13 and over is the simplest choice. Including under-13s puts the app under Google's Families policy, which has extra requirements and review.
- **Content rating (IARC questionnaire):** Category "Game". Answer No to violence, sexual content, language, controlled substances and gambling. For user interaction / user-generated content: players can't message each other, but shared decks can be published for everyone after the developer reviews them, so answer that users can share content, and that it is moderated. That should still give Everyone / PEGI 3 or close to it.
- **Data safety:**
  - Does your app collect or share any of the required user data types? **Yes**
  - Is all of the user data collected by your app encrypted in transit? **Yes**
  - Do you provide a way for users to request that their data is deleted? **Yes** (through the contact link in the privacy policy)
  - Data type: **App activity → Other user-generated content**
    - Collected: Yes. Shared: No (Firebase/Google is a service provider, which doesn't count as sharing).
    - Processed ephemerally: No (shared decks are stored until reviewed).
    - Required or optional: **Optional** (only when the player taps Share or Generate words).
    - Purpose: **App functionality**.
  - (What that covers: decks a player chooses to share, and the deck name/description sent to Gemini when they tap Generate words. Nothing is linked to an identity. Custom decks, played words and settings otherwise stay on the device.)
- **Government app / financial features / health:** No.

## Releasing

1. Build: `flutter build appbundle` → `build/app/outputs/bundle/release/app-release.aab`
2. Upload it under Testing → Closed testing (personal accounts created after November 2023 need 12+ testers for 14 days before production), or straight to Production if your account allows it.
3. Enrol in **Play App Signing** when asked (the default). Google keeps the final signing key; your `upload-keystore.jks` is the upload key.
4. For every update, raise `version:` in `pubspec.yaml` (for example `1.0.0+1` → `1.0.1+2`). The number after `+` must go up each time.
