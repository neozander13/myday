import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:landscape_todo/main.dart';
import 'package:landscape_todo/store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  test('Миграция старой базы и постоянные идентификаторы', () async {
    final dir = await Directory.systemTemp.createTemp('day-migration');
    final path = '${dir.path}/old.db';
    final old = await databaseFactoryFfi.openDatabase(path);
    await old.execute(
      'CREATE TABLE lists (id INTEGER PRIMARY KEY, name TEXT UNIQUE NOT NULL)',
    );
    await old.execute(
      'CREATE TABLE tasks (id INTEGER PRIMARY KEY, name TEXT NOT NULL, list_id INTEGER REFERENCES lists(id), due TEXT, clock TEXT, note TEXT, done INTEGER, star INTEGER, steps TEXT)',
    );
    await old.insert('lists', {'name': 'Работа'});
    final task = Item(name: 'Кофе', note: 'Тест', done: true)
      ..steps.add((name: 'Шаг', done: true));
    await old.insert('tasks', task.data());
    await old.setVersion(1);
    await old.close();
    final store = await Store.open(databaseFactoryFfi, path);
    try {
      final loaded = (await store.items()).single;
      expect(loaded.data(), task.data());
      Future<Object?> identity(String table) async =>
          (await store.db.query(table)).single['sync_id'];
      final id = await identity('tasks');
      expect(id, isA<String>());
      expect(await identity('lists'), isA<String>());
      await store.deleteList(1, deleteTasks: false);
      expect(await identity('tasks'), id);
      await store.delete(loaded);
      await store.save(Item(name: 'Новая', group: unassigned));
      expect(await identity('tasks'), isNotNull);
      expect(await identity('tasks'), isNot(id));
    } finally {
      await store.db.close();
      await dir.delete(recursive: true);
    }
  });
  testWidgets('Mac — боковая панель, клавиши, поиск и контекстное меню', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1180, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = (await tester.runAsync(
      () => Store.open(databaseFactoryFfi, inMemoryDatabasePath),
    ))!;
    Future<void> waitFor(Finder f) async {
      for (var i = 0; i < 100 && f.evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
      await tester.pumpAndSettle();
      expect(f, findsWidgets);
    }

    Future<void> cmd(LogicalKeyboardKey key) async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.sendKeyEvent(key);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await tester.pumpAndSettle();
    }

    await tester.pumpWidget(Planner(store));
    await waitFor(find.text('Работа'));
    await cmd(LogicalKeyboardKey.keyN);
    final title = find.widgetWithText(TextField, 'Что нужно сделать?');
    expect(tester.getTopLeft(title).dx, greaterThan(760));
    await tester.enterText(title, 'Проверка');
    await cmd(LogicalKeyboardKey.keyS);
    await waitFor(find.text('Проверка'));
    await cmd(LogicalKeyboardKey.keyF);
    expect(
      tester.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus,
      isTrue,
    );
    await tester.enterText(find.byType(TextField), 'пров');
    await tester.pumpAndSettle();
    expect(find.text('Проверка'), findsNWidgets(2));
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await tester.tap(
      find.text('Работа'),
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryMouseButton,
    );
    await tester.pumpAndSettle();
    expect(find.text('Удалить список'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(store.db.close);
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));
}
