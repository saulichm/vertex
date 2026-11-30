<p align="center">
  <img src="assets/icon/app_icon.png" width="96" alt="">
</p>

<h1 align="center">Vertex</h1>

<p align="center">
  A scientific and graphing calculator for iOS and Android.<br>
  Clear design, no ads, no tracking, free and open source.
</p>

<p align="center">
  <img src="docs/screenshots/calculator.png" width="23%" alt="A square root, typed and shown as on paper">
  <img src="docs/screenshots/function.png" width="23%" alt="A function of x with a graph preview">
  <img src="docs/screenshots/graph.png" width="23%" alt="Two graphs and their intersection">
  <img src="docs/screenshots/calculator-dark.png" width="23%" alt="Fractions in dark mode">
</p>

## Why Vertex

- **Clear design.** What you type looks like it does on paper: fractions,
  roots and exponents appear as you write them. One tap turns an expression
  into a value, a graph or a table of values.
- **Everything you need.** Scientific functions, exact fractions, number
  systems, your own variables and functions, graphs with roots, extrema and
  intersections, and tables of values.
- **No ads, no tracking.** No account and no network access. Vertex works
  offline and never sends your calculations anywhere.
- **Free.** No price, no in-app purchases, no subscription.
- **Open source.** Everything is in this repository under the MIT license.

## Get Vertex

- **Android** (8.0 or later): download the APK from the
  [latest release](https://github.com/saulichm/vertex/releases/latest).
  Google Play follows.
- **iOS** (16 or later): get it from the
  [App Store](https://apps.apple.com/app/vertex-calc/id6834937009).

You can also build the app from source.

## Build from source

You need the [Flutter SDK](https://docs.flutter.dev/get-started/install).

```sh
git clone https://github.com/saulichm/vertex.git
cd vertex
flutter pub get
flutter run
```

The app is in `lib/`, the math engine is a separate pure Dart package in
`packages/vertex_math/`. Run the tests with `flutter test` in the root and
`dart test` in the package. The golden images were rendered on Linux, so the
golden tests can fail on other systems.

More in [`docs/`](docs): the [concept](docs/vertex-concept.md) describes how
the app is meant to work, [releasing](docs/releasing.md) how the store builds
are made.

## Feedback

Found a bug or missing a function? Open an
[issue](https://github.com/saulichm/vertex/issues). More under
[help and contact](SUPPORT.md); what the app stores is in the
[privacy text](PRIVACY.md).

## License

[MIT](LICENSE) © 2026 Maximilian Saulich. The Inter font is under the
[SIL Open Font License](assets/fonts/LICENSE.txt).
