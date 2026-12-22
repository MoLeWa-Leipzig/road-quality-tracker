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
import 'package:road_quality_tracker/widgets/vehicle_type_dialog.dart';

import '../support/ui_harness.dart';

class _DialogHost {
  final visible = ValueNotifier(true);
  late Future<String?> result;

  Future<void> open(WidgetTester tester) async {
    await configureView(tester);
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      visible.dispose();
    });
    await tester.pumpWidget(
      testApp(
        ValueListenableBuilder<bool>(
          valueListenable: visible,
          builder:
              (_, shown, __) => Scaffold(
                body:
                    shown
                        ? Builder(
                          builder:
                              (context) => TextButton(
                                onPressed: () {
                                  result = showDialog<String>(
                                    context: context,
                                    barrierDismissible: true,
                                    builder: (_) => const VehicleTypeDialog(),
                                  );
                                },
                                child: const Text('Choose vehicle'),
                              ),
                        )
                        : const Text('Replacement page'),
              ),
        ),
      ),
    );
    await tester.tap(find.text('Choose vehicle'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<ElevatedButton>(
            find.widgetWithText(ElevatedButton, 'Start run'),
          )
          .onPressed,
      isNull,
    );
  }

  Future<TextEditingController> custom(WidgetTester tester) async {
    await tester.tap(find.text('Custom'));
    await tester.pumpAndSettle();
    return tester.widget<TextField>(find.byType(TextField)).controller!;
  }
}

void main() {
  for (final choice in ['Bike', 'E-Scooter', 'Car']) {
    testWidgets('vehicle dialog returns $choice', (tester) async {
      final host = _DialogHost();
      await host.open(tester);
      await tester.tap(find.text(choice));
      await tester.pump();
      await tester.tap(find.text('Start run'));
      await tester.pumpAndSettle();
      expect(await host.result, choice);
      expect(tester.takeException(), isNull);
    });
  }

  for (final removeCaller in [false, true]) {
    testWidgets(
      'vehicle dialog custom choice with ${removeCaller ? "removed" : "mounted"} caller',
      (tester) async {
        final host = _DialogHost();
        await host.open(tester);
        if (removeCaller) {
          host.visible.value = false;
          await tester.pump();
          expect(find.text('Choose vehicle'), findsNothing);
          expect(find.byType(AlertDialog), findsOneWidget);
        }
        final controller = await host.custom(tester);
        await tester.enterText(find.byType(TextField), '   ');
        await tester.tap(find.byTooltip('Submit'));
        await tester.pump();
        expect(find.byType(TextField), findsOneWidget);
        expect(
          tester
              .widget<ElevatedButton>(
                find.widgetWithText(ElevatedButton, 'Start run'),
              )
              .onPressed,
          isNull,
        );
        await tester.enterText(find.byType(TextField), '  cArGo   BIKE  ');
        if (removeCaller) {
          await tester.testTextInput.receiveAction(TextInputAction.done);
        } else {
          await tester.tap(find.byTooltip('Submit'));
        }
        await tester.pumpAndSettle();
        expect(find.byType(TextField), findsNothing);
        expect(find.text('Cargo Bike'), findsOneWidget);
        await tester.tap(find.text('Car'));
        await tester.pump();
        await tester.tap(find.text('Cargo Bike'));
        await tester.pumpAndSettle();
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller,
          same(controller),
        );
        expect(controller.text, '  cArGo   BIKE  ');
        await tester.tap(find.byTooltip('Submit'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Start run'));
        await tester.pumpAndSettle();
        expect(await host.result, 'Cargo Bike');
        void probe() {}
        expect(() => controller.addListener(probe), throwsFlutterError);
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final exit in ['Cancel', 'barrier', 'back', 'root removal']) {
    testWidgets('vehicle dialog controller lifetime on $exit', (tester) async {
      final host = _DialogHost();
      await host.open(tester);
      final controller = await host.custom(tester);
      await tester.enterText(find.byType(TextField), 'Unsubmitted vehicle');
      void probe() {}
      if (exit == 'root removal') {
        await tester.pumpWidget(const SizedBox.shrink());
      } else {
        if (exit == 'Cancel') {
          await tester.tap(find.text('Cancel'));
        } else if (exit == 'barrier') {
          await tester.tapAt(const Offset(5, 5));
        } else {
          final navigator = Navigator.of(
            tester.element(find.byType(AlertDialog)),
          );
          expect(await navigator.maybePop(), isTrue);
        }
        await tester.pump();
        controller.addListener(probe);
        controller.removeListener(probe);
        await tester.pumpAndSettle();
        expect(await host.result, isNull);
      }
      expect(() => controller.addListener(probe), throwsFlutterError);
      expect(tester.takeException(), isNull);
    });
  }
}
