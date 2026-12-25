import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/format.dart';
import '../core/ph.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import 'icons.dart';
import 'logic.dart';
import 'store.dart';
import 'wick.dart';

void openDetail(BuildContext context, int id) => Navigator.push(context, MaterialPageRoute(builder: (_) => Detail(id)));

void openAdd(BuildContext context) => Navigator.push(context, MaterialPageRoute(builder: (_) => const AddHabit()));

class Detail extends StatelessWidget {
  const Detail(this.id, {super.key});
  final int id;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: surface,
    body: ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final v = store.view(id);
        if (v == null) return const SizedBox();
        final n = v.ints.length; // the first entry only starts the clock
        return BlockPage(
          top: lilac.field,
          head: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              topBar(
                context,
                Ph.caretLeft,
                v.habit.name,
                RoundButton(Ph.trash, 'Delete habit', () => deleteHabit(context, v.habit), quiet: true),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 10, 24, 26),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Big(fmt(v.el), size: 112),
                    const SizedBox(height: 14),
                    Text(v.statusText, style: ts(19, w: w7)),
                    if (v.target != null) ...[const SizedBox(height: 12), Bar(v.pct, h: 20)],
                    if (v.ints.isNotEmpty) ...[
                      const SizedBox(height: 24),
                      Text('Your last gaps', style: ts(17, w: w7)),
                      const SizedBox(height: 8),
                      _Bars(v),
                    ],
                  ],
                ),
              ),
            ],
          ),
          blocks: [
            Block.sheet(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 12,
                    children: [
                      Text('History', style: ts(20, w: w8, ls: -0.01)),
                      Text('${plural(n, 'slip')}, ${v.streak} in a row', style: ts(16, w: w6)),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (v.ints.isEmpty)
                    Text('Your finished gaps show up here.', style: ts(16, c: n500))
                  else
                    lined([for (var i = v.ints.length - 1; i >= max(0, v.ints.length - 8); i--) _HistoryRow(v, i)]),
                ],
              ),
            ),
          ],
          bottom: Primary('I did it, log a slip', icon: Ph.handPalm, onTap: () => logSlip(context, id)),
        );
      },
    ),
  );
}

Future<void> deleteHabit(BuildContext context, Habit h) async {
  final ok = await confirm(
    context,
    'Delete ${h.name}?',
    'The habit and all its gaps are deleted. This cannot be undone.',
    'Delete',
  );
  if (!ok || !context.mounted) return;
  Navigator.pop(context);
  await store.deleteHabit(h.id);
}

/// The last 6 finished gaps and the running one with its flame, each with its length and the day it ended. Bright: it beat its bar.
class _Bars extends StatelessWidget {
  const _Bars(this.v);
  final HabitView v;
  @override
  Widget build(BuildContext context) {
    final ints = v.ints, bars = v.bars, start = max(0, ints.length - 6);
    final top = [v.el, ...ints.sublist(start), 1].reduce(max);
    Widget cell(String len, int ms, String day, Color c, {Widget? on}) => Expanded(
      child: Column(
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(len, style: ts(13, w: w6)),
          ),
          if (on == null) const SizedBox(height: 6) else on,
          Container(
            height: max(8, 128 * ms / top),
            decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(10)),
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(day, style: ts(13, w: w6)),
          ),
        ],
      ),
    );
    DateTime end(int i) => DateTime.fromMillisecondsSinceEpoch(v.habit.slips[i + 1]);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      spacing: 6,
      children: [
        for (var i = start; i < ints.length; i++)
          cell(
            fmt(ints[i]).replaceFirst(RegExp(r' 0+[hms]$'), ''),
            ints[i],
            // The month once, then again only when it changes.
            i == start || end(i).month != end(i - 1).month ? shortDate(end(i)) : '${end(i).day}',
            bars[i] == null || ints[i] > bars[i]! ? lilac.bright : lilac.mid,
          ),
        cell(fmt(v.el), v.el, 'Now', text, on: Drawn.flame()),
      ],
    );
  }
}

