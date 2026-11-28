# Discoverability and store texts

Vertex should be found under the word "calculator". There are three separate
searches, each with its own rules. The app is English only, so the UI, the
launcher name and the store entry are English.

## Search on the device

| Platform | Mechanism | File |
|---|---|---|
| Android | The app name contains the word "Calculator". Launchers only search this name. | `android/app/src/main/res/values/strings.xml` |
| iOS | Spotlight entry with English keywords ("Calculator" and similar). The name on the home screen stays "Vertex". | `ios/Runner/AppDelegate.swift` |

Android has no interface for additional search terms. In a test with the Pixel
Launcher (Android 17):

- Matches only occur at the start of a word: "calc" finds "Calculator",
  "ulator" does not.
- Long names are cut off on one line, for example to "Vertex Calc…".
- The text of an app shortcut was not found although the shortcut was
  registered.

## Search in the Play Store and the App Store

The stores only evaluate the entries in Play Console and App Store Connect,
not the app name on the device.

Limits: name and title 30 characters each, App Store subtitle 30, App Store
keywords 100 (no spaces, do not repeat words from the name or subtitle), Play
short description 80, description 4000.

Do not include third-party brands such as Casio or TI in texts and keywords.
Both stores prohibit that, as well as plain keyword lists in the description.

The name must be unique in the App Store. "Vertex" alone is probably taken,
so the name also contains the word "Calculator".

A further store language is only worthwhile once the app itself is
translated.

| Field | Value | Characters |
|---|---|---|
| Name (both stores) | Vertex: Calculator | 18 of 30 |
| App Store subtitle | Scientific calculator | 21 of 30 |

**App Store keywords**

```text
graphing,fractions,function,plot,math,algebra,trigonometry,school,table,hex,graph,engineering,sin
```

**Play short description**

```text
Scientific and graphing calculator with fractions and functions. Free, no ads.
```

**Description**

The stores keep every line break, so each paragraph and each bullet is one
line. Paste the block unchanged.

```text
Vertex is a scientific and graphing calculator without the usual trade-offs. Clear design, the functions you actually need, no ads, no cost and open source.

CLEAR DESIGN
What you type looks like it does on paper: fractions, roots and exponents appear as you write them. One tap turns an expression into a value, a graph or a table of values. Light and dark mode, on phones and tablets.

EVERYTHING YOU NEED
Scientific functions, exact fractions, number systems, your own variables and functions, graphs with roots, extrema and intersections, and tables of values. Made for school, university and engineering.

NO ADS, NO TRACKING
No ads, no account, no tracking. Vertex works offline and never sends your calculations anywhere.

FREE
No price, no in-app purchases, no subscription. Every function is included from the start.

OPEN SOURCE
The source code is public under the MIT license, so anyone can check what the app does: github.com/saulichm/vertex
```

## Answers in the store forms

These answers apply to the current state of the app and must be checked again
when it changes:

- **Data safety and app privacy:** no data is collected or shared.
- **Permissions:** the release build only requests `VIBRATE`, no internet.
- **Ads:** none. **Price:** free, no in-app purchases.
- **Encryption (iOS):** none of its own, export answer "no".
- **Category:** Tools (Play) and Utilities or Education (App Store).

The description says that the source code is public and names the
repository. Make the repository public before the app is released;
until then that statement is not true.

## App Store Connect checklist

Order for the first submission. Whatever lives in the repository is done; the
rest needs your Apple account.

**Before**

1. Push the repository and make it public, enable GitHub Pages (Settings →
   Pages → Source: GitHub Actions). Check that both addresses load:
   - Privacy: `https://saulichm.github.io/vertex/privacy.html`
   - Support: `https://saulichm.github.io/vertex/support.html`
2. Start `ios-screenshots` in Codemagic. Look at the screenshots from the
   artifacts before you upload them.
3. `ios-adhoc` or TestFlight: check on a real iPhone what the simulator does
   not show: haptics, Spotlight hit (search for "calculator"), launch screen
   in light and dark, margins at the Dynamic Island and the home indicator,
   hardware keyboard on the iPad.

**App entry**

| Field | Value |
|---|---|
| Bundle ID | `de.saulich.vertex` |
| Name, subtitle, keywords, description | see above |
| Primary language | English (the only language) |
| Category | Utilities, secondary category Education |
| Price | free |
| Privacy policy URL | `https://saulichm.github.io/vertex/privacy.html` |
| Support URL | `https://saulichm.github.io/vertex/support.html` |
| Copyright | `2026 Maximilian Saulich` |
| Screenshots | iPhone 6.9 inch and iPad 13 inch from `ios-screenshots` |

**Questionnaires**

- **App privacy:** "Data not collected".
- **Age rating:** answer all questions with "No" or "None", which gives the
  lowest rating.
- **Export compliance:** not asked, `ITSAppUsesNonExemptEncryption` is set to
  `false` in the `Info.plist`.
- **Content rights:** no third-party content.
- **Digital Services Act (EU):** declare the trader status. Without revenue
  and without commercial intent "not a trader" usually applies; you have to
  assess that yourself.

**Notes for App Review**

No account and no sign-in needed. A short text helps the reviewers:

```text
Vertex is an offline scientific and graphing calculator. No account, no network access, no in-app purchases. To see the graph: type an expression with x (for example x² − 2) and tap "Graph" below the input.
```

**Submitting**

Start `ios-appstore` in Codemagic (it only uploads the build), assign the
build to the version in App Store Connect and submit it for review.

## Google Play checklist

For the release after the App Store. The points about Play rules are from
memory: **verify them against the current Play policy** in the Play Console
help before you rely on them.

**Before**

1. Create the upload keystore and `android/key.properties` (see
   [releasing.md](releasing.md)). Keep a backup of the keystore outside the
   repository and enrol in Play App Signing.
2. Raise the build number for every upload: the part after `+` in `version`
   in `pubspec.yaml` is the Android `versionCode`, and Play rejects a number
   it has already seen. iOS takes its build number from Codemagic instead.
3. Build with `flutter build appbundle --release` and check the app on a real
   device: launch screen in light and dark, back gesture, haptics.

**Play Console**

- **Closed test:** new personal developer accounts must run a closed test
  with a minimum number of testers over a minimum period before production
  access is granted (last known: 12 testers for 14 days). Plan this time.
- **Data safety form:** "No data collected" and "No data shared". Backups by
  the operating system are not collection by the developer.
- **Privacy policy:** `https://saulichm.github.io/vertex/privacy.html`.
- **App content:** no ads, content rating questionnaire, target audience,
  no special permissions (the release build only requests `VIBRATE`).
- **Target API level:** Play requires a recent target API for new apps. It
  follows the pinned Flutter version; check the requirement when uploading.
- **Store entry:** name, short description and description from above,
  category Tools, phone and tablet screenshots.

## Known limits of 1.0

- iPhone is portrait only, the iPad rotates freely.
- In very narrow windows (iPad Slide Over, 320 pt) the tab names of the
  keypad become small.
