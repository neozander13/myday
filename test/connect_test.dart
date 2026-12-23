import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:landscape_todo/main.dart';
import 'package:landscape_todo/store.dart';
import 'package:landscape_todo/sync.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class LiveBinding extends AutomatedTestWidgetsFlutterBinding {
  @override
  bool get overrideHttpClient => false;
}

void main() {
  if (Platform.environment['MYDAY_CHECK'] == 'yes') LiveBinding();
  sqfliteFfiInit();
  testWidgets('Телефон: подключение через меню и чтение серверных списков', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 840);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final db = (await tester.runAsync(() async {
      final d = await Store.open(databaseFactoryFfi, inMemoryDatabasePath);
      await d.db.delete('lists');
      return d;
    }))!;
    await tester.pumpWidget(Planner(db));
    Future<void> waitFor(Finder f) async {
      for (int i = 0; i < 180 && f.evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 80)),
        );
        await tester.pump(const Duration(milliseconds: 40));
      }
      expect(f, findsWidgets);
    }

    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pumpAndSettle();
    tester.state<ScaffoldState>(find.byType(Scaffold).first).openDrawer();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Синхронизация'));
    await tester.pumpAndSettle();
    final key = File('.tools/vps/Android.txt').readAsStringSync().trim();
    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      key,
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Подключить'));
    await tester.pumpAndSettle();
    await waitFor(find.textContaining('Обновлено в'));
    await tester.runAsync(() async {
      expect((await SyncEngine(db).state())['rev'], greaterThan(0));
      expect((await db.lists()).isNotEmpty, isTrue);
    });
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(db.db.close);
  }, skip: Platform.environment['MYDAY_CHECK'] != 'yes');
}
