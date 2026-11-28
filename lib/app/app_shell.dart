import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vertex_math/vertex_math.dart';

import '../design/breakpoints.dart';
import '../design/colors.dart';
import '../design/haptics.dart';
import '../design/motion.dart';
import '../design/tokens.dart';
import '../design/typography.dart';
import '../design/widgets/vx_icons.dart';
import '../design/widgets/vx_segmented.dart';
import '../design/widgets/vx_snackbar.dart';
import '../features/calculator/calculator_page.dart';
import '../features/graph/graph_page.dart';
import '../features/library/library_sheet.dart';
import '../features/settings/settings_page.dart';
import '../l10n/src/app_localizations.dart';
import '../state/areas.dart';
import '../state/graph.dart';
import '../state/persistence.dart';
import '../state/settings.dart';

/// App shell: top bar with segmented control and both primary areas.
///
/// Both areas stay in memory; switching runs as a crossfade with a
/// 12 dp slide (concept 4.3).
class AppShell extends ConsumerStatefulWidget {
  /// Creates the app shell.
  const AppShell({super.key});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell>
    with SingleTickerProviderStateMixin {
  int? _exitingTab;
  late final AnimationController _switch;

  // Both pages carry a global key: the tab transition and the switch
  // between the phone and the two-column layout move them to other
  // parents, and only a global key keeps their state (history open,
  // keypad collapsed, scroll position, canvas) across such a move.
  final List<Widget> _pages = [
    KeyedSubtree(
      key: GlobalKey(debugLabel: 'calculatorPage'),
      child: const CalculatorPage(),
    ),
    KeyedSubtree(
      key: GlobalKey(debugLabel: 'graphPage'),
      child: const GraphPage(),
    ),
  ];

  @override
  void initState() {
    super.initState();
    _switch = AnimationController(vsync: this, duration: VxMotion.tabSwitch)
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed) {
          setState(() => _exitingTab = null);
        }
      });
    // Say once what went wrong while loading the stored data.
    final problem = ref.read(storageProblemProvider);
    if (problem != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final l10n = AppLocalizations.of(context);
        VxSnackbar.show(
          context,
          text: switch (problem) {
            StorageProblem.notKept => l10n.storageProblemNotice,
            StorageProblem.incomplete => l10n.storageIncompleteNotice,
          },
        );
      });
    }
  }

  @override
  void dispose() {
    _switch.dispose();
    super.dispose();
  }

  void _selectTab(int index) {
    ref.read(activeAreaProvider.notifier).show(AppArea.values[index]);
  }

  /// Library sidebar open (expanded only, concept 5.7).
  bool _libraryOpen = false;

  void _toggleLibrary() {
    if (useExpandedLayout(context)) {
      setState(() => _libraryOpen = !_libraryOpen);
    } else {
      showLibrary(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tab = ref.watch(activeAreaProvider).index;
    // A write that fails while the app runs (full storage): say so when
    // it starts, not for every further attempt.
    ref.listen<bool>(storageWriteFailingProvider, (_, failing) {
      if (failing) {
        VxSnackbar.show(context, text: l10n.storageWriteFailedNotice);
      }
    });
    ref.listen<AppArea>(activeAreaProvider, (previous, next) {
      if (previous == next) return;
      setState(() => _exitingTab = previous?.index);
      _switch.forward(from: 0);
    });
    final editingGraph = ref.watch(
      graphEditProvider.select((e) => e.name != null),
    );
    final expanded = useExpandedLayout(context);
    // Android back: first close graph editing or the library sidebar,
    // then switch from graph to calculator; only after that does back
    // leave the app.
    final sidebarOpen = expanded && _libraryOpen;
    return PopScope(
      canPop: !editingGraph && !sidebarOpen && (expanded || tab == 0),
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (ref.read(graphEditProvider).name != null) {
          ref.read(graphEditProvider.notifier).stop();
        } else if (sidebarOpen) {
          _toggleLibrary();
        } else if (!expanded && tab != 0) {
          _selectTab(0);
        }
      },
      child: expanded ? _expanded(context) : _portrait(context, l10n, tab),
    );
  }

  /// Portrait/landscape without expanded: top bar with segment.
  Widget _portrait(BuildContext context, AppLocalizations l10n, int tab) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            _TopBar(tab: tab, onTab: _selectTab, onLibrary: _toggleLibrary),
            Expanded(
              child: _TabTransition(
                animation: _switch,
                active: tab,
                exiting: _exitingTab,
                pages: _pages,
                labels: [l10n.tabCalculator, l10n.tabGraph],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Two columns (concept 5.7): calculator on the left (420–480 dp),
  /// graph permanently on the right. No segmented control; the library
  /// opens as a sidebar over the graph.
  Widget _expanded(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final calcWidth = width.clamp(
      VxTokens.expandedCalcMin,
      VxTokens.expandedCalcMax,
    );
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            _TopBar(
              tab: 0,
              onTab: (_) {},
              onLibrary: _toggleLibrary,
              showTabs: false,
            ),
            Expanded(
              child: Row(
                children: [
                  SizedBox(width: calcWidth, child: _pages[0]),
                  Container(width: 1, color: VxColors.of(context).hairline),
                  Expanded(
                    child: Stack(
                      children: [
                        Positioned.fill(child: _pages[1]),
                        if (_libraryOpen)
                          Positioned(
                            top: 0,
                            bottom: 0,
                            right: 0,
                            width: VxTokens.graphSidebarWidth,
                            child: Container(
                              key: const ValueKey('librarySidebar'),
                              decoration: BoxDecoration(
                                color: VxColors.of(context).surface1,
                                border: Border(
                                  left: BorderSide(
                                    color: VxColors.of(context).hairline,
                                  ),
                                ),
                              ),
                              child: LibrarySheet(onClose: _toggleLibrary),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Top bar (52 dp): angle mode chip, segment, library (concept 4.3).
///
/// The expanded layout has no segment (concept 5.7).
class _TopBar extends ConsumerWidget {
  const _TopBar({
    required this.tab,
    required this.onTab,
    required this.onLibrary,
    this.showTabs = true,
  });

  final int tab;
  final ValueChanged<int> onTab;
  final VoidCallback onLibrary;
  final bool showTabs;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = VxColors.of(context);
    final l10n = AppLocalizations.of(context);
    final isDeg =
        ref.watch(settingsProvider.select((s) => s.angleMode)) == AngleMode.deg;
    final base = ref.watch(settingsProvider.select((s) => s.displayBase));
    return SizedBox(
      height: VxTokens.topBarHeight,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: VxTokens.space16),
        child: Row(
          children: [
            SizedBox(
              // Both mode chips also fit next to the two shortcuts.
              width: base == 10 ? 64 : 108,
              // Large system text: shrink both chips together.
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _AngleChip(
                      isDeg: isDeg,
                      onTap: () =>
                          ref.read(settingsProvider.notifier).toggleAngleMode(),
                    ),
                    if (base != 10) ...[
                      const SizedBox(width: VxTokens.space4),
                      _BaseChip(
                        base: base,
                        onTap: () => ref
                            .read(settingsProvider.notifier)
                            .setDisplayBase(10),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            Expanded(
              child: showTabs
                  ? Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          maxWidth: VxTokens.segmentWidth + 60,
                        ),
                        child: VxSegmented(
                          horizontalPadding: VxTokens.space8,
                          labels: [l10n.tabCalculator, l10n.tabGraph],
                          index: tab,
                          onChanged: onTab,
                        ),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Semantics(
                  button: true,
                  label: l10n.library,
                  excludeSemantics: true,
                  onTap: onLibrary,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onLibrary,
                    child: SizedBox(
                      width: 44,
                      height: 44,
                      child: Center(
                        child: Text(
                          'ƒ',
                          style: VxType.title.copyWith(color: colors.text1),
                        ),
                      ),
                    ),
                  ),
                ),
                Semantics(
                  button: true,
                  label: l10n.settingsTitle,
                  child: GestureDetector(
                    key: const ValueKey('topBar:settings'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      VxHaptics.play(VxHaptic.light);
                      showSettings(context);
                    },
                    child: SizedBox(
                      width: 44,
                      height: 44,
                      child: Center(
                        child: VxIcon(VxIconKind.gear, color: colors.text1),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Angle mode chip: tap toggles DEG/RAD (concept 4.3).
class _AngleChip extends StatelessWidget {
  const _AngleChip({required this.isDeg, required this.onTap});

  final bool isDeg;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = VxColors.of(context);
    final l10n = AppLocalizations.of(context);
    void activate() {
      VxHaptics.play(VxHaptic.light);
      onTap();
    }

    return Semantics(
      button: true,
      label: isDeg ? l10n.angleDeg : l10n.angleRad,
      // The visible text would repeat the label.
      excludeSemantics: true,
      onTap: activate,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: activate,
        // Tap area 44 dp, the chip itself stays 32 dp high.
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: VxTokens.space12,
                vertical: VxTokens.space8,
              ),
              decoration: BoxDecoration(
                color: colors.surface2,
                borderRadius: BorderRadius.circular(VxTokens.radiusChip),
              ),
              child: Text(
                isDeg ? l10n.angleDeg : l10n.angleRad,
                style: VxType.label.copyWith(color: colors.text1),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Number system chip (`HEX`/`OCT`/`BIN`): only visible outside DEC, so
/// every page shows that the calculation is not decimal. Tap switches
/// back to decimal.
class _BaseChip extends StatelessWidget {
  const _BaseChip({required this.base, required this.onTap});

  final int base;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = VxColors.of(context);
    final l10n = AppLocalizations.of(context);
    final (short, name) = switch (base) {
      16 => ('HEX', l10n.speechBase16),
      8 => ('OCT', l10n.speechBase8),
      _ => ('BIN', l10n.speechBase2),
    };
    return Semantics(
      button: true,
      label: name,
      hint: l10n.baseChipHint,
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        key: const ValueKey('baseChip'),
        behavior: HitTestBehavior.opaque,
        onTap: () {
          VxHaptics.play(VxHaptic.light);
          onTap();
        },
        // Tap area 44 dp, the chip itself stays 32 dp high.
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: VxTokens.space8,
                vertical: VxTokens.space8,
              ),
              decoration: BoxDecoration(
                color: colors.signal,
                borderRadius: BorderRadius.circular(VxTokens.radiusChip),
              ),
              child: Text(
                short,
                style: VxType.label.copyWith(
                  color: colors.bg,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Area switch: the incoming page fades in with a slide, the outgoing
/// one fades out. Both pages stay mounted (IndexedStack behavior).
class _TabTransition extends StatelessWidget {
  const _TabTransition({
    required this.animation,
    required this.active,
    required this.exiting,
    required this.pages,
    required this.labels,
  });

  final Animation<double> animation;
  final int active;
  final int? exiting;
  final List<Widget> pages;
  final List<String> labels;

  @override
  Widget build(BuildContext context) {
    final reduced = VxMotion.reducedMotion(context);
    final width = MediaQuery.sizeOf(context).width;
    final direction = exiting == null || active > exiting! ? 1.0 : -1.0;
    final slideFraction = reduced ? 0.0 : VxMotion.tabSlide / width;
    return Stack(
      children: [
        for (var i = 0; i < pages.length; i++)
          if (i == active)
            // Stable key (without `exiting`): the end of the animation does
            // not rebuild and keeps the page state (canvas, sheet detent).
            _EnteringPage(
              key: ValueKey('enter-$active'),
              animation: animation,
              slideFraction: exiting == null ? 0 : slideFraction * direction,
              semanticLabel: labels[i],
              child: pages[i],
            )
          else if (i == exiting)
            FadeTransition(
              opacity: Tween<double>(begin: 1, end: 0).animate(animation),
              child: IgnorePointer(
                child: KeyedSubtree(key: ValueKey('page-$i'), child: pages[i]),
              ),
            )
          else
            Offstage(
              child: KeyedSubtree(key: ValueKey('page-$i'), child: pages[i]),
            ),
      ],
    );
  }
}

class _EnteringPage extends StatelessWidget {
  const _EnteringPage({
    super.key,
    required this.animation,
    required this.slideFraction,
    required this.semanticLabel,
    required this.child,
  });

  final Animation<double> animation;
  final double slideFraction;
  final String semanticLabel;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    // Without a running switch (first build): show directly.
    if (animation.status == AnimationStatus.dismissed && animation.value == 0) {
      return Semantics(
        container: true,
        label: semanticLabel,
        child: KeyedSubtree(key: const ValueKey('page-active'), child: child),
      );
    }
    return Semantics(
      container: true,
      label: semanticLabel,
      child: FadeTransition(
        opacity: animation,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: Offset(slideFraction, 0),
            end: Offset.zero,
          ).animate(CurvedAnimation(parent: animation, curve: VxMotion.move)),
          child: KeyedSubtree(key: const ValueKey('page-active'), child: child),
        ),
      ),
    );
  }
}