class _HistoryRow extends StatelessWidget {
  const _HistoryRow(this.v, this.i);
  final HabitView v;
  final int i;
  @override
  Widget build(BuildContext context) {
    final len = v.ints[i], bar = v.bars[i], at = DateTime.fromMillisecondsSinceEpoch(v.habit.slips[i + 1]);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 13),
      child: Row(
        children: [
          SizedBox(
            width: 84,
            child: Text(fmt(len), style: ts(16, w: w8)),
          ),
          Expanded(
            child: Text('${weekdays[at.weekday - 1].substring(0, 3)}, ${shortDate(at)}', style: ts(16, c: n500)),
          ),
          Text(switch (bar) {
            null => 'First',
            _ when len > bar => '${fmt(len - bar)} longer',
            _ => '${fmt(bar - len)} short',
          }, style: ts(16, w: w6, c: bar != null && len > bar ? lilac.bright : text)),
        ],
      ),
    );
  }
}

// ——— log sheet + result ———

const _triggers = ['Stress', 'Boredom', 'Social', 'After a meal', 'Tired', 'Autopilot'];

Future<void> logSlip(BuildContext context, int id) async {
  final picked = <String>{};
  final note = TextEditingController();
  final confirmed = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    // Scrolls when the keyboard leaves too little room for the whole sheet.
    builder: (c) => SingleChildScrollView(
      child: Padding(
        padding: EdgeInsets.fromLTRB(24, 12, 24, 24 + MediaQuery.viewInsetsOf(c).bottom),
        child: ListenableBuilder(
          listenable: store,
          builder: (c, _) {
            final v = store.view(id)!, t = v.target;
            return StatefulBuilder(
              builder: (c, set) => Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 16),
                      decoration: BoxDecoration(color: n700, borderRadius: BorderRadius.circular(2)),
                    ),
                  ),
                  Text(v.habit.name, style: ts(17, w: w7)),
                  const SizedBox(height: 10),
                  Big(fmt(v.el), size: 72),
                  const SizedBox(height: 10),
                  Text(
                    t == null
                        ? 'Your first gap. It sets the bar.'
                        : v.beat
                        ? 'Longer than your ${v.barName}, ${fmt(t)}. This one counts.'
                        : '${fmt(t - v.el)} short of your ${v.barName}.${v.streak == 0 ? '' : ' Logging now ends your streak of ${v.streak}.'}',
                    style: ts(17, w: w6, h: 1.35, c: v.passing ? lilac.bright : text),
                  ),
                  const SizedBox(height: 18),
                  Text('What set it off? (optional)', style: ts(17, w: w7)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final t in _triggers)
                        Pill(
                          t,
                          on: picked.contains(t),
                          onTap: () => set(() => picked.contains(t) ? picked.remove(t) : picked.add(t)),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Input(note, 'Add a note', fill: bg),
                  const SizedBox(height: 18),
                  Row(
                    spacing: 8,
                    children: [
                      Expanded(
                        child: TextButton(
                          onPressed: () => Navigator.pop(c, false),
                          style: TextButton.styleFrom(
                            minimumSize: const Size.fromHeight(60),
                            textStyle: ts(17, w: w7),
                          ),
                          child: const Text('Cancel'),
                        ),
                      ),
                      Expanded(flex: 2, child: Primary('Log slip now', onTap: () => Navigator.pop(c, true))),
                    ],
                  ),
                ],
              ),
            );
          },
        ),
      ),
    ),
  );
  if (confirmed != true || !context.mounted) return;

  final v = store.view(id)!; // snapshot before the slip changes it
  if (store.prefs['haptics']!) v.passing ? HapticFeedback.lightImpact() : HapticFeedback.heavyImpact();
  await store.logSlip(id, store.now, picked.toList(), note.text.trim());
  if (context.mounted) {
    Navigator.push(context, MaterialPageRoute(fullscreenDialog: true, builder: (_) => Result(v)));
  }
}

class Result extends StatelessWidget {
  const Result(this.v, {super.key});
  final HabitView v; // the habit as it was the moment the slip was logged

