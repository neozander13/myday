import 'dart:convert';

import 'package:sqflite/sqflite.dart';

String day([int offset = 0]) {
  final now = DateTime.now();
  return DateTime(
    now.year,
    now.month,
    now.day + offset,
  ).toIso8601String().substring(0, 10);
}

const unassigned = -3;
const unassignedName = 'Без списка';

class Item {
  int? id;
  int group;
  String name, date, time, note;
  bool done, star;
  List<({String name, bool done})> steps;
  Item({
    this.id,
    this.group = 1,
    this.name = '',
    this.date = '',
    this.time = '',
    this.note = '',
    this.done = false,
    this.star = false,
  }) : steps = [];
  Map<String, Object?> data() => {
    'name': name,
    'list_id': group == unassigned ? null : group,
    'due': date,
    'clock': time,
    'note': note,
    'done': done ? 1 : 0,
    'star': star ? 1 : 0,
    'steps': jsonEncode([
      for (final s in steps) {'name': s.name, 'done': s.done},
    ]),
  };
  factory Item.read(Map row) =>
      Item(
          id: row['id'],
          name: row['name'],
          group: row['list_id'] ?? unassigned,
          date: row['due'],
          time: row['clock'],
          note: row['note'],
          star: row['star'] == 1,
          done: row['done'] == 1,
        )
        ..steps = [
          for (final s in jsonDecode(row['steps']))
            (name: s['name'] as String, done: s['done'] as bool),
        ];
  Item copy() => Item.read({...data(), 'id': id});
  bool inView(int view) => switch (view) {
    0 => date == day(),
    -1 => star,
    -2 => date.isNotEmpty,
    -3 => true,
    -4 => done,
    _ => group == view,
  };
  bool contains(String query) => [
    name,
    note,
    ...steps.map((s) => s.name),
  ].any((s) => s.toLowerCase().contains(query.trim().toLowerCase()));
}

class Store {
  final Database db;
  Store(this.db);
  // Local row IDs can be reused. These identities survive edits and transfers.
  static Future<void> _addIdentities(Database d) async {
    for (final table in ['lists', 'tasks']) {
      await d.execute('ALTER TABLE $table ADD COLUMN sync_id TEXT');
      await d.execute('UPDATE $table SET sync_id=lower(hex(randomblob(16)))');
      await d.execute(
        'CREATE UNIQUE INDEX ${table}_identity ON $table(sync_id)',
      );
      await d.execute("""
        CREATE TRIGGER ${table}_new_identity AFTER INSERT ON $table
        WHEN NEW.sync_id IS NULL BEGIN
          UPDATE $table SET sync_id=lower(hex(randomblob(16))) WHERE id=NEW.id;
        END""");
    }
  }

  static Future<Store> open(DatabaseFactory factory, String path) async {
    final db = await factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 2,
        onUpgrade: (d, old, _) async {
          if (old < 2) await _addIdentities(d);
        },
        onConfigure: (d) => d.execute('PRAGMA foreign_keys=ON'),
        onCreate: (d, _) async {
          await d.execute(
            'CREATE TABLE lists (id INTEGER PRIMARY KEY, name TEXT UNIQUE NOT NULL)',
          );
          for (final name in ['Личное', 'Работа', 'Покупки']) {
            await d.insert('lists', {'name': name});
          }
          await d.execute(
            'CREATE TABLE tasks (id INTEGER PRIMARY KEY, name TEXT NOT NULL, list_id INTEGER REFERENCES lists(id), due TEXT, clock TEXT, note TEXT, done INTEGER, star INTEGER, steps TEXT)',
          );
          await _addIdentities(d);
        },
      ),
    );
    return Store(db);
  }

  Future<Map<int, String>> lists() async => {
    for (final r in await db.query('lists', orderBy: 'id'))
      r['id'] as int: r['name'] as String,
  };
  Future<List<Item>> items() async => (await db.query(
    'tasks',
    orderBy: "due='', due, clock='', clock, id DESC",
  )).map(Item.read).toList();
  Future<int> addList(String name) => db.insert('lists', {'name': name.trim()});
  Future<void> renameList(int id, String name) async {
    await db.update(
      'lists',
      {'name': name.trim()},
      where: 'id=?',
      whereArgs: [id],
    );
  }

  Future<void> deleteList(int id, {required bool deleteTasks}) =>
      db.transaction((tx) async {
        if (deleteTasks) {
          await tx.delete('tasks', where: 'list_id=?', whereArgs: [id]);
        } else {
          await tx.update(
            'tasks',
            {'list_id': null},
            where: 'list_id=?',
            whereArgs: [id],
          );
        }
        await tx.delete('lists', where: 'id=?', whereArgs: [id]);
      });

  Future<void> save(Item t) async {
    if (t.id == null) {
      t.id = await db.insert('tasks', t.data());
    } else {
      await db.update('tasks', t.data(), where: 'id=?', whereArgs: [t.id]);
    }
  }

  Future<void> markDone(int id) async {
    await db.update('tasks', {'done': 1}, where: 'id=?', whereArgs: [id]);
  }

  Future<void> delete(Item t) async {
    await db.delete('tasks', where: 'id=?', whereArgs: [t.id]);
  }
}
