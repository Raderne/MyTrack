// The Desk Breaks pages: the Breaks tab (Today / Moves / Schedule) and its pieces of the Today feed and You.
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';

import '../core/module.dart';
import '../core/ph.dart';
import '../core/system.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import 'logic.dart';
import 'screens.dart';
import 'store.dart';

/// Shown while full-screen reminders are on but Android blocks them (Android 14+ asks per app); tapping opens the switch.
List<Widget> _fullScreenBlocked() => desk.prefs['fullScreen'] == 1 && !fullScreenOk.value
    ? [
        Card2(
          onTap: askFullScreen,
          child: Row(
            children: [
              const Icon(Ph.alarm, size: 20, color: fail),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Allow full-screen reminders', style: ts(13.5, w: w5)),
                    Text(
                      'Android is showing them as a plain notification. Tap, then switch on MyTrack.',
                      style: ts(11.5, c: n500),
                    ),
                  ],
                ),
              ),
              const Icon(Ph.caretRight, size: 14, color: n500),
            ],
          ),
        ),
        const SizedBox(height: 16),
      ]
    : [];

IconData areaIcon(Move m) => m.timed ? Ph.personSimpleTaiChi : (m.area == 'Core' ? Ph.barbell : Ph.personSimple);

/// Which part of the Breaks tab is showing. Kept here so it survives rebuilds and Today's links can pick one.
final breaksView = ValueNotifier(0);

