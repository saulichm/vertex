import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../design/haptics.dart';
import '../design/region.dart';
import '../design/text_scale.dart';
import '../design/theme.dart';
import '../design/tokens.dart';
import '../features/settings/appearance_choice.dart';
import '../keypad/hardware_keyboard.dart';
import '../keypad/mounted_keypads.dart';
import '../l10n/src/app_localizations.dart';
import '../math_render/math_view.dart';
import '../state/persistence.dart';
import '../state/review_prompt.dart';
import '../state/settings.dart';
import 'app_shell.dart';

/// Root widget of the Vertex app (runs in exactly one ProviderScope).
class VertexApp extends ConsumerStatefulWidget {
  /// Creates the app. [locale]/[builder] are meant for tests only.
  const VertexApp({super.key, this.locale, this.builder});

  /// Overrides the locale (tests).
  final Locale? locale;

  /// MaterialApp builder (tests, e.g. TextScaler).
  final Widget Function(BuildContext context, Widget? child)? builder;

  @override
  ConsumerState<VertexApp> createState() => _VertexAppState();
}

/// Limits the system text size to [VxTokens.maxTextScale]. The key size
/// is fixed; larger text would otherwise take its space. The system
/// value stays available to text pages ([VxScalableText]).
class _TextScaleLimit extends StatelessWidget {
  const _TextScaleLimit({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => VxSystemTextScale(
    scaler: MediaQuery.textScalerOf(context),
    child: MediaQuery.withClampedTextScaling(
      maxScaleFactor: VxTokens.maxTextScale,
      child: child,
    ),
  );
}

/// Hands the number settings to every painted formula: value chips are
/// formatted like results ([MathNumberFormat]).
class _NumberFormat extends ConsumerWidget {
  const _NumberFormat({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) => MathNumberFormat(
    // Chips stay decimal whatever the display base (concept 10.5).
    format: displayFormat(
      ref.watch(numberSettingsProvider),
      regionLocaleOf(context),
      radix: 10,
    ),
    child: child,
  );
}

class _VertexAppState extends ConsumerState<VertexApp>
    with WidgetsBindingObserver {
  /// Lets the hardware keyboard handler (above the navigator) see routes.
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // The stored setting applies from the first key press on.
    VxHaptics.enabled = ref.read(settingsProvider).haptics;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Save pending writes immediately (concept 10.10).
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      ref.read(storeProvider).flush();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = ref.watch(settingsProvider.select((s) => s.theme));
    // The first launch asks for the appearance before the app opens.
    final chosen = ref.watch(
      settingsProvider.select((s) => s.appearanceChosen),
    );
    ref.listen<bool>(
      settingsProvider.select((s) => s.haptics),
      (_, enabled) => VxHaptics.enabled = enabled,
    );
    // Keeps the rating request running (App Store build only).
    ref.watch(reviewPromptProvider);
    return MaterialApp(
      navigatorKey: _navigatorKey,
      // The iOS simulator can only run debug builds, and that is where
      // the store screenshots come from.
      debugShowCheckedModeBanner: false,
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
      theme: buildVxTheme(Brightness.light),
      darkTheme: buildVxTheme(Brightness.dark),
      themeMode: switch (theme) {
        ThemePreference.system => ThemeMode.system,
        ThemePreference.light => ThemeMode.light,
        ThemePreference.dark => ThemeMode.dark,
      },
      locale: widget.locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      // The limit sits below the test builder so that it also limits the
      // text size set there.
      builder: (context, child) {
        final limited = _TextScaleLimit(
          child: HardwareKeyboardHandler(
            navigatorKey: _navigatorKey,
            enabled: chosen,
            child: KeypadSnackbarInset(child: _NumberFormat(child: child!)),
          ),
        );
        return widget.builder?.call(context, limited) ?? limited;
      },
      home: Builder(
        builder: (context) {
          final dark = Theme.of(context).brightness == Brightness.dark;
          final style =
              (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
                  .copyWith(
                    statusBarColor: Colors.transparent,
                    systemNavigationBarColor: Colors.transparent,
                  );
          return AnnotatedRegion<SystemUiOverlayStyle>(
            value: style,
            child: chosen ? const AppShell() : const AppearanceChoice(),
          );
        },
      ),
    );
  }
}
