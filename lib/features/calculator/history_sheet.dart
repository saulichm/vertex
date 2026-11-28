import 'package:flutter/material.dart';

import '../../design/colors.dart';
import '../../design/haptics.dart';
import '../../design/tokens.dart';
import '../../design/typography.dart';
import '../../design/widgets/vx_icons.dart';
import '../../design/widgets/vx_sheet.dart';
import '../../l10n/src/app_localizations.dart';
import 'history_stream.dart';

/// Opens the history as a sheet (concept 5.1).
///
/// The sheet shows every entry, newest first, including the
/// calculation that is on display behind it. It closes when an entry is loaded into the input
/// or sent to the graph: both happen behind the sheet.
Future<void> showHistorySheet(BuildContext context) => VxSheet.show(
  context: context,
  detent: 0.9,
  builder: (context) => const _HistorySheet(),
);

class _HistorySheet extends StatelessWidget {
  const _HistorySheet();

  @override
  Widget build(BuildContext context) {
    final colors = VxColors.of(context);
    final l10n = AppLocalizations.of(context);
    void close() => Navigator.of(context).pop();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: VxTokens.topBarHeight,
          child: Padding(
            padding: const EdgeInsets.only(
              left: VxTokens.space16,
              right: VxTokens.space8,
            ),
            child: Row(
              children: [
                Expanded(
                  // Names the route: announced when the sheet opens.
                  child: Semantics(
                    namesRoute: true,
                    header: true,
                    child: Text(
                      l10n.historyTitle,
                      style: VxType.title.copyWith(color: colors.text1),
                    ),
                  ),
                ),
                Semantics(
                  button: true,
                  label: l10n.libraryClose,
                  child: GestureDetector(
                    key: const ValueKey('history:close'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      VxHaptics.play(VxHaptic.light);
                      close();
                    },
                    child: SizedBox(
                      width: 44,
                      height: 44,
                      child: Center(
                        child: VxIcon(VxIconKind.x, color: colors.text2),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: HistoryStream(
            includeCurrent: true,
            newestFirst: true,
            onLeave: close,
          ),
        ),
      ],
    );
  }
}
