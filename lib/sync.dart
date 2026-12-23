import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import 'store.dart';

typedef Json = Map<String, dynamic>;
typedef Transport = Future<Json> Function(String key, Json body);
const _pin =
    'MIIBhzCCASygAwIBAgIUFo8Ttcy/XGxGWiv3ZiqDzO1RDYowCgYIKoZIzj0EAwIwEDEOMAwGA1UEAwwFTXlEYXkwHhcNMjYxMjIzMTQwMTE2WhcNMjkxMjIyMTQwMTE2WjAQMQ4wDAYDVQQDDAVNeURheTBZMBMGByqGSM49AgEGCCqGSM49AwEHA0IABE2ke1vIKHPUKzf1yPNiD9JYx1SQ0AR24LVTIjNYD4UrvjPGb4r4SdB6xCYzrQKooTYIPsdVW/xc6SeJYQsKySKjZDBiMB0GA1UdDgQWBBR1HYT1rcXag2UBuceUgag55DPimjAfBgNVHSMEGDAWgBR1HYT1rcXag2UBuceUgag55DPimjAPBgNVHRMBAf8EBTADAQH/MA8GA1UdEQQIMAaHBMIg5gwwCgYIKoZIzj0EAwIDSQAwRgIhANShWZWpDQ9qrraJ9ILt44PK5kfTY82ZGemjV8ciSI6sAiEA3BmaUePjvsMgKutTHdaaGsrdXthUgcQTLeHZhfKDOXw=';

class InvalidKey implements Exception {}

Future<Json> sendSync(String key, Json msg) async {
  final client = HttpClient(context: SecurityContext(withTrustedRoots: false))
    ..connectionTimeout = const Duration(seconds: 7)
    ..badCertificateCallback = (cert, host, port) =>
        host == '194.32.230.12' &&
        port == 443 &&
        base64Encode(cert.der) == _pin &&
        cert.endValidity.isAfter(DateTime.now());
  try {
    final req = await client.postUrl(Uri.https('194.32.230.12', '/v1/sync'));
    final bytes = utf8.encode(jsonEncode(msg));
    req.followRedirects = false;
    req.headers.set('Authorization', 'Bearer $key');
    req.headers.contentType = ContentType.json;
    req.contentLength = bytes.length;
    req.add(bytes);
    final resp = await req.close().timeout(const Duration(seconds: 12));
    if (resp.statusCode == 401) throw InvalidKey();
    if (resp.statusCode != 200) throw HttpException('HTTP ${resp.statusCode}');
    return jsonDecode(
      await resp
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 12)),
    );
  } finally {
    client.close(force: true);
  }
}

Json emptyData() => {
  'lists': <String, dynamic>{},
  'tasks': <String, dynamic>{},
};
bool same(Json a, Json b) => ['lists', 'tasks'].every(
  (t) =>
      a[t].length == b[t].length &&
      (a[t] as Map).keys.every(
        (id) => mapEquals(a[t][id] as Json?, b[t][id] as Json?),
      ),
);

Future<Json> snapshot(DatabaseExecutor db) async {
  final result = emptyData();
  final ids = <int, String>{};
  for (final table in result.keys) {
    for (final row in await db.query(table)) {
      final r = Json.of(row);
      final id = r.remove('id') as int;
      final sid = r.remove('sync_id') as String;
      if (table == 'lists') {
        ids[id] = sid;
      } else {
        r['list_id'] = ids[r['list_id']];
      }
      result[table][sid] = r;
    }
  }
  return result;
}

