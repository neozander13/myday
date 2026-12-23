import 'dart:async';
import 'sync.dart';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite/sqflite.dart';

import 'store.dart';
import 'landscape.dart';
import 'editor.dart';
import 'completion.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    final String folder;
    if (Platform.isMacOS) {
      final home = Platform.environment['HOME']!;
      folder = '$home/Library/Application Support/ru.nz.landscape-todo';
      await Directory(folder).create(recursive: true);
    } else {
      folder = await getDatabasesPath();
    }
    final db = await Store.open(databaseFactory, '$folder/landscape.db');
    runApp(Planner(db));
  } catch (_) {
    runApp(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: Text(
              'Не удалось открыть базу задач. Перезапустите приложение.',
            ),
          ),
        ),
      ),
    );
  }
}

const views = {
  0: 'Мой день',
  -1: 'Важное',
  -2: 'Запланированные',
  -3: 'Все задачи',
  -4: 'Выполненные',
};
const icons = [
  Icons.wb_sunny_outlined,
  Icons.star_outline,
  Icons.calendar_today_outlined,
  Icons.list,
  Icons.done,
];
const blue = Color(0xff285bb7);
const paper = Color(0xfaffffff);

class Planner extends StatelessWidget {
  final Store db;
  const Planner(this.db, {super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Мой день',
    debugShowCheckedModeBanner: false,
    locale: const Locale('ru'),
    supportedLocales: const [Locale('ru')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    themeMode: ThemeMode.light,
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: blue),
      scaffoldBackgroundColor: const Color(0xfff4f7fc),
      inputDecorationTheme: const InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(14)),
          borderSide: BorderSide.none,
        ),
      ),
    ),
    home: Home(db),
  );
}

