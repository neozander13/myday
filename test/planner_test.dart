import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:landscape_todo/store.dart';
import 'package:landscape_todo/main.dart';
import 'package:landscape_todo/completion.dart';

void main() {
  sqfliteFfiInit();
  test(
    'SQLite сохраняет задачу после закрытия и повторного открытия',
    () async {
      final dir = await Directory.systemTemp.createTemp('landscape-test');
      final path = '${dir.path}/test.db';
      var db = await Store.open(databaseFactoryFfi, path);
      try {
        expect(await db.items(), isEmpty);
        final group = await db.addList('Дом');
        final item = Item(
          group: group,
          name: 'Покрасить стену',
          date: day(1),
          time: '13:10',
          note: 'Гостиная',
          star: true,
        )..steps.add((name: 'Купить краску', done: true));
        await db.save(item);
        item.done = true;
        await db.save(item);
        await db.db.close();
        db = await Store.open(databaseFactoryFfi, path);
        expect((await db.lists())[group], 'Дом');
        final loaded = (await db.items()).single;
        expect(loaded.data(), item.data());
        expect(loaded.contains('ГОСТИНАЯ'), isTrue);
        expect(loaded.contains('краску'), isTrue);
        expect(loaded.inView(0), isFalse);
        expect(loaded.inView(-4), isTrue);
        expect(loaded.inView(-1), isTrue);
        expect(loaded.inView(-2), isTrue);
        await db.delete(loaded);
        expect(await db.items(), isEmpty);
      } finally {
        await db.db.close();
        await dir.delete(recursive: true);
      }
    },
  );
  testWidgets('Двойное нажатие, одновременное выполнение и возврат', (
    tester,
  ) async {
    final store = (await tester.runAsync(
      () => Store.open(databaseFactoryFfi, inMemoryDatabasePath),
    ))!;
    await tester.runAsync(() async {
      for (final name in ['Раз', 'Два', 'Три']) {
        await store.save(Item(name: name, date: day()));
      }
    });
    final buttons = find.byTooltip('Выполнить');
    Future<void> waitForButtons(int count) async {
      for (var i = 0; i < 100 && buttons.evaluate().length != count; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
      expect(buttons, findsNWidgets(count));
    }

    await tester.pumpWidget(Planner(store));
    await waitForButtons(3);
    await tester.pumpAndSettle();
    final top = tester.getTopLeft(find.text('Три')).dy;
    final before = tester.getTopLeft(find.text('Раз'));
    await tester.tap(buttons.first);
    await tester.tap(buttons.first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.byType(BouncingCheck), findsOneWidget);
    expect(tester.getTopLeft(find.text('Три')).dy, lessThan(top));
    await tester.tap(buttons.at(1));
    await tester.pump();
    await tester.runAsync(store.items);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(BouncingCheck), findsNWidgets(2));
    expect(tester.getTopLeft(find.text('Раз')).dy, lessThan(before.dy));
    await tester.pumpAndSettle();
    await waitForButtons(1);
    expect(find.byType(BouncingCheck), findsNothing);
    expect(buttons, findsOneWidget);
    await tester.tap(find.text('Выполнено · 2'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Вернуть в работу').first);
    await waitForButtons(2);
    await tester.pumpAndSettle();
    expect(buttons, findsNWidgets(2));
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() async {
      expect((await store.items()).where((t) => t.done), hasLength(1));
      await store.db.close();
    });
  });
  testWidgets('Переименование, отмена и оба варианта удаления списка', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = (await tester.runAsync(
      () => Store.open(databaseFactoryFfi, inMemoryDatabasePath),
    ))!;
    final keep = Item(name: 'Сохранить задачу', note: 'Текст', star: true)
      ..steps.add((name: 'Шаг', done: true));
    await tester.runAsync(() async {
      await store.save(keep);
      await store.save(Item(group: 2, name: 'Рабочая', done: true));
    });
    Future<void> settle() async {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpAndSettle();
    }

    Future<void> tap(Finder f) async {
      await tester.tap(f);
      await settle();
    }

    Future<void> menu(String name) async {
      final tile = find.widgetWithText(ListTile, name);
      await tester.ensureVisible(tile);
      await tester.pumpAndSettle();
      await tester.longPress(tile);
      await settle();
    }

    await tester.pumpWidget(Planner(store));
    await settle();
    await tap(find.byTooltip('Списки'));
    await tap(find.text('Личное'));
    await tap(find.byTooltip('Списки'));
    await menu('Личное');
    await tap(find.text('Переименовать список'));
    await tester.enterText(find.byType(TextFormField), ' работа ');
    await settle();
    expect(find.text('Такой список уже есть'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), 'Дом');
    await settle();
    await tap(find.text('Сохранить'));
    await menu('Дом');
    await tap(find.text('Удалить список'));
    await tap(find.text('Удалить и задачи'));
    await tap(find.text('Отмена'));
    await menu('Дом');
    await tap(find.text('Удалить список'));
    await tap(find.text('Удалить список'));
    await menu('Работа');
    await tap(find.text('Удалить список'));
    await tap(find.text('Удалить и задачи'));
    await tap(find.text('Удалить список и задачи'));
    await tap(find.byType(CloseButton).first);
    expect(find.text('Все задачи'), findsOneWidget);
    expect(find.textContaining('Без списка'), findsOneWidget);
    await tap(find.text('Сохранить задачу'));
    await tap(find.text('Сохранить'));
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() async {
      expect((await store.lists()).values, ['Покупки']);
      expect((await store.items()).single.data(), {
        ...keep.data(),
        'list_id': null,
      });
      await store.db.close();
    });
  });
  testWidgets('Путь от создания до выполнения и восстановления', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    final db = await tester.runAsync(
      () => Store.open(databaseFactoryFfi, inMemoryDatabasePath),
    );
    final store = db!;
    Future<void> settle() async {
      await tester.runAsync(() async {
        await store.db.rawQuery('SELECT 1');
        await Future<void>.delayed(const Duration(milliseconds: 80));
      });
      await tester.pumpAndSettle(
        const Duration(milliseconds: 40),
        EnginePhase.sendSemanticsUpdate,
        const Duration(seconds: 4),
      );
    }

    Future<void> tap(Finder f) async {
      await tester.tap(f);
      await settle();
    }

    await tester.pumpWidget(Planner(store));
    await settle();
    expect(
      Theme.of(tester.element(find.byType(Scaffold).first)).brightness,
      Brightness.light,
    );
    await tap(find.text('Добавить задачу'));
    await tester.enterText(find.byType(TextField).first, 'Купить чай');
    await tap(find.text('Добавить задачу').last);
    expect(find.text('Купить чай'), findsOneWidget);
    await tap(find.text('Купить чай'));
    await tester.enterText(find.byType(TextField).first, 'Купить кофе');
    await tap(find.text('Сохранить'));
    await tap(find.byTooltip('Выполнить'));
    await tap(find.text('Выполнено · 1'));
    await tap(find.byTooltip('Вернуть в работу'));
    expect(find.text('Купить кофе'), findsOneWidget);
    await tap(find.byTooltip('Списки'));
    await tap(find.text('Все задачи'));
    expect(find.text('Купить кофе'), findsOneWidget);
    await tap(find.text('Купить кофе'));
    await tap(find.text('Без даты'));
    await tester.enterText(
      find.widgetWithText(TextField, 'Добавить шаг'),
      'Проверить сорт',
    );
    await tap(find.byTooltip('Добавить шаг'));
    await tap(find.byType(Checkbox));
    await tester.enterText(
      find.widgetWithText(TextField, 'Заметка'),
      'Арабика',
    );
    await tap(find.text('Сохранить'));
    expect(find.textContaining('Шаги 1/1'), findsOneWidget);
    await tap(find.byTooltip('Поиск'));
    await tester.enterText(find.byType(TextField).first, 'арабика');
    await settle();
    await tap(find.text('Купить кофе').last);
    expect(find.text('Арабика'), findsOneWidget);
    await tap(find.byTooltip('Удалить задачу'));
    await tap(find.text('Удалить'));
    expect(find.text('Купить кофе'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(store.db.close);
  });
}
