import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:landscape_todo/editor.dart';
import 'package:landscape_todo/store.dart';

void main() {
  testWidgets('Два шага, добавление и подпись списка разделены', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final task = Item(id: 1, name: 'Дело номер раз', note: 'какая-то заметка')
      ..steps.addAll([
        (name: 'первый шаг', done: false),
        (name: 'второй шаг', done: false),
      ]);
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: Editor(task, {1: 'Работа'}))),
    );
    await tester.pumpAndSettle();
    final cards = [for (var i = 0; i < 2; i++) find.byKey(ValueKey('step-$i'))];
    final first = tester.getRect(cards.first);
    final second = tester.getRect(cards.last);
    final add = tester.getRect(find.widgetWithText(TextField, 'Добавить шаг'));
    expect(second.top - first.bottom, 10);
    expect(add.top - second.bottom, 10);
    for (final card in cards) {
      final bounds = tester.getRect(card);
      expect(bounds.left, add.left);
      expect(bounds.right, add.right);
      expect(tester.widget<Material>(card).color, Colors.white);
      for (final control in [
        find.byType(Checkbox),
        find.byTooltip('Убрать шаг'),
      ]) {
        final rect = tester.getRect(
          find.descendant(of: card, matching: control),
        );
        expect(bounds.intersect(rect), rect);
      }
    }
    final label = tester.getRect(find.text('Список'));
    final field = tester.getRect(find.byType(DropdownButtonFormField<int>));
    expect(field.top - label.bottom, greaterThanOrEqualTo(6));
    await tester.tap(find.byTooltip('Убрать шаг').first);
    await tester.pumpAndSettle();
    expect(find.text('второй шаг'), findsOneWidget);
    expect(find.text('первый шаг'), findsNothing);
  });
}