class Home extends StatefulWidget {
  final Store db;
  const Home(this.db, {super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home>
    with WidgetsBindingObserver, TickerProviderStateMixin {
  final completing = <int, AnimationController>{};

  Future<void> toggle(Item task) async {
    final id = task.id!;
    if (completing.containsKey(id)) return;
    if (task.done || MediaQuery.disableAnimationsOf(context)) {
      return save(task.copy()..done = !task.done);
    }
    final motion = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 680),
    );
    setState(() => completing[id] = motion);
    try {
      await Future.wait<void>([
        motion.forward().orCancel,
        widget.db.markDone(id).then((_) {
          if (mounted) changed();
        }),
      ]);
      if (mounted) {
        setState(() {
          for (final item in items) {
            if (item.id == id) item.done = true;
          }
        });
      }
    } on TickerCanceled {
      return;
    } catch (_) {
      error();
    } finally {
      if (mounted) {
        setState(() => completing.remove(id));
        motion.dispose();
      }
    }
  }

  late final engine = SyncEngine(widget.db);
  Timer? pulse, soon;
  String access = '', status = 'Подключить';
  bool syncing = false, active = true;

  Future<void> startSync() async {
    try {
      final info = await engine.state();
      if (!mounted) return;
      access = info['key'];
      if (access.isNotEmpty) {
        schedule();
        await exchange();
      }
    } catch (_) {
      if (mounted) setState(() => status = 'Ошибка базы');
    }
  }

  void schedule() {
    pulse ??= Timer.periodic(const Duration(seconds: 15), (_) {
      if (active) exchange();
    });
  }

  void changed() {
    if (access.isEmpty) return;
    soon?.cancel();
    soon = Timer(const Duration(milliseconds: 700), exchange);
  }

  bool available() =>
      mounted &&
      ModalRoute.of(context)?.isCurrent == true &&
      completing.isEmpty;
  Future<void> exchange([String? newKey]) async {
    if (syncing || !available() || (newKey ?? access).isEmpty) return;
    setState(() => syncing = true);
    try {
      await engine.run(newKey ?? access, canApply: available);
      if (!mounted) return;
      if (newKey != null) {
        access = newKey;
        schedule();
      }
      await refresh();
      if (mounted) status = 'Обновлено в ${TimeOfDay.now().format(context)}';
    } on InvalidKey {
      status = 'Проверьте ключ';
    } catch (_) {
      status = 'Нет связи · повторить';
      if (mounted && (await engine.state())['key'] != '' && newKey != null) {
        access = newKey;
        schedule();
        await refresh();
      }
    } finally {
      if (mounted) setState(() => syncing = false);
    }
  }

  Future<void> settings() async {
    String input = '';
    final enabled = access.isNotEmpty;
    final value = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: const Text('Синхронизация'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              enabled
                  ? '$status. Изменения передаются на личный сервер при открытом приложении. После отключения задачи останутся на этом устройстве и на сервере.'
                  : 'Списки и задачи на этом устройстве объединятся с данными на личном сервере. Одноимённые списки будут объединены.',
            ),
            if (!enabled)
              TextField(
                autofocus: true,
                autocorrect: false,
                enableSuggestions: false,
                obscureText: true,
                onChanged: (s) => input = s.trim().toLowerCase(),
                decoration: const InputDecoration(labelText: 'Ключ устройства'),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Закрыть'),
          ),
          if (enabled)
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'pause'),
              child: const Text('Отключить'),
            ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, enabled ? 'now' : input),
            child: Text(enabled ? 'Обновить' : 'Подключить'),
          ),
        ],
      ),
    );
    if (!mounted || value == null) return;
    if (value == 'pause') {
      pulse?.cancel();
      pulse = null;
      soon?.cancel();
      await engine.pause();
      if (mounted)
        setState(() {
          access = '';
          status = 'Подключить';
        });
    } else if (value == 'now') {
      await exchange();
    } else if (RegExp(r'^[a-f0-9]{32}$').hasMatch(value)) {
      await exchange(value);
    } else {
      setState(() => status = 'Нужно 32 символа');
    }
  }

  int view = 0;
  bool expanded = false, ready = false;
  Map<int, String> lists = {};
  List<Item> items = [];
  final search = TextEditingController();
  final scaffold = GlobalKey<ScaffoldState>();
  final focus = FocusNode();
  static const commands = MethodChannel('myday/commands');
  VoidCallback? saveEditor;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (Platform.isMacOS) {
      commands.setMethodCallHandler((call) async {
        if (!mounted) return;
        if (call.method == 'save') {
          saveEditor?.call();
        } else if (ModalRoute.of(context)?.isCurrent == true) {
          if (call.method == 'new') edit();
          if (call.method == 'find') focus.requestFocus();
        }
      });
    }
    refresh();
    startSync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    active = state == AppLifecycleState.resumed;
    if (active) {
      refresh();
      exchange();
    }
  }

  @override
  void dispose() {
    if (Platform.isMacOS) commands.setMethodCallHandler(null);
    WidgetsBinding.instance.removeObserver(this);
    for (final motion in completing.values) {
      motion.dispose();
    }
    pulse?.cancel();
    soon?.cancel();
    search.dispose();
    focus.dispose();
    super.dispose();
  }

  Future<void> refresh() async {
    try {
      final groups = await widget.db.lists();
      final data = await widget.db.items();
      if (mounted)
        setState(() {
          if (view > 0 && !groups.containsKey(view)) {
            view = -3;
            expanded = false;
          }
          lists = groups;
          items = data;
          ready = true;
        });
    } catch (_) {
      error();
    }
  }

  void error() {
    if (mounted)
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Ошибка доступа к задачам'),
          action: SnackBarAction(label: 'Обновить', onPressed: refresh),
        ),
      );
  }

  void change(int v) {
    setState(() {
      view = v;
      expanded = false;
    });
  }

  Future<void> save(Item t, {bool follow = false}) async {
    try {
      await widget.db.save(t);
      if (mounted) changed();
      if (mounted && follow && !t.inView(view)) change(view > 0 ? t.group : -3);
      await refresh();
    } catch (_) {
      error();
    }
  }

  bool get desktop => Theme.of(context).platform == TargetPlatform.macOS;

  Future<void> edit([Item? source]) async {
    if (!ready || !ModalRoute.of(context)!.isCurrent) return;
    final draft =
        source?.copy() ??
        Item(
          group: view > 0 ? view : (lists.containsKey(1) ? 1 : unassigned),
          star: view == -1,
          date: day(),
        );
    final result = desktop
        ? await showGeneralDialog<bool>(
            context: context,
            barrierDismissible: true,
            barrierLabel: 'Закрыть',
            barrierColor: const Color(0x250e2340),
            transitionDuration: const Duration(milliseconds: 190),
            transitionBuilder: (_, a, _, child) => SlideTransition(
              position: Tween(
                begin: const Offset(1, 0),
                end: Offset.zero,
              ).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
              child: child,
            ),
            pageBuilder: (_, _, _) => Align(
              alignment: Alignment.centerRight,
              child: Material(
                color: const Color(0xfff4f7fc),
                elevation: 12,
                child: SizedBox(
                  width: 400,
                  height: double.infinity,
                  child: Editor(
                    draft,
                    lists,
                    registerSave: (save) => saveEditor = save,
                  ),
                ),
              ),
            ),
          )
        : await showModalBottomSheet<bool>(
            context: context,
            isScrollControlled: true,
            useSafeArea: true,
            backgroundColor: const Color(0xfff4f7fc),
            builder: (_) => Editor(draft, lists),
          );
    saveEditor = null;
    if (result == null || !mounted) return;
    if (result) {
      await save(draft, follow: true);
    } else {
      try {
        await widget.db.delete(draft);
        if (mounted) changed();
        await refresh();
      } catch (_) {
        error();
      }
    }
  }

  Future<void> editList([int? id]) async {
    final original = lists[id] ?? '';
    String name = original;
    final value = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) {
          final duplicate = [
            unassignedName,
            for (final entry in lists.entries)
              if (entry.key != id) entry.value,
            ...views.values,
          ].any((x) => x.toLowerCase() == name.toLowerCase());
          return AlertDialog(
            scrollable: true,
            title: Text(id == null ? 'Новый список' : 'Переименовать список'),
            content: TextFormField(
              initialValue: original,
              autofocus: true,
              maxLength: 42,
              decoration: InputDecoration(
                hintText: 'Название списка',
                errorText: duplicate ? 'Такой список уже есть' : null,
              ),
              onChanged: (s) => update(() => name = s.trim()),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Отмена'),
              ),
              FilledButton(
                onPressed: name.isEmpty || name == original || duplicate
                    ? null
                    : () => Navigator.pop(ctx, name),
                child: Text(id == null ? 'Создать' : 'Сохранить'),
              ),
            ],
          );
        },
      ),
    );
    if (value == null) return;
    try {
      if (id != null) {
        await widget.db.renameList(id, value);
        if (mounted) changed();
        await refresh();
        return;
      }
      final created = await widget.db.addList(value);
      if (mounted) changed();
      await refresh();
      if (mounted && lists.containsKey(created)) change(created);
    } catch (_) {
      error();
    }
  }

  Future<void> manageList(int id, String title, [Offset? point]) async {
    final remove = point != null
        ? await showMenu<bool>(
            context: context,
            position: RelativeRect.fromSize(
              point & Size.zero,
              MediaQuery.sizeOf(context),
            ),
            items: const [
              PopupMenuItem(value: false, child: Text('Переименовать список')),
              PopupMenuItem(
                value: true,
                child: Text(
                  'Удалить список',
                  style: TextStyle(color: Colors.red),
                ),
              ),
            ],
          )
        : await showModalBottomSheet<bool>(
            context: context,
            useSafeArea: true,
            builder: (ctx) => SafeArea(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ListTile(
                    title: Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                  ListTile(
                    leading: const Icon(Icons.edit_outlined),
                    title: const Text('Переименовать список'),
                    onTap: () => Navigator.pop(ctx, false),
                  ),
                  ListTile(
                    leading: const Icon(Icons.delete_outline),
                    iconColor: Theme.of(ctx).colorScheme.error,
                    textColor: Theme.of(ctx).colorScheme.error,
                    title: const Text('Удалить список'),
                    onTap: () => Navigator.pop(ctx, true),
                  ),
                ],
              ),
            ),
          );
    if (!mounted || remove == null) return;
    if (!remove) return editList(id);
    final count = items.where((t) => t.group == id).length;
    bool deleteTasks = false;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => AlertDialog(
          scrollable: true,
          title: Text('Удалить список «$title»?'),
          content: count == 0
              ? const Text('В списке нет задач.')
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Задач в списке с учётом выполненных — $count.'),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      title: const Text('Удалить и задачи'),
                      value: deleteTasks,
                      onChanged: (v) => update(() => deleteTasks = v!),
                    ),
                    Text(
                      deleteTasks
                          ? 'Все задачи этого списка будут удалены без возможности восстановления.'
                          : 'Задачи останутся в разделе «Все задачи» без привязки к списку.',
                    ),
                  ],
                ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Отмена'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(ctx).colorScheme.error,
              ),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(
                deleteTasks ? 'Удалить список и задачи' : 'Удалить список',
              ),
            ),
          ],
        ),
      ),
    );
    if (!mounted || confirm != true) return;
    try {
      await widget.db.deleteList(id, deleteTasks: deleteTasks);
      if (mounted) changed();
      await refresh();
    } catch (_) {
      error();
    }
  }

  Widget menuRow(int key, String title) => GestureDetector(
    onSecondaryTapUp: desktop && key > 0
        ? (e) => manageList(key, title, e.globalPosition)
        : null,
    child: ListTile(
      dense: desktop,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      onLongPress: key > 0 ? () => manageList(key, title) : null,
      selected: view == key,
      selectedTileColor: const Color(0xffe6efff),
      leading: Icon(
        key > 0 ? Icons.list : icons[-key],
        color: switch (key) {
          0 => Colors.orange,
          -1 => Colors.pinkAccent,
          -2 => Colors.deepPurple,
          -4 => Colors.teal,
          _ => blue,
        },
      ),
      title: Text(title),
      trailing: Text(
        '${items.where((t) => t.inView(key) && (key == -4 || !t.done)).length}',
      ),
      onTap: () {
        scaffold.currentState!.closeDrawer();
        change(key);
      },
    ),
  );
  Widget drawer() {
    final hits = items.where((t) => t.contains(search.text)).toList();
    final content = Material(
      color: Colors.white,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              ListTile(
                title: const Text(
                  'Задачи',
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                ),
                trailing: desktop
                    ? null
                    : CloseButton(
                        onPressed: () => scaffold.currentState!.closeDrawer(),
                      ),
              ),
              TextField(
                controller: search,
                focusNode: focus,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: desktop ? 'Поиск  ⌘F' : 'Поиск по задачам',
                  suffixIcon: desktop && search.text.isNotEmpty
                      ? IconButton(
                          onPressed: () => setState(search.clear),
                          icon: const Icon(Icons.close),
                        )
                      : null,
                  fillColor: Color(0xfff1f4f9),
                  prefixIcon: Icon(Icons.search),
                ),
              ),
              const SizedBox(height: 10),
              Expanded(
                child: ListView(
                  children: search.text.trim().isEmpty
                      ? [
                          for (final e in views.entries)
                            menuRow(e.key, e.value),
                          const Divider(),
                          const ListTile(
                            title: Text(
                              'Мои списки',
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 14,
                              ),
                            ),
                          ),
                          for (final e in lists.entries)
                            menuRow(e.key, e.value),
                        ]
                      : [
                          if (hits.isEmpty)
                            const ListTile(title: Text('Ничего не найдено')),
                          for (final t in hits)
                            ListTile(
                              leading: Icon(
                                t.done
                                    ? Icons.check_circle_outline
                                    : Icons.circle_outlined,
                              ),
                              title: Text(t.name),
                              subtitle: Text(lists[t.group] ?? unassignedName),
                              onTap: () {
                                scaffold.currentState!.closeDrawer();
                                edit(t);
                              },
                            ),
                        ],
                ),
              ),
              ListTile(
                dense: true,
                leading: Icon(
                  syncing
                      ? Icons.sync
                      : access.isEmpty
                      ? Icons.cloud_outlined
                      : Icons.cloud_done_outlined,
                  color: blue,
                ),
                title: const Text('Синхронизация'),
                subtitle: Text(syncing ? 'Обновление…' : status),
                onTap: syncing ? null : settings,
              ),
              ListTile(
                leading: const Icon(Icons.add, color: blue),
                title: const Text(
                  'Создать список',
                  style: TextStyle(color: blue),
                ),
                onTap: () {
                  scaffold.currentState!.closeDrawer();
                  editList();
                },
              ),
            ],
          ),
        ),
      ),
    );
    return desktop
        ? SizedBox(width: 264, child: content)
        : Drawer(backgroundColor: Colors.white, child: content);
  }

  Widget row(Item t) {
    final meta = [
      lists[t.group] ?? unassignedName,
      if (view != 0 && t.date.isNotEmpty)
        MaterialLocalizations.of(
          context,
        ).formatShortDate(DateTime.parse(t.date)),
      if (t.time.isNotEmpty) t.time,
      if (t.steps.isNotEmpty)
        'Шаги ${t.steps.where((s) => s.done).length}/${t.steps.length}',
    ].join(' · ');
    final motion = completing[t.id];
    return CompletionMotion(
      key: ValueKey(t.id),
      progress: motion,
      child: Card(
        color: paper,
        elevation: 0,
        margin: const EdgeInsets.only(bottom: 5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: InkWell(
          onTap: () => edit(t),
          child: Row(
            children: [
              IconButton(
                tooltip: t.done ? 'Вернуть в работу' : 'Выполнить',
                onPressed: () => toggle(t),
                icon: motion != null
                    ? BouncingCheck(motion, blue)
                    : Icon(
                        t.done ? Icons.check_circle : Icons.circle_outlined,
                        color: t.done ? blue : Colors.blueGrey,
                      ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t.name,
                        style: TextStyle(
                          fontWeight: FontWeight.w500,
                          fontSize: 16,
                          decoration: t.done
                              ? TextDecoration.lineThrough
                              : null,
                          color: t.done || motion != null
                              ? Colors.grey
                              : const Color(0xff1c2941),
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        meta,
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xff566680),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Важное',
                onPressed: () => save(t.copy()..star = !t.star),
                icon: Icon(
                  t.star ? Icons.star : Icons.star_border,
                  color: t.star ? blue : Colors.blueGrey,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final all = items.where((t) => t.inView(view));
    bool isDone(Item t) => t.done && !completing.containsKey(t.id);
    final left = all.where((t) => !isDone(t)).toList(),
        done = all.where(isDone).toList();
    final visible = view == -4 ? done : left;
    const white = TextStyle(color: Colors.white);
    final wide = desktop;
    final page = Scaffold(
      key: scaffold,
      drawer: wide ? null : drawer(),
      onDrawerChanged: (open) {
        if (!open) {
          focus.unfocus();
          setState(search.clear);
        }
      },
      body: Row(
        children: [
          if (wide) drawer(),
          Expanded(
            child: CustomPaint(
              painter: const Landscape(),
              child: SafeArea(
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Row(
                        children: [
                          if (!wide)
                            IconButton(
                              tooltip: 'Списки',
                              color: Colors.white,
                              onPressed: () =>
                                  scaffold.currentState!.openDrawer(),
                              icon: const Icon(Icons.menu),
                            ),
                          const Spacer(),
                          Text(
                            view == -4
                                ? 'Выполнено · ${done.length}'
                                : '${left.length} в работе',
                            style: white,
                          ),
                          if (wide)
                            const SizedBox(width: 18, height: 46)
                          else
                            IconButton(
                              tooltip: 'Поиск',
                              color: Colors.white,
                              onPressed: () {
                                scaffold.currentState!.openDrawer();
                                focus.requestFocus();
                              },
                              icon: const Icon(Icons.search),
                            ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: ListView(
                        key: ValueKey(view),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(8, 10, 8, 22),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  views[view] ?? lists[view] ?? '',
                                  style: white.copyWith(
                                    fontSize: 32,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                if (view == 0)
                                  Text(
                                    MaterialLocalizations.of(
                                      context,
                                    ).formatFullDate(DateTime.now()),
                                    style: white,
                                  ),
                              ],
                            ),
                          ),
                          if (!ready)
                            const Center(child: CircularProgressIndicator())
                          else if (visible.isEmpty)
                            Card(
                              color: paper,
                              child: Padding(
                                padding: const EdgeInsets.all(24),
                                child: Text(
                                  view == 0
                                      ? (done.isEmpty
                                            ? 'Добавьте первую задачу на сегодня'
                                            : 'На сегодня всё готово')
                                      : 'Здесь пока нет задач',
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            ),
                          ...visible.map(row),
                          if (view != -4 && done.isNotEmpty) ...[
                            Align(
                              alignment: Alignment.centerLeft,
                              child: TextButton.icon(
                                style: TextButton.styleFrom(
                                  backgroundColor: paper,
                                ),
                                onPressed: () =>
                                    setState(() => expanded = !expanded),
                                icon: Icon(
                                  expanded
                                      ? Icons.expand_more
                                      : Icons.chevron_right,
                                ),
                                label: Text('Выполнено · ${done.length}'),
                              ),
                            ),
                            if (expanded) ...done.map(row),
                          ],
                        ],
                      ),
                    ),
                    if (view != -4)
                      Padding(
                        padding: const EdgeInsets.all(14),
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: paper,
                            foregroundColor: blue,
                            minimumSize: const Size.fromHeight(52),
                            alignment: Alignment.centerLeft,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          onPressed: ready ? () => edit() : null,
                          icon: const Icon(Icons.add),
                          label: Text(
                            wide ? 'Добавить задачу     ⌘N' : 'Добавить задачу',
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
    if (!wide) return page;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyN, meta: true): () =>
            edit(),
        const SingleActivator(LogicalKeyboardKey.keyF, meta: true): () =>
            focus.requestFocus(),
        const SingleActivator(LogicalKeyboardKey.escape): () {
          setState(search.clear);
          focus.unfocus();
        },
      },
      child: Focus(autofocus: true, child: page),
    );
  }
}
