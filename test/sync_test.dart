import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:landscape_todo/sync.dart';
import 'package:landscape_todo/store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  test(
    'Two devices, initial merge, edits, offline deletion, reconnect',
    () async {
      final dir = await Directory.systemTemp.createTemp();
      final a = await Store.open(databaseFactoryFfi, '${dir.path}/a');
      final b = await Store.open(databaseFactoryFfi, '${dir.path}/b');
      addTearDown(() async {
        await a.db.close();
        await b.db.close();
        await dir.delete(recursive: true);
      });
      var rev = 0;
      Json cloud = emptyData();
      Future<Json> send(String key, Json msg) async {
        if (msg['rev'] != rev)
          return {'rev': rev, 'data': jsonDecode(jsonEncode(cloud))};
        if (msg['data'] != null) {
          cloud = msg['data'];
          rev++;
        }
        return {'rev': rev};
      }

      Future<void> sync(Store s) => SyncEngine(s, send: send).run('key');
      await a.save(Item(name: 'Один'));
      await b.save(Item(name: 'Два', group: 2));
      await sync(a);
      await sync(b);
      await sync(a);
      expect((await a.lists()).length, 3);
      expect((await b.items()).length, 2);
      Item one(List<Item> items) => items.singleWhere((t) => t.name == 'Один');
      await a.save(one(await a.items())..note = 'новое');
      await b.save(one(await b.items())..done = true);
      await sync(a);
      await sync(b);
      await sync(a);
      expect(one(await a.items()).done, true);
      expect(one(await b.items()).note, 'новое');
      await a.deleteList(2, deleteTasks: true);
      await sync(a);
      await sync(b);
      expect((await b.items()).length, 1);
      expect((await b.lists()).length, 2);
      await b.delete((await b.items()).single);
      await sync(b);
      await sync(a);
      expect(await a.items(), isEmpty);
    },
  );
  if (Platform.environment['MYDAY_CHECK'] == 'yes') {
    test('Production HTTPS read only', () async {
      final keys = File('.tools/vps/keys').readAsLinesSync();
      for (final key in keys) {
        final r = await sendSync(key, {'rev': -1});
        expect(r['rev'], isA<int>());
      }
      await expectLater(
        sendSync('invalid', {'rev': -1}),
        throwsA(isA<InvalidKey>()),
      );
    });
  }
}
