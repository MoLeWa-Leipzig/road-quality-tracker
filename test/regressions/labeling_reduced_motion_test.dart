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
import 'package:road_quality_tracker/models/label.dart';
import 'package:road_quality_tracker/widgets/labeling_controls_card.dart';

import '../support/ui_harness.dart';

class _ControlsHost {
  final reduced = ValueNotifier(false);
  final enabled = ValueNotifier(true);
  final label = ValueNotifier<RoadLabel?>(RoadLabel.bad);
  final actions = <String>[];

  Future<void> open(WidgetTester tester, {bool reducedMotion = false}) async {
    reduced.value = reducedMotion;
    await configureView(tester);
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      reduced.dispose();
      enabled.dispose();
      label.dispose();
    });
    await tester.pumpWidget(
      testApp(
        AnimatedBuilder(
          animation: Listenable.merge([reduced, enabled, label]),
          builder:
              (context, _) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(disableAnimations: reduced.value),
                child: Scaffold(
                  body: Center(
                    child: LabelingControlsCard(
                      isEnabled: enabled.value,
                      enableUndo: true,
                      enableErase: true,
                      eraseSeconds: 5,
                      onErase: () => actions.add('erase'),
                      onUndo: () => actions.add('undo'),
                      onPothole: () => actions.add('pothole'),
                      onPick: (value) {
                        actions.add(value.name);
                        label.value = value;
                      },
                      currentLabel: label.value,
                    ),
                  ),
                ),
              ),
        ),
      ),
    );
    await tester.pump();
  }
}

Finder dot(String text) => find.descendant(
  of:
      find
          .ancestor(of: find.text(text), matching: find.byType(GestureDetector))
          .first,
  matching: find.byType(Transform),
);

double scale(WidgetTester tester, String text) =>
    tester.widget<Transform>(dot(text)).transform.entry(0, 0);

void main() {
  testWidgets(
    'ordinary selected label keeps breathing and stops when disabled',
    (tester) async {
      final host = _ControlsHost();
      await host.open(tester);
      expect(scale(tester, 'Bad'), 1);
      await tester.pump(const Duration(milliseconds: 650));
      expect(scale(tester, 'Bad'), greaterThan(1));
      expect(scale(tester, 'Bad'), lessThan(1.15));
      expect(scale(tester, 'Good'), 1);
      expect(tester.binding.transientCallbackCount, 1);
      host.enabled.value = false;
      await tester.pump();
      expect(scale(tester, 'Bad'), 1);
      expect(tester.binding.transientCallbackCount, 0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('initial reduced motion keeps selected glow without a ticker', (
    tester,
  ) async {
    final host = _ControlsHost();
    await host.open(tester, reducedMotion: true);
    expect(scale(tester, 'Bad'), 1);
    await tester.pump(const Duration(milliseconds: 650));
    expect(scale(tester, 'Bad'), 1);
    expect(tester.binding.transientCallbackCount, 0);
    final container = tester.widget<Transform>(dot('Bad')).child! as Container;
    final decoration = container.decoration! as BoxDecoration;
    expect(decoration.boxShadow!.length, 3);
    expect(decoration.boxShadow!.last.color, Colors.blue.withAlpha(175));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'reduced motion changes stop reset and resume an existing pulse',
    (tester) async {
      final host = _ControlsHost();
      await host.open(tester);
      await tester.pump(const Duration(milliseconds: 650));
      expect(scale(tester, 'Bad'), greaterThan(1));
      host.reduced.value = true;
      await tester.pump();
      expect(scale(tester, 'Bad'), 1);
      expect(tester.binding.transientCallbackCount, 0);
      await tester.pump(const Duration(seconds: 3));
      expect(scale(tester, 'Bad'), 1);
      host.reduced.value = false;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 650));
      expect(scale(tester, 'Bad'), greaterThan(1));
      expect(tester.binding.transientCallbackCount, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'reduced motion stays static across selection and enable changes',
    (tester) async {
      final host = _ControlsHost();
      await host.open(tester, reducedMotion: true);
      host.label.value = RoadLabel.good;
      await tester.pump();
      host.enabled.value = false;
      await tester.pump();
      host.enabled.value = true;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 650));
      for (final text in ['Bad', 'Medium', 'Good']) {
        expect(scale(tester, text), 1);
      }
      expect(tester.binding.transientCallbackCount, 0);
      final container =
          tester.widget<Transform>(dot('Good')).child! as Container;
      expect((container.decoration! as BoxDecoration).boxShadow!.length, 3);
      host.label.value = null;
      await tester.pump();
      expect(tester.binding.transientCallbackCount, 0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('reduced motion preserves enabled and disabled control actions', (
    tester,
  ) async {
    final host = _ControlsHost();
    await host.open(tester, reducedMotion: true);
    for (final text in ['Bad', 'Medium', 'Good']) {
      await tester.tap(find.text(text));
      await tester.pump();
    }
    for (final tooltip in [
      'Erase recent data',
      'Undo last action',
      'Add pothole (BAD)',
    ]) {
      await tester.tap(find.byTooltip(tooltip));
      await tester.pump();
    }
    expect(host.actions, ['bad', 'medium', 'good', 'erase', 'undo', 'pothole']);
    host.enabled.value = false;
    await tester.pumpAndSettle();
    host.actions.clear();
    for (final text in ['Bad', 'Medium', 'Good']) {
      await tester.tap(find.text(text));
    }
    for (final tooltip in [
      'Erase recent data',
      'Undo last action',
      'Add pothole (BAD)',
    ]) {
      await tester.tap(find.byTooltip(tooltip));
    }
    await tester.pump();
    expect(host.actions, isEmpty);
    expect(tester.binding.transientCallbackCount, 0);
    expect(tester.takeException(), isNull);
  });
}