  @override
  Widget build(BuildContext context) {
    final t = v.target, beat = v.beat;
    final body = t == null
        ? 'That sets the bar. The ember is still lit, and your next gap has started.'
        : beat
        ? '${fmt(v.el - t)} longer than your ${v.barName}. That makes ${v.streak} in a row.'
        : '${fmt(t - v.el)} short of your ${v.barName}. '
              '${v.streak == 0 ? '' : 'Your streak of ${v.streak} is over. '}'
              'The ember is still lit, and your next gap has started.';
    // The figures shrink on a short screen, so the words and the button keep their room.
    final z = ((MediaQuery.sizeOf(context).height - 340) / 504).clamp(.6, 1.0);
    final ground = MediaQuery.paddingOf(context).top + 280 * z;
    return Scaffold(
      body: Stack(
        children: [
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            // Dark clock and battery on the bright room.
            child: AnnotatedRegion(
              value: SystemUiOverlayStyle(statusBarIconBrightness: beat ? Brightness.dark : Brightness.light),
              child: beat ? Drawn.beat(ground, z) : Drawn.short(ground, z),
            ),
          ),
          Positioned.fill(
            top: ground + 18,
            child: Material(
              color: lilac.field,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(36)),
              clipBehavior: Clip.antiAlias,
              child: SafeArea(
                top: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(24, 32, 24, 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              t == null ? 'Your first gap' : '${beat ? 'Longer' : 'Shorter'} than your ${v.barName}',
                              style: ts(24, w: w8, ls: -0.02, h: 1.1),
                            ),
                            const SizedBox(height: 14),
                            Big(fmt(v.el), size: 104),
                            const SizedBox(height: 20),
                            Text(body, style: ts(19, w: w5, h: 1.4)),
                          ],
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
                      child: Primary('Start the next gap', onTap: () => Navigator.pop(context)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ——— add habit ———

const _ago = [('Just now', 0), ('1h ago', 1), ('3h ago', 3), ('Yesterday', 20)];

class AddHabit extends StatefulWidget {
  const AddHabit({super.key});
  @override
  State<AddHabit> createState() => _AddHabitState();
}

class _AddHabitState extends State<AddHabit> {
  final name = TextEditingController();
  var icon = 'ph-hand', ago = 0;

  @override
  void initState() {
    super.initState();
    name.addListener(() => setState(() {}));
  }

  Future<void> save() async {
    final id = await store.addHabit(name.text.trim(), icon, DateTime.now().millisecondsSinceEpoch - ago * hour);
    if (mounted) Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => Detail(id)));
  }

  @override
  Widget build(BuildContext context) {
    Widget label(String s, double top) => Padding(
      padding: EdgeInsets.only(top: top, bottom: 8),
      child: Text(s, style: ts(17, w: w7)),
    );
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            topBar(context, Ph.x, 'New habit'),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text('What do you want to do less?', style: ts(17, w: w7)),
                  ),
                  Input(name, 'e.g. Nail biting', autofocus: true),
                  label('Icon', 20),
                  GridView.count(
                    crossAxisCount: 6,
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    children: [
                      for (final MapEntry(:key, value: data) in icons.entries)
                        Material(
                          color: icon == key ? lilac.bright : surface,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(16),
                            onTap: () => setState(() => icon = key),
                            child: Icon(data, size: 24, color: icon == key ? ink : text),
                          ),
                        ),
                    ],
                  ),
                  label('When did it last happen?', 20),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [for (final (l, h) in _ago) Pill(l, on: ago == h, onTap: () => setState(() => ago = h))],
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 22),
                    child: Text(
                      'Each slip ends a gap. The next one must be longer than '
                      '${store.prefs['beatBest']! ? 'your best so far' : 'the one before'}, or your streak starts over.',
                      style: ts(16, c: n500, h: 1.45),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
              child: Primary('Start the clock', onTap: name.text.trim().isEmpty ? null : save),
            ),
          ],
        ),
      ),
    );
  }
}
