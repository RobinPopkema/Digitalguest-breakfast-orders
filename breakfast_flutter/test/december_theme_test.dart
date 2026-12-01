import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:breakfast_orders/ui/december_theme.dart';
import 'package:breakfast_orders/ui/expressive_theme.dart';

void main() {
  test(
    'Date accents change for Christmas and New Year but stop in January',
    () {
      expect(winterOccasion(DateTime(2026, 12, 23)), WinterOccasion.ordinary);
      expect(winterOccasion(DateTime(2026, 12, 24)), WinterOccasion.christmas);
      expect(winterOccasion(DateTime(2026, 12, 25)), WinterOccasion.christmas);
      expect(winterOccasion(DateTime(2026, 12, 26)), WinterOccasion.newYear);
      expect(winterOccasion(DateTime(2026, 12, 31)), WinterOccasion.newYear);
      expect(winterOccasion(DateTime(2027, 1, 1)), WinterOccasion.ordinary);
    },
  );
  test('Mouse response moves only nearby snow gently away from the cursor', () {
    expect(snowMouseOffset(const Offset(20, 0), null), Offset.zero);
    expect(snowMouseOffset(const Offset(120, 0), Offset.zero), Offset.zero);
    expect(snowMouseOffset(Offset.zero, Offset.zero), Offset.zero);
    final offset = snowMouseOffset(const Offset(20, 0), Offset.zero);
    expect(offset.dx, greaterThan(0));
    expect(offset.dy, 0);
    expect(offset.distance, lessThanOrEqualTo(18));
  });

  test(
    'Seasonal text and control colors retain readable contrast in both modes',
    () {
      for (final brightness in Brightness.values) {
        final colors = breakfastTheme(
          brightness: brightness,
          christmas: true,
        ).colorScheme;
        for (final pair in [
          [colors.onSurface, colors.surface],
          [colors.onSurfaceVariant, colors.surfaceContainerLowest],
          [colors.onPrimary, colors.primary],
          [colors.onPrimaryContainer, colors.primaryContainer],
        ]) {
          final luminances =
              pair.map((color) => color.computeLuminance()).toList()..sort();
          expect(
            (luminances.last + .05) / (luminances.first + .05),
            greaterThanOrEqualTo(4.5),
          );
        }
        expect(
          colors.primary,
          isNot(breakfastTheme(brightness: brightness).colorScheme.primary),
        );
      }
    },
  );

  test('Christmas decorations run throughout December only', () {
    expect(isDecember(DateTime(2026, 11, 30, 23, 59)), isFalse);
    expect(isDecember(DateTime(2026, 12, 1)), isTrue);
    expect(isDecember(DateTime(2026, 12, 31, 23, 59)), isTrue);
    expect(isDecember(DateTime(2027, 1, 1)), isFalse);
    expect(isDecember(DateTime(2027, 12, 1)), isTrue);
  });

  testWidgets(
    'Open app switches decorations at midnight without changing content',
    (tester) async {
      var now = DateTime(2026, 11, 30, 23, 59, 59);
      await tester.pumpWidget(
        MaterialApp(
          home: DecemberTheme(
            now: () => now,
            child: Builder(
              builder: (context) =>
                  Text(DecemberScope.active(context) ? 'Winter' : 'Regular'),
            ),
          ),
        ),
      );
      expect(find.text('Regular'), findsOneWidget);
      now = DateTime(2026, 12, 1);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Winter'), findsOneWidget);
      now = DateTime(2027, 1, 1);
      await tester.pump(const Duration(days: 1));
      expect(find.text('Regular'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Snow varies between panels but stays stable through rebuilds and sorting',
    (tester) async {
      Widget view(List<String> ids) => MaterialApp(
        home: DecemberScope(
          enabled: true,
          child: Column(
            children: [
              for (final id in ids)
                SnowCap(
                  key: ValueKey(id),
                  seed: id,
                  child: SizedBox(width: 300, height: 60, child: Text(id)),
                ),
            ],
          ),
        ),
      );
      CustomPainter painter(String id) => tester
          .widget<CustomPaint>(
            find
                .descendant(
                  of: find.byKey(ValueKey(id)),
                  matching: find.byType(CustomPaint),
                )
                .first,
          )
          .foregroundPainter!;
      await tester.pumpWidget(view(['a', 'b']));
      final a = painter('a'), b = painter('b');
      expect(a.shouldRepaint(b), isTrue);
      await tester.pumpWidget(view(['b', 'a']));
      expect(painter('a').shouldRepaint(a), isFalse);
      expect(painter('b').shouldRepaint(b), isFalse);
      await tester.pumpWidget(const SizedBox());
    },
  );

  for (final dark in [false, true]) {
    testWidgets(
      'Snow respects reduced motion and leaves controls accessible, dark=$dark',
      (tester) async {
        var taps = 0;
        Widget scene(bool reduce) => MaterialApp(
          theme: ThemeData(
            brightness: dark ? Brightness.dark : Brightness.light,
          ),
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: reduce),
            child: DecemberScope(
              enabled: true,
              child: Scaffold(
                body: DecemberScene(
                  child: Center(
                    child: SnowCap(
                      button: true,
                      child: FilledButton(
                        onPressed: () => taps++,
                        child: const Text('Get orders'),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpWidget(scene(false));
        await tester.pump(const Duration(seconds: 1));
        await tester.tap(find.text('Get orders'));
        expect(taps, 1);
        await tester.pumpWidget(scene(true));
        await tester.pumpAndSettle();
        await tester.pump(const Duration(seconds: 1));
        expect(tester.binding.hasScheduledFrame, isFalse);
        await tester.tap(find.text('Get orders'));
        expect(taps, 2);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
}
