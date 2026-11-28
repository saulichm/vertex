# Releasing

How the store builds of Vertex are made. Nothing here is needed to build and
run the app yourself; for that see the [README](../README.md).

## Android

Release builds need a real key. Create a keystore and a file
`key.properties`. The build reads it from `android/key.properties` or, so
that the passwords need not sit inside the checkout, from
`secrets/key.properties` in a folder next to the repository. Do not commit
either file; inside the repository both are listed in `android/.gitignore`.
Keep the keystore safe:

```properties
storeFile=/path/to/upload-keystore.jks
storePassword=…
keyAlias=upload
keyPassword=…
```

Relative `storeFile` paths are resolved from `android/app`. Then:

```sh
flutter build apk --release        # APK
flutter build appbundle --release  # AAB for the Play Store
```

The AAB build needs the Android SDK `cmdline-tools`; `flutter doctor` shows
whether they are missing.

Without a `key.properties` both builds stop with an error message. To
try a release APK on your own device you can allow the debug key explicitly.
Never publish such an APK, because it cannot be updated to the store version:

```sh
ORG_GRADLE_PROJECT_allowDebugSigning=true flutter build apk --release
```

The same applies to `flutter run --release`. A release AAB always needs the
real key, since the Play Store rejects the debug key.
`scripts/install_android.sh` allows the debug key itself when there is no
`key.properties`.

## iOS with Codemagic

The iOS builds run on [Codemagic](https://codemagic.io), so no Mac is needed.
[`codemagic.yaml`](../codemagic.yaml) contains three workflows that are
started manually:

| Workflow | Purpose | Signing |
|---|---|---|
| `ios-screenshots` | start-up test and store screenshots in the simulator | none |
| `ios-adhoc` | signed IPA for registered test devices | ad hoc |
| `ios-appstore` | upload to App Store Connect | App Store |

All of them use the same Flutter version as the GitHub CI and the Swift
Package Manager setup of the project. The two signed workflows run `analyze`
and the tests first and stop if they fail. They leave out the golden image
comparison: the images were rendered on Linux, and macOS draws text slightly
differently.

### Simulator test and screenshots (`ios-screenshots`)

The workflow starts the app in the iOS simulator on a 6.9-inch iPhone and a
13-inch iPad. It first runs
[`integration_test/persistence_test.dart`](../integration_test/persistence_test.dart),
which starts the app through its real `main()` and checks that a calculation
is still there after a restart. Then it drives the app with
[`integration_test/store_screenshots_test.dart`](../integration_test/store_screenshots_test.dart)
and stores the screenshots as build artifacts
(`build/screenshots/<device>/en/`) in the sizes App Store Connect requires.
If a step of the walkthrough fails, the build fails.

Both tests also run locally on an Android device or emulator:

```sh
flutter test integration_test/persistence_test.dart -d <device>
flutter drive --driver=test_driver/integration_test.dart \
  --target=integration_test/store_screenshots_test.dart -d <device>
```

### Test devices (`ios-adhoc`)

1. Connect the repository to Codemagic. An Apple Developer Program
   membership is required.
2. In Codemagic, under **Team settings → codemagic.yaml settings → Code
   signing identities**, store an **Apple Distribution** certificate with its
   private key (`.p12`) and a matching **ad hoc** provisioning profile for
   `de.saulich.vertex`. The profile must contain the UDIDs of the target
   devices. Credentials and signing files stay in Codemagic.
3. Open **Start new build**, select the branch and the workflow `ios-adhoc`.
   The signed `.ipa` and the `.xcarchive` are then available as build
   artifacts. The IPA can be installed on the devices listed in the profile.

### App Store (`ios-appstore`)

1. In App Store Connect, create the app entry for `de.saulich.vertex` and an
   API key with the role **App Manager**.
2. In Codemagic, under **Team settings → Team integrations → Developer
   Portal**, store the key under the name `Codemagic`. A different name must
   also be set under `integrations` in `codemagic.yaml`.
3. Under **Code signing identities**, store an **Apple Distribution**
   certificate and an **App Store** provisioning profile for
   `de.saulich.vertex`.
4. Start `ios-appstore`. The build is only uploaded. You start TestFlight
   review and submission yourself in App Store Connect.

### Version and build number

The version number comes from `pubspec.yaml`. The build number is taken from
Codemagic's project-wide `PROJECT_BUILD_NUMBER` and increases with every
build. For a different bundle ID, change `ios/Runner.xcodeproj/project.pbxproj`
and both `ios_signing.bundle_identifier` entries in `codemagic.yaml`.

Details: [Codemagic: iOS code signing with YAML](https://docs.codemagic.io/yaml-code-signing/signing-ios/).

## Website

The folder [`site/`](../site) contains the home page, the privacy page and
the support page. The workflow
[`pages.yaml`](../.github/workflows/pages.yaml) publishes it to GitHub Pages
(enable it once under **Settings → Pages → Source: GitHub Actions**). The
stores require these addresses:

- Privacy: <https://saulichm.github.io/vertex/privacy.html>
- Support: <https://saulichm.github.io/vertex/support.html>

The privacy page must match the page in the app; `test/site/site_test.dart`
checks that.

The store texts and the checklists for both stores are in
[`store-listing.md`](store-listing.md).
