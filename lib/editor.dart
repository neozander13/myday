import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'store.dart';

class Editor extends StatefulWidget {
  final Item draft;
  final Map<int, String> lists;
  final ValueChanged<VoidCallback>? registerSave;
  const Editor(this.draft, this.lists, {super.key, this.registerSave});
  @override
  State<Editor> createState() => _EditorState();
}

class _EditorState extends State<Editor> {
  Item get t => widget.draft;
  late final title = TextEditingController(text: t.name);
  final next = TextEditingController();
  late bool details = t.id != null;
  bool invalid = false;
  @override
  void initState() {
    super.initState();
    widget.registerSave?.call(() {
      if (mounted && ModalRoute.of(context)?.isCurrent == true) finish();
    });
  }

  @override
  void dispose() {
    title.dispose();
    next.dispose();
    super.dispose();
  }

  void setDate(String value) => setState(() {
    t.date = value;
    if (value.isEmpty) t.time = '';
  });
  Future<void> calendar() async {
    final d = await showDatePicker(
      context: context,
      initialDate: DateTime.tryParse(t.date) ?? DateTime.now(),
      firstDate: DateTime(1900),
      lastDate: DateTime(2200),
    );
    if (d != null && mounted) setDate(d.toIso8601String().substring(0, 10));
  }

  Future<void> clock() async {
    final d = await showTimePicker(
      context: context,
      initialTime: t.time.isEmpty
          ? TimeOfDay.now()
          : TimeOfDay(
              hour: int.parse(t.time.substring(0, 2)),
              minute: int.parse(t.time.substring(3)),
            ),
    );
    if (d != null && mounted)
      setState(
        () => t.time =
            '${d.hour.toString().padLeft(2, "0")}:${d.minute.toString().padLeft(2, "0")}',
      );
  }

  void addStep() {
    if (next.text.trim().isEmpty) return;
    setState(() {
      t.steps.add((name: next.text.trim(), done: false));
      next.clear();
    });
  }

  void finish() {
    if (title.text.trim().isEmpty) {
      setState(() => invalid = true);
      return;
    }
    t.name = title.text.trim();
    addStep();
    t.steps.removeWhere((s) => s.name.trim().isEmpty);
    Navigator.pop(context, true);
  }

  Future<void> remove() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Удалить задачу?'),
        content: Text(t.name, maxLines: 3, overflow: TextOverflow.ellipsis),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Отмена'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Удалить', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (yes == true && mounted) Navigator.pop(context, false);
  }

  Widget preset(String label, String date) => ChoiceChip(
    label: Text(label),
    showCheckmark: false,
    selected: t.date == date,
    onSelected: (_) => setDate(date),
  );
  Widget step(int i) {
    final s = t.steps[i];
    return Material(
      key: ValueKey('step-$i'),
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: Row(
        children: [
          Checkbox(
            value: s.done,
            onChanged: (_) =>
                setState(() => t.steps[i] = (name: s.name, done: !s.done)),
          ),
          Expanded(
            child: TextFormField(
              initialValue: s.name,
              decoration: const InputDecoration(
                filled: false,
                border: InputBorder.none,
                contentPadding: EdgeInsets.symmetric(vertical: 16),
              ),
              onChanged: (v) => t.steps[i] = (name: v, done: t.steps[i].done),
              style: TextStyle(
                decoration: s.done ? TextDecoration.lineThrough : null,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Убрать шаг',
            onPressed: () => setState(() => t.steps.removeAt(i)),
            icon: const Icon(Icons.close),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isNew = t.id == null;
    final desktop = Theme.of(context).platform == TargetPlatform.macOS;
    final content = Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Column(
            mainAxisSize: desktop ? MainAxisSize.max : MainAxisSize.min,
            children: [
              Flexible(
                fit: desktop ? FlexFit.tight : FlexFit.loose,
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              isNew ? 'Новая задача' : 'Карточка задачи',
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const CloseButton(),
                        ],
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: title,
                        autofocus: isNew || desktop,
                        textCapitalization: TextCapitalization.sentences,
                        onSubmitted: (_) => finish(),
                        decoration: InputDecoration(
                          hintText: 'Что нужно сделать?',
                          errorText: invalid ? 'Введите название' : null,
                          suffixIcon: IconButton(
                            tooltip: 'Важное',
                            onPressed: () => setState(() => t.star = !t.star),
                            icon: Icon(
                              t.star ? Icons.star : Icons.star_border,
                              color: Colors.blue,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        children: [
                          preset('Сегодня', day()),
                          preset('Завтра', day(1)),
                          preset('Без даты', ''),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: TextButton.icon(
                              onPressed: calendar,
                              icon: const Icon(Icons.event),
                              label: Text(
                                t.date.isEmpty
                                    ? 'Дата'
                                    : t.date.split('-').reversed.join('.'),
                              ),
                            ),
                          ),
                          Expanded(
                            child: TextButton.icon(
                              onPressed: t.date.isEmpty ? null : clock,
                              icon: const Icon(Icons.schedule),
                              label: Text(t.time.isEmpty ? 'Время' : t.time),
                            ),
                          ),
                          if (t.time.isNotEmpty)
                            IconButton(
                              tooltip: 'Очистить время',
                              onPressed: () => setState(() => t.time = ''),
                              icon: const Icon(Icons.close),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      const Padding(
                        padding: EdgeInsets.only(left: 4, bottom: 6),
                        child: Text(
                          'Список',
                          style: TextStyle(
                            fontSize: 13,
                            color: Color(0xff566680),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      DropdownButtonFormField<int>(
                        isExpanded: true,
                        initialValue: t.group,
                        decoration: const InputDecoration(),
                        items: [
                          const DropdownMenuItem<int>(
                            value: unassigned,
                            child: Text(unassignedName),
                          ),
                          for (final e in widget.lists.entries)
                            DropdownMenuItem(
                              value: e.key,
                              child: Text(
                                e.value,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: (v) => t.group = v!,
                      ),
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          alignment: Alignment.centerLeft,
                        ),
                        onPressed: () => setState(() => details = !details),
                        icon: Icon(
                          details ? Icons.expand_more : Icons.chevron_right,
                        ),
                        label: const Text('Шаги и заметка'),
                      ),
                      Offstage(
                        offstage: !details,
                        child: Column(
                          children: [
                            KeyedSubtree(
                              key: ValueKey(t.steps.length),
                              child: Column(
                                children: [
                                  for (int i = 0; i < t.steps.length; i++) ...[
                                    step(i),
                                    const SizedBox(height: 10),
                                  ],
                                ],
                              ),
                            ),
                            TextField(
                              controller: next,
                              onSubmitted: (_) => addStep(),
                              decoration: InputDecoration(
                                hintText: 'Добавить шаг',
                                suffixIcon: IconButton(
                                  tooltip: 'Добавить шаг',
                                  onPressed: addStep,
                                  icon: const Icon(Icons.add),
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            TextFormField(
                              initialValue: t.note,
                              minLines: 2,
                              maxLines: 6,
                              decoration: const InputDecoration(
                                hintText: 'Заметка',
                              ),
                              onChanged: (s) => t.note = s,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  if (!isNew)
                    IconButton(
                      tooltip: 'Удалить задачу',
                      onPressed: remove,
                      icon: const Icon(Icons.delete_outline, color: Colors.red),
                    ),
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                        backgroundColor: const Color(0xff2b60c5),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: finish,
                      child: Text(isNew ? 'Добавить задачу' : 'Сохранить'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (!desktop) return content;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyS, meta: true): finish,
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            Navigator.pop(context),
      },
      child: Focus(autofocus: true, child: content),
    );
  }
}