// Three-way merge. Local changes win per field, including the steps array.
// Keep edits made concurrently with a deletion, but never restore unchanged rows.
Json mergeData(Json base, Json local, Json remote) {
  final result = emptyData();
  final alias = <String, String>{};
  for (final table in result.keys) {
    final Json before = base[table],
        here = local[table],
        there = remote[table],
        out = result[table];
    final names = <String, String>{};
    for (final id in {...there.keys, ...here.keys}) {
      final Json? a = before[id], l = here[id], r = there[id];
      if (a != null && (l == null || r == null) && mapEquals(a, l ?? r))
        continue;
      final row = <String, dynamic>{...?r};
      if (l != null) {
        for (final k in l.keys) {
          if (r == null || a == null || a[k] != l[k]) row[k] = l[k];
        }
      }
      if (table == 'lists') {
        final name = row['name'] as String;
        if (names.containsKey(name)) {
          alias[id] = names[name]!;
          continue;
        }
        names[name] = id;
      } else {
        final list = alias[row['list_id']] ?? row['list_id'];
        row['list_id'] = result['lists'].containsKey(list) ? list : null;
        Item.read({...row, 'list_id': null});
      }
      out[id] = row;
    }
  }
  return result;
}

Future<void> applyData(Transaction tx, Json data) async {
  final lists = <String, int>{}, tasks = <String, int>{};
  for (final row in await tx.query('lists')) {
    lists[row['sync_id'] as String] = row['id'] as int;
  }
  for (final row in await tx.query('tasks')) {
    tasks[row['sync_id'] as String] = row['id'] as int;
  }
  // Preserve local identifiers even when two list names swap.
  await tx.delete('tasks');
  await tx.delete('lists');
  int nextList = lists.values.fold(0, (a, b) => a > b ? a : b);
  int nextTask = tasks.values.fold(0, (a, b) => a > b ? a : b);
  for (final id in data['lists'].keys) {
    final n = lists[id] ??= ++nextList;
    await tx.insert('lists', {
      'id': n,
      'sync_id': id,
      'name': data['lists'][id]['name'],
    });
  }
  for (final id in data['tasks'].keys) {
    final Json row = data['tasks'][id];
    await tx.insert('tasks', {
      ...row,
      'id': tasks[id] ?? ++nextTask,
      'sync_id': id,
      'list_id': lists[row['list_id']],
    });
  }
}

class SyncEngine {
  final Store store;
  final Transport send;
  SyncEngine(this.store, {this.send = sendSync});
  Future<void> prepare() => store.db.execute(
    'CREATE TABLE IF NOT EXISTS replica (id INTEGER PRIMARY KEY, rev INTEGER, data TEXT, key TEXT)',
  );
  Future<Json> state() async {
    await prepare();
    final rows = await store.db.query('replica');
    return rows.isEmpty
        ? {'rev': -1, 'data': jsonEncode(emptyData()), 'key': ''}
        : Json.of(rows.single);
  }

  Future<void> pause() async {
    await prepare();
    await store.db.update('replica', {'key': ''});
  }

  Future<void> run(String key, {bool Function()? canApply}) async {
    final db = store.db;
    final saved = await state();
    int rev = saved['rev'];
    Json base = jsonDecode(saved['data']);
    Future<void> remember(DatabaseExecutor d, int version, Json data) async {
      await d.insert('replica', {
        'id': 1,
        'rev': version,
        'data': jsonEncode(data),
        'key': key,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }

    for (int attempt = 0; attempt < 4; attempt++) {
      final local = await db.transaction(snapshot);
      final changed = !same(local, base);
      final answer = await send(key, {
        'rev': rev,
        if (changed && rev >= 0) 'data': local,
      });
      final int next = answer['rev'];
      if (next < rev) throw StateError('Server rollback');
      if (answer['data'] == null) {
        if (changed || saved['key'] != key) await remember(db, next, local);
        return;
      }
      final Json remote = answer['data'];
      await db.transaction((tx) async {
        if (canApply != null && !canApply()) throw StateError('Busy');
        final current = await snapshot(tx);
        if (rev == -1) {
          await tx.execute(
            'CREATE TABLE IF NOT EXISTS initial_backup (id INTEGER PRIMARY KEY, data TEXT)',
          );
          await tx.insert('initial_backup', {
            'id': 1,
            'data': jsonEncode(current),
          }, conflictAlgorithm: ConflictAlgorithm.ignore);
        }
        final merged = mergeData(base, current, remote);
        if (!same(current, merged)) await applyData(tx, merged);
        await remember(tx, next, remote);
      });
      rev = next;
      base = remote;
    }
    throw StateError('Concurrent edits');
  }
}
