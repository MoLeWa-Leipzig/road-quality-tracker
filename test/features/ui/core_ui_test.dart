// Copyright 2026 Universität Leipzig
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:provider/provider.dart';
import 'package:road_quality_tracker/models/run.dart';
import 'package:road_quality_tracker/pages/history_page.dart';
import 'package:road_quality_tracker/services/run_history_provider.dart';
import 'package:road_quality_tracker/services/run_tracker.dart';
import 'package:road_quality_tracker/widgets/add_tags_dialog.dart';

import '../../support/ui_harness.dart';
import '../../support/fixtures.dart';

void main() {
  final store = TestHiveStore();
  setUp(store.open);
  tearDown(store.close);

  Future<void> showHistory(WidgetTester tester, {double textScale = 1}) async {
    await configureView(tester);
    final tracking = TrackingHistoryProvider();
    final labeling = LabelingHistoryProvider();
    addTearDown(tracking.dispose);
    addTearDown(labeling.dispose);
    // Await setup writes; application mutations below use real page actions.
    await tester.runAsync(() async {
      await Hive.box<Run>('runs').addAll([
        trackingFixture(),
        trackingFixture(id: 'tracking-b', name: 'Other ride'),
      ]);
      await Hive.box<Run>('sessions').add(labelingFixture());
    });
    await tester.pumpWidget(
      testApp(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: tracking),
            ChangeNotifierProvider.value(value: labeling),
          ],
          child: HistoryPage(logger: QuietLogger()),
        ),
        textScale: textScale,
      ),
    );
    await tester.pump();
  }

  Future<Future<List<String>?> Function()> showTags(
    WidgetTester tester, {
    double textScale = 1,
  }) async {
    await configureView(tester);
    late BuildContext host;
    await tester.pumpWidget(
      testApp(
        Scaffold(
          body: Builder(
            builder: (context) {
              host = context;
              return const Text('Synthetic tags fixture');
            },
          ),
        ),
        textScale: textScale,
      ),
    );
    return () => showAddTagsDialog(host, 'Run', onSave: (_) async {});
  }

  timedWidgetTest(
    'tags add, deduplicate, remove and save sorted optional values',
    (tester) async {
      final open = await showTags(tester);
      final result = open();
      await tester.pump(const Duration(milliseconds: 300));
      for (final tag in [' smooth ', 'day', 'smooth', 'rain']) {
        await tester.enterText(find.byType(TextField), tag);
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pump();
      }
      expect(find.text('Smooth'), findsOneWidget);
      final rain = find.widgetWithText(InputChip, 'Rain');
      await tester.tap(
        find.descendant(of: rain, matching: find.byTooltip('Delete')),
      );
      await tester.pump();
      expect(find.text('Rain'), findsNothing);
      await tester.tap(find.text('Save run'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(await result, ['Day', 'Smooth']);
      final emptyResult = open();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Save run'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(await emptyResult, isEmpty);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  timedWidgetTest('history tabs show the correct type, details and actions', (
    tester,
  ) async {
    await showHistory(tester);
    expect(find.text('Run history'), findsOneWidget);
    final logButton = find.byIcon(Icons.bug_report);
    expect(logButton.hitTestable(), findsOneWidget);
    final colors = Theme.of(tester.element(logButton)).colorScheme;
    expect(tester.widget<Icon>(logButton).color, colors.primary);
    final logPosition = tester.getCenter(logButton);
    final titleTop = tester.getTopLeft(find.text('Run history')).dy;
    await tester.tap(find.text('Synthetic ride'));
    await tester.pump();
    expect(find.text('Bike'), findsOneWidget);
    expect(find.text('2s'), findsOneWidget);
    expect(find.text('Smooth'), findsOneWidget);
    expect(find.byTooltip('Delete run'), findsNWidgets(2));
    await tester.tap(find.text('Labeling sessions'));
    await tester.pumpAndSettle(
      const Duration(milliseconds: 50),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 2),
    );
    expect(find.text('Session history'), findsOneWidget);
    expect(logButton.hitTestable(), findsOneWidget);
    expect(tester.widget<Icon>(logButton).color, colors.tertiary);
    expect(tester.getCenter(logButton), logPosition);
    expect(tester.getTopLeft(find.text('Session history')).dy, titleTop);
    expect(find.text('Synthetic ride'), findsNothing);
    await tester.tap(find.text('Synthetic labels'));
    await tester.pump();
    expect(find.text('Potholes: '), findsOneWidget);
    expect(find.text('Good: '), findsOneWidget);
    expect(find.byTooltip('Delete session'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  timedWidgetTest(
    'cancel preserves both records and delete removes only its named target',
    (tester) async {
      await showHistory(tester);
      await tester.tap(find.byTooltip('Delete run').first);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.textContaining('Other ride ?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(Hive.box<Run>('runs').length, 2);
      await tester.tap(find.byTooltip('Delete run').first);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.runAsync(() async {
        await tester.tap(find.text('Delete'));
        await Hive.box<Run>('runs').flush();
      });
      await tester.pump(const Duration(milliseconds: 300));
      expect(Hive.box<Run>('runs').values.single.id, 'tracking-a');
      expect(find.text('Other ride'), findsNothing);
      expect(find.text('Synthetic ride'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  timedWidgetTest('history select-all updates both download selections', (
    tester,
  ) async {
    await showHistory(tester);
    await tester.tap(find.text('Download runs'));
    await tester.pumpAndSettle();
    final prompt = find.text('Select runs to download.');
    final banner = tester.element(prompt);
    final colors = Theme.of(banner).colorScheme;
    expect(
      banner.findAncestorWidgetOfExactType<Material>()?.color,
      colors.secondaryContainer,
    );
    final checkboxes = find.byType(Checkbox);
    expect(checkboxes, findsNWidgets(3));

    Iterable<bool?> selections() => tester
        .widgetList<Checkbox>(checkboxes)
        .map((checkbox) => checkbox.value);

    expect(selections(), everyElement(true));
    await tester.tap(checkboxes.first);
    await tester.pump();
    expect(selections(), everyElement(false));
    await tester.tap(checkboxes.first);
    await tester.pump();
    expect(selections(), everyElement(true));

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(checkboxes, findsNothing);
    expect(find.text('Synthetic ride'), findsOneWidget);
    expect(find.text('Other ride'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  timedWidgetTest('upload selection skips the active recording', (
    tester,
  ) async {
    RunTracker.activeRunId.value = 'tracking-b';
    await showHistory(tester);
    await tester.tap(find.text('Upload unsynced'));
    await tester.pumpAndSettle();

    final boxes = find.byType(Checkbox);
    expect(boxes, findsNWidgets(2)); // Select all and the finished run.
    expect(tester.widget<Checkbox>(boxes.first).value, isTrue);

    RunTracker.activeRunId.value = null;
    await tester.pump();
    expect(boxes, findsNWidgets(3));
    expect(tester.widget<Checkbox>(boxes.first).value, isFalse);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  timedWidgetTest('session selection uses its wording and accent', (
    tester,
  ) async {
    await showHistory(tester);
    await tester.tap(find.text('Labeling sessions'));
    await tester.pumpAndSettle();

    void expectSessionColors(String action, String prompt) {
      const selected = {WidgetState.selected};
      final confirm = find.ancestor(
        of: find.text(action),
        matching: find.byWidgetPredicate((widget) => widget is ElevatedButton),
      );
      final cancel = find.ancestor(
        of: find.text('Cancel'),
        matching: find.byWidgetPredicate((widget) => widget is OutlinedButton),
      );
      final colors = Theme.of(tester.element(confirm)).colorScheme;
      final banner = tester.element(find.text(prompt));
      expect(
        banner.findAncestorWidgetOfExactType<Material>()?.color,
        Color.alphaBlend(
          colors.tertiary.withValues(alpha: 0.12),
          colors.surfaceBright,
        ),
      );
      expect(
        tester.widget<Text>(find.text(prompt)).style?.color,
        colors.tertiary,
      );
      final confirmStyle = tester.widget<ElevatedButton>(confirm).style!;
      final cancelStyle = tester.widget<OutlinedButton>(cancel).style!;
      expect(confirmStyle.backgroundColor?.resolve({}), colors.tertiary);
      expect(confirmStyle.foregroundColor?.resolve({}), colors.onTertiary);
      expect(cancelStyle.foregroundColor?.resolve({}), colors.tertiary);

      final checkboxes = find.byType(Checkbox);
      expect(checkboxes, findsNWidgets(2));
      for (final checkbox in checkboxes.evaluate()) {
        final checkboxTheme = CheckboxTheme.of(checkbox);
        expect(checkboxTheme.fillColor?.resolve(selected), colors.tertiary);
        expect(checkboxTheme.checkColor?.resolve(selected), colors.onTertiary);
      }
    }

    await tester.tap(find.text('Download sessions'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Download sessions'), findsOneWidget);
    expectSessionColors('Download sessions', 'Select sessions to download.');
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Upload unsynced'));
    await tester.pumpAndSettle();
    expect(find.text('Upload sessions'), findsOneWidget);
    expectSessionColors('Submit upload', 'Select sessions to upload.');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  timedWidgetTest('tags remain usable at 2.0 text scale', (tester) async {
    final open = await showTags(tester, textScale: 2);
    final result = open();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.enterText(find.byType(TextField), 'large text');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    await tester.ensureVisible(find.text('Save run'));
    await tester.tap(find.text('Save run'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(await result, ['Large Text']);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  timedWidgetTest('history core controls remain usable at 2.0 text scale', (
    tester,
  ) async {
    await showHistory(tester, textScale: 2);
    expect(find.text('Synthetic ride'), findsOneWidget);
    await tester.tap(find.text('Labeling sessions'));
    await tester.pumpAndSettle(
      const Duration(milliseconds: 50),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 2),
    );
    expect(find.text('Synthetic labels'), findsOneWidget);
    expect(find.byTooltip('Delete session'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  timedWidgetTest(
    'tags meet core accessible labels, targets and text contrast',
    (tester) async {
      final open = await showTags(tester);
      final result = open();
      await tester.pump(const Duration(milliseconds: 300));
      final semantics = tester.ensureSemantics();
      try {
        await expectCoreAccessibility(tester);
      } finally {
        semantics.dispose();
        await tester.tap(find.text('Save run'));
        await tester.pump(const Duration(milliseconds: 300));
        await result;
        await tester.pumpWidget(const SizedBox.shrink());
      }
    },
  );

  timedWidgetTest(
    'history meets core accessible labels, targets and text contrast',
    (tester) async {
      await showHistory(tester);
      final semantics = tester.ensureSemantics();
      try {
        await expectCoreAccessibility(tester);
      } finally {
        semantics.dispose();
        await tester.pumpWidget(const SizedBox.shrink());
      }
    },
  );
}