/// The Breaks tab: a header with the pause button, a Today / Moves / Schedule switch, and that part's page.
class BreaksPage extends StatelessWidget {
  const BreaksPage({super.key});
  @override
  Widget build(BuildContext context) {
    final paused = desk.paused, s = desk.sched, view = breaksView.value;
    return page([
      pageTitle(
        'Every ${s.every} min · ${hm(s.start)}–${hm(s.end)}',
        'Breaks',
        trailing: SizedBox.square(
          dimension: 40,
          child: IconButton.outlined(
            tooltip: paused ? 'Resume reminders' : 'Pause reminders until tomorrow',
            onPressed: desk.togglePause,
            style: IconButton.styleFrom(
              side: BorderSide(color: paused ? accent : divider),
              foregroundColor: paused ? a300 : text,
            ),
            icon: Icon(paused ? Ph.play : Ph.pause, size: 18),
          ),
        ),
      ),
      Container(
        padding: const EdgeInsets.all(4),
        margin: const EdgeInsets.only(bottom: 16),
        decoration: BoxDecoration(
          color: surface,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: n800),
        ),
        child: Row(
          children: [
            for (final (i, l) in ['Today', 'Moves', 'Schedule'].indexed)
              Expanded(
                child: Semantics(
                  selected: view == i,
                  button: true,
                  child: Material(
                    color: view == i ? a900 : Colors.transparent,
                    shape: StadiumBorder(side: BorderSide(color: view == i ? accent : Colors.transparent)),
                    child: InkWell(
                      customBorder: const StadiumBorder(),
                      onTap: () => breaksView.value = i,
                      child: SizedBox(
                        height: 34,
                        child: Center(
                          child: Text(
                            l,
                            style: ts(13, w: w5, c: view == i ? a200 : n400),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
      ...switch (view) {
        1 => _moves(context),
        2 => _schedule(context),
        _ => _today(context),
      },
    ]);
  }
}

Widget _tile(Widget value, String label) => Expanded(
  child: Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: surface,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: n800),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        value,
        const SizedBox(height: 2),
        Text(label, style: ts(11.5, c: n500)),
      ],
    ),
  ),
);

/// The next break: countdown ring, its moves and Start. [ring] is the ring's size; Today's feed uses a smaller one.
Widget nextBreak(BuildContext context, {double ring = 112}) {
  final v = desk.today, next = v.next, paused = desk.paused;
  final nextMoves = next == null
      ? movesFor(desk.moves, DateTime.now(), v.slots.length, v.sched.perBreak)
      : v.movesOf(next);
  final big = ring >= 100;
  return Container(
    padding: EdgeInsets.symmetric(horizontal: 16, vertical: big ? 18 : 14),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: n800),
      gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [a900, surface]),
    ),
    child: Row(
      children: [
        SizedBox.square(
          dimension: ring,
          child: Stack(
            alignment: Alignment.center,
            children: [
              SizedBox.expand(
                child: CircularProgressIndicator(
                  value: paused ? 0 : v.pct,
                  strokeWidth: big ? 6 : 5,
                  strokeCap: StrokeCap.round,
                  color: accent,
                  backgroundColor: n800,
                ),
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    paused
                        ? 'Paused'
                        : next == null
                        ? 'Done'
                        : countdown(next.at.millisecondsSinceEpoch - v.now),
                    style: ts(
                      paused || next == null ? (big ? 18 : 14) : (big ? 24 : 17),
                      w: w5,
                      ls: -0.02,
                    ).copyWith(fontFeatures: tabular),
                  ),
                  if (big)
                    Text(
                      paused
                          ? 'until tomorrow'
                          : next == null
                          ? 'for today'
                          : 'until break',
                      style: ts(11, c: n400),
                    ),
                ],
              ),
            ],
          ),
        ),
        SizedBox(width: big ? 18 : 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                next == null ? 'NO MORE BREAKS TODAY' : '${big ? 'UP NEXT' : 'NEXT BREAK'} · ${clock(next.at)}',
                style: ts(11, c: n400, ls: 0.07),
              ),
              const SizedBox(height: 6),
              Text(moveList(nextMoves), style: ts(big ? 16 : 15, w: w5)),
              if (big) ...[
                const SizedBox(height: 6),
                Text('${aboutMin(nextMoves)} · no equipment', style: ts(12, c: n300, h: 1.4)),
              ],
              const SizedBox(height: 10),
              Primary(
                next == null ? 'Move anyway' : 'Start now',
                icon: Ph.play,
                h: 36,
                fs: 13,
                onTap: nextMoves.isEmpty
                    ? null
                    : () => startBreak(context, next?.at.millisecondsSinceEpoch ?? v.now, nextMoves),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// Desk Breaks' pieces of the Today feed: the next break up top, today's breaks as a strip further down.
/// [more] opens the Breaks tab.
List<(TodayRank, Widget)> breaksToday(BuildContext context, VoidCallback more) {
  final v = desk.today;
  return [
    (TodayRank.now, nextBreak(context, ring: 76)),
    (
      TodayRank.main,
      sectionHead(
        'Breaks today',
        trailing: v.slots.isEmpty
            ? 'Not a work day'
            : '${v.taken} of ${v.slots.length} · ${(v.movingSecs / 60).round()} min moving',
        onTap: more,
      ),
    ),
    if (v.slots.isNotEmpty)
      (
        TodayRank.main,
        Row(
          children: [
            for (final (k, s) in v.slots.indexed) ...[
              if (k > 0) const SizedBox(width: 6),
              Expanded(
                child: Tooltip(
                  message: '${clock(s.at)} · ${s.state.name}',
                  child: Column(
                    children: [
                      Container(
                        height: 28,
                        decoration: BoxDecoration(
                          color: switch (s.state) {
                            SlotState.done => accent,
                            SlotState.next => a900,
                            _ => Colors.transparent,
                          },
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: switch (s.state) {
                              SlotState.done => accent,
                              SlotState.skipped => fail,
                              SlotState.next => a300,
                              _ => n700,
                            },
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      FittedBox(
                        child: Text(
                          clock(s.at),
                          style: ts(10, c: n500).copyWith(fontFeatures: tabular),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
  ];
}

/// Desk Breaks' stats on You: breaks per day this week, minutes moving and the streak.
List<Widget> breaksStats(BuildContext context) {
  final t = DateTime.now();
  final week = [
    for (var i = 0; i < 7; i++)
      desk.log.where(
        (b) =>
            b.done &&
            dayNo(DateTime.fromMillisecondsSinceEpoch(b.at)) ==
                dayNo(DateTime(t.year, t.month, t.day - t.weekday + 1 + i)),
      ),
  ];
  final most = week.fold(1, (n, d) => d.length > n ? d.length : n), total = week.fold(0, (n, d) => n + d.length);
  final mins = (week.fold(0, (n, d) => n + d.fold(0, (m, b) => m + b.secs)) / 60).round();
  Widget num(String n, String l, Color c) => Text.rich(
    TextSpan(
      children: [
        TextSpan(
          text: n,
          style: ts(16, w: w5, c: c),
        ),
        TextSpan(text: ' $l'),
      ],
    ),
    style: ts(12, c: n400),
  );
  return [
    Card2(
      pad: const EdgeInsets.all(16),
      child: Column(
        children: [
          SizedBox(
            height: 96,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < 7; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Container(
                          height: week[i].isEmpty ? 4 : 70 * week[i].length / most,
                          decoration: BoxDecoration(
                            color: week[i].isEmpty ? n800 : accent,
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(weekdays[i][0], style: ts(10.5, c: n500)),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 12,
            runSpacing: 6,
            children: [
              num('$total', total == 1 ? 'break this week' : 'breaks this week', a300),
              num('$mins', 'min moving', text),
              num('${desk.today.streak}', 'day streak', text),
            ],
          ),
        ],
      ),
    ),
  ];
}

/// Desk Breaks' settings on You: how a reminder behaves. When reminders come is Schedule, in the Breaks tab.
List<Widget> breaksSettings(BuildContext context) {
  final p = desk.prefs;
  Widget toggle(String key, String l, String sub) => Semantics(
    toggled: p[key] == 1,
    child: InkWell(
      onTap: () => desk.setPref(key, p[key] == 1 ? 0 : 1),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l, style: ts(13.5, w: w5)),
                  Text(sub, style: ts(11.5, c: n500)),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Toggle(p[key] == 1),
          ],
        ),
      ),
    ),
  );
  const rule = Divider(height: 1, color: Color(0x14E9E9ED));
  return [
    ..._fullScreenBlocked(),
    Card2(
      pad: const EdgeInsets.symmetric(horizontal: 14),
      child: Column(
        children: [
          toggle('vibrate', 'Vibrate with reminder', 'Gentle buzz, no sound'),
          rule,
          toggle('repeat', 'Repeat if ignored', 'Nudge again after 5 min, once'),
          rule,
          toggle('fullScreen', 'Full-screen reminder', 'Shows over the lock screen, like an alarm'),
          rule,
          toggle('beeps', 'Countdown beeps', 'Last 3 seconds of a hold or get-ready, on media volume'),
        ],
      ),
    ),
  ];
}

List<Widget> _today(BuildContext context) {
  final v = desk.today, s = v.sched;
  final big = ts(22, w: w5).copyWith(fontFeatures: tabular);
  return [
    ..._fullScreenBlocked(),
    nextBreak(context),
    const SizedBox(height: 16),
    Row(
      children: [
        _tile(
          Text(v.slots.isEmpty ? '${v.taken}' : '${v.taken}/${v.slots.length}', style: big.copyWith(color: a300)),
          'breaks taken',
        ),
        const SizedBox(width: 10),
        _tile(Text('${(v.movingSecs / 60).round()} min', style: big), 'moving today'),
        const SizedBox(width: 10),
        _tile(
          Row(
            children: [
              const Icon(PhFill.flame, size: 14, color: accent),
              const SizedBox(width: 4),
              Text('${v.streak}', style: big),
            ],
          ),
          'day streak',
        ),
      ],
    ),
    const SizedBox(height: 16),
    Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text('Schedule', style: ts(12, w: w5)),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            'every ${s.every} min · ${hm(s.start)}–${hm(s.end)}',
            style: ts(11.5, c: n500),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    ),
    const SizedBox(height: 10),
    if (v.slots.isEmpty)
      Text('No breaks today — it isn\'t one of your work days.', style: ts(13, c: n500))
    else
      Card2(
        pad: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        child: Column(
          children: [
            for (final (k, slot) in v.slots.indexed) ...[
              if (k > 0) const Divider(height: 1, color: Color(0x14E9E9ED)),
              _slotRow(context, v, slot),
            ],
          ],
        ),
      ),
  ];
}

Widget _slotRow(BuildContext context, DayView v, Slot slot) {
  final st = slot.state;
  final (dotBg, dotEdge, label, stateC, state) = switch (st) {
    SlotState.done => (accent, accent, n400, n500, 'Done'),
    SlotState.skipped => (Colors.transparent, fail, n400, fail, 'Skipped'),
    SlotState.missed => (Colors.transparent, n700, n500, n500, 'Missed'),
    SlotState.next => (
      a900,
      accent,
      text,
      a300,
      slot.at.millisecondsSinceEpoch <= v.now
          ? 'Now'
          : 'In ${((slot.at.millisecondsSinceEpoch - v.now) / minute).ceil()} min',
    ),
    SlotState.later => (Colors.transparent, n700, n300, n500, ''),
  };
  return InkWell(
    onTap: st == SlotState.done ? null : () => startBreak(context, slot.at.millisecondsSinceEpoch, v.movesOf(slot)),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          SizedBox(
            width: 44,
            child: Text(
              clock(slot.at),
              style: ts(13, c: n400).copyWith(fontFeatures: tabular),
            ),
          ),
          Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(
              color: dotBg,
              shape: BoxShape.circle,
              border: Border.all(color: dotEdge),
            ),
            child: st == SlotState.done ? const Icon(Ph.check, size: 12, color: bg) : null,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              v.movesOf(slot).map((m) => m.name).join(' · '),
              style: ts(13.5, c: label),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          Text(state, style: ts(11.5, c: stateC)),
        ],
      ),
    ),
  );
}

List<Widget> _moves(BuildContext context) {
  final on = desk.moves.where((m) => m.on).length;
  return [
    Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(color: a900, borderRadius: BorderRadius.circular(14)),
      child: Text(
        '$on in rotation · ${desk.sched.perBreak} per break, always in this order. '
        'Drag ⋮⋮ to reorder, tap a move to change it.',
        style: ts(12, c: a200, h: 1.5),
      ),
    ),
    ReorderableListView(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      buildDefaultDragHandles: false,
      onReorderItem: desk.reorder,
      proxyDecorator: (child, _, _) => Material(color: Colors.transparent, child: child),
      children: [
        for (final (i, m) in desk.moves.indexed)
          Padding(
            key: ValueKey(m.id),
            padding: const EdgeInsets.only(bottom: 10),
            child: Card2(
              pad: const EdgeInsets.fromLTRB(6, 12, 4, 12),
              onTap: () => editMove(context, m),
              child: Row(
                children: [
                  SizedBox(
                    width: 22,
                    child: Text(
                      '${i + 1}',
                      textAlign: TextAlign.center,
                      style: ts(12, w: w5, c: m.on ? a300 : n600).copyWith(fontFeatures: tabular),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(color: m.on ? a900 : n900, borderRadius: BorderRadius.circular(12)),
                    child: Icon(areaIcon(m), size: 20, color: m.on ? a300 : n500),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          m.name,
                          style: ts(14, w: w5, c: m.on ? text : n400),
                        ),
                        const SizedBox(height: 1),
                        Text('${m.area} · ${m.amountText}', style: ts(11.5, c: n500)),
                      ],
                    ),
                  ),
                  Semantics(
                    label: 'In rotation',
                    toggled: m.on,
                    child: GestureDetector(
                      onTap: () => desk.saveMove(m.copy(on: !m.on)),
                      child: Padding(padding: const EdgeInsets.all(6), child: Toggle(m.on)),
                    ),
                  ),
                  ReorderableDragStartListener(
                    index: i,
                    child: const Padding(
                      padding: EdgeInsets.all(8),
                      child: Icon(Icons.drag_indicator, size: 20, color: n500, semanticLabel: 'Drag to reorder'),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    ),
    Material(
      color: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: n700),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => editMove(context, null),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: n700),
                ),
                child: const Icon(Ph.plus, size: 18, color: n400),
              ),
              const SizedBox(width: 12),
              Text(
                'Add a move',
                style: ts(14, w: w5, c: n400),
              ),
            ],
          ),
        ),
      ),
    ),
  ];
}

Future<void> _range(BuildContext context, String a, String b, String help) async {
  TimeOfDay t(int m) => TimeOfDay(hour: m ~/ 60, minute: m % 60);
  final from = await showTimePicker(context: context, initialTime: t(desk.prefs[a]!), helpText: '$help starts');
  if (from == null || !context.mounted) return;
  final to = await showTimePicker(context: context, initialTime: t(desk.prefs[b]!), helpText: '$help ends');
  if (to == null) return;
  final f = from.hour * 60 + from.minute, e = to.hour * 60 + to.minute;
  if (e <= f) return;
  await desk.setPref(a, f);
  await desk.setPref(b, e);
}

/// A sheet picking pref [key] from [values], each shown as [label] gives it.
void _choose(BuildContext context, String title, String key, List<int> values, String Function(int) label) =>
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: surface,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: ts(16, w: w5)),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final n in values)
                    Pill(
                      label(n),
                      on: desk.prefs[key] == n,
                      px: 18,
                      onTap: () {
                        desk.setPref(key, n);
                        Navigator.pop(c);
                      },
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );

String _readyText(int s) => s == 0 ? 'Off' : '$s s';

List<Widget> _schedule(BuildContext context) {
  final s = desk.sched;
  final per = movesFor(desk.moves, DateTime.now(), 0, s.perBreak);
  Widget label(String t) => Padding(
    padding: const EdgeInsets.only(top: 16, bottom: 8),
    child: Text(t, style: ts(12, w: w5)),
  );
  Widget row(String l, String sub, String value, VoidCallback onTap) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 13),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l, style: ts(13.5, w: w5)),
                Text(sub, style: ts(11.5, c: n500)),
              ],
            ),
          ),
          Text(
            value,
            style: ts(13.5, c: a300).copyWith(fontFeatures: tabular),
          ),
          const SizedBox(width: 8),
          const Icon(Ph.caretRight, size: 14, color: n500),
        ],
      ),
    ),
  );
  const rule = Divider(height: 1, color: Color(0x14E9E9ED));
  return [
    Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(color: a900, borderRadius: BorderRadius.circular(14)),
      child: Text(schedSummary(s), style: ts(12, c: a200, h: 1.5)),
    ),
    label('Remind me every'),
    Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final m in [if (kDebugMode) 2, 30, 45, 50, 60, 90]) // 2: debug builds only, to test reminders
          Pill('$m min', on: s.every == m, onTap: () => desk.setPref('every', m)),
      ],
    ),
    label('Work days'),
    Row(
      children: [
        for (var i = 0; i < 7; i++) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(
            child: Semantics(
              label: weekdays[i],
              child: Pill(
                weekdays[i][0],
                on: s.days >> i & 1 == 1,
                h: 40,
                px: 0,
                onTap: () => desk.setPref('days', s.days ^ (1 << i)),
              ),
            ),
          ),
        ],
      ],
    ),
    const SizedBox(height: 16),
    Card2(
      pad: const EdgeInsets.symmetric(horizontal: 14),
      child: Column(
        children: [
          row(
            'Working hours',
            'No reminders outside these',
            '${hm(s.start)} – ${hm(s.end)}',
            () => _range(context, 'start', 'end', 'Work'),
          ),
          rule,
          row(
            'Lunch pause',
            'Quiet during this window',
            '${hm(s.lunchStart)} – ${hm(s.lunchEnd)}',
            () => _range(context, 'lunchStart', 'lunchEnd', 'Lunch'),
          ),
          rule,
          row(
            'Moves per break',
            'Picked from your rotation',
            '${s.perBreak} · ${aboutMin(per).toLowerCase()}',
            () => _choose(context, 'Moves per break', 'perBreak', [1, 2, 3, 4, 5], (n) => '$n'),
          ),
          rule,
          row(
            'Get ready between moves',
            'A countdown to get into position',
            _readyText(desk.prefs['getReady']!),
            () => _choose(context, 'Get ready between moves', 'getReady', [0, 5, 10, 15, 20, 30], _readyText),
          ),
        ],
      ),
    ),
  ];
}
