import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/design/widgets/vx_dialog.dart';
import 'package:vertex/design/widgets/vx_icons.dart';
import 'package:vertex/design/widgets/vx_popover.dart';
import 'package:vertex/design/widgets/vx_sheet.dart';
import 'package:vertex/design/widgets/vx_snackbar.dart';

import '../test_harness.dart';

void main() {
  group('VxSnackbar', () {
    testWidgets('shows text and action, tap triggers', (tester) async {
      var pressed = false;
      await pumpVx(
        tester,
        Builder(
          builder: (context) => TextButton(
            onPressed: () => VxSnackbar.show(
              context,
              text: 'Gespeichert',
              actionLabel: 'Undo',
              onAction: () => pressed = true,
            ),
            child: const Text('zeigen'),
          ),
        ),
      );
      await tester.tap(find.text('zeigen'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Gespeichert'), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await tester.pump();
      expect(pressed, isTrue);
      expect(find.text('Gespeichert'), findsNothing);
    });

    testWidgets('a new message displaces the old one', (tester) async {
      await pumpVx(
        tester,
        Builder(
          builder: (context) => TextButton(
            onPressed: () {
              VxSnackbar.show(context, text: 'eins');
              VxSnackbar.show(context, text: 'zwei');
            },
            child: const Text('zeigen'),
          ),
        ),
      );
      await tester.tap(find.text('zeigen'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('eins'), findsNothing);
      expect(find.text('zwei'), findsOneWidget);
      expect(VxSnackbar.isShowing, isTrue);
      // Ends with the message on screen, see the next test.
    });

    testWidgets('a message does not outlive the widget tree', (tester) async {
      // The test before left its message open; its tree is gone.
      expect(VxSnackbar.isShowing, isFalse);
      await pumpVx(
        tester,
        Builder(
          builder: (context) => TextButton(
            onPressed: () => VxSnackbar.show(context, text: 'neu'),
            child: const Text('zeigen'),
          ),
        ),
      );
      expect(find.text('zwei'), findsNothing);
      await tester.tap(find.text('zeigen'));
      await tester.pump();
      expect(find.text('neu'), findsOneWidget);
      expect(VxSnackbar.isShowing, isTrue);
      // A new tree: the message of the old one is gone without `hide`.
      await tester.pumpWidget(const SizedBox());
      expect(VxSnackbar.isShowing, isFalse);
    });

    testWidgets('hides automatically after 4 s', (tester) async {
      await pumpVx(
        tester,
        Builder(
          builder: (context) => TextButton(
            onPressed: () => VxSnackbar.show(context, text: 'kurz'),
            child: const Text('zeigen'),
          ),
        ),
      );
      await tester.tap(find.text('zeigen'));
      await tester.pump();
      expect(find.text('kurz'), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
      await tester.pump();
      expect(find.text('kurz'), findsNothing);
    });
  });

  group('VxSheet', () {
    testWidgets('shows content, pop returns the result', (tester) async {
      var result = '';
      await pumpVx(
        tester,
        Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result =
                  await VxSheet.show<String>(
                    context: context,
                    builder: (context) => TextButton(
                      onPressed: () => Navigator.of(context).pop('ok'),
                      child: const Text('Content'),
                    ),
                  ) ??
                  '';
            },
            child: const Text('open'),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('Content'), findsOneWidget);
      await tester.tap(find.text('Content'));
      await tester.pumpAndSettle();
      expect(result, 'ok');
      expect(find.text('Content'), findsNothing);
    });

    testWidgets('barrier tap closes', (tester) async {
      await pumpVx(
        tester,
        Builder(
          builder: (context) => TextButton(
            onPressed: () => VxSheet.show(
              context: context,
              builder: (context) => const Text('Content'),
            ),
            child: const Text('open'),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(400, 40));
      await tester.pumpAndSettle();
      expect(find.text('Content'), findsNothing);
    });
  });

  group('VxPopover', () {
    testWidgets('shows content at the anchor', (tester) async {
      await pumpVx(
        tester,
        Builder(
          builder: (context) => TextButton(
            onPressed: () => VxPopover.show(
              context: context,
              anchor: const Rect.fromLTWH(100, 400, 60, 40),
              builder: (context) => const Text('Menu'),
            ),
            child: const Text('open'),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('Menu'), findsOneWidget);
      // Close by tapping outside.
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(find.text('Menu'), findsNothing);
    });
  });

  group('VxDialog', () {
    testWidgets('cancel returns false', (tester) async {
      var result = true;
      await pumpVx(
        tester,
        Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await VxDialog.confirm(
                context: context,
                title: 'Title',
                message: 'Message',
                cancelLabel: 'Cancel',
                confirmLabel: 'OK',
              );
            },
            child: const Text('open'),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(result, isFalse);
    });

    testWidgets('confirm returns true', (tester) async {
      var result = false;
      await pumpVx(
        tester,
        Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await VxDialog.confirm(
                context: context,
                title: 'Title',
                message: 'Message',
                cancelLabel: 'Cancel',
                confirmLabel: 'OK',
              );
            },
            child: const Text('open'),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(result, isTrue);
    });
  });

  group('VxIcon', () {
    testWidgets('all icons render', (tester) async {
      await pumpVx(
        tester,
        Column(children: [for (final kind in VxIconKind.values) VxIcon(kind)]),
      );
      for (final kind in VxIconKind.values) {
        expect(find.byKey(ValueKey('icon:${kind.name}')), findsOneWidget);
      }
    });
  });
}
