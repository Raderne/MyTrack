// The Desk Breaks tabs: Today, Moves, Schedule.
import 'package:flutter/material.dart';

import '../core/module.dart';
import '../core/ph.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import 'logic.dart';
import 'screens.dart';
import 'store.dart';

IconData areaIcon(Move m) => m.timed ? Ph.personSimpleTaiChi : (m.area == 'Core' ? Ph.barbell : Ph.personSimple);

class DeskTabs extends StatefulWidget {
  const DeskTabs({super.key});
  @override
  State<DeskTabs> createState() => _DeskTabsState();
}

class _DeskTabsState extends State<DeskTabs> {
  var tab = 0;

  @override
  Widget build(BuildContext context) {
    const nav = [
      (Ph.clock, PhFill.clock, 'Today'),
      (Ph.personSimple, PhFill.personSimple, 'Moves'),
      (Ph.calendarBlank, PhFill.calendarBlank, 'Schedule'),
    ];
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListenableBuilder(
          listenable: desk,
          // Not const, so store changes rebuild the open tab (see habits/tabs.dart).
          // ignore: prefer_const_constructors
          builder: (_, _) => [Today(), Moves(), Schedule()][tab],
        ),
      ),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: bg,
          border: Border(top: BorderSide(color: n900)),
        ),
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 10),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 62,
            child: Row(
              children: [
                for (final (i, (off, on, label)) in nav.indexed)
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => setState(() => tab = i),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(tab == i ? on : off, size: 22, color: tab == i ? a300 : n500),
                          const SizedBox(height: 3),
                          Text(
                            label,
                            style: ts(11, w: w5, c: tab == i ? a300 : n500),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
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

class Today extends StatelessWidget {
  const Today({super.key});
  @override
  Widget build(BuildContext context) {
    final v = desk.today, next = v.next, paused = desk.paused, s = v.sched;
    final nextMoves = next == null ? movesFor(desk.moves, DateTime.now(), v.slots.length, s.perBreak) : v.movesOf(next);
    final big = ts(22, w: w5).copyWith(fontFeatures: tabular);
    return page([
      Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  InkWell(
                    onTap: () => openSwitcher(context),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            '${dayLabel(DateTime.now())} · Desk breaks',
                            style: ts(12, c: n500),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 6),
                        const Icon(Ph.caretDown, size: 12, color: n500),
                      ],
                    ),
                  ),
                  Text('Today', style: ts(28, w: w5, ls: -0.02, h: 1.15)),
                ],
              ),
            ),
            SizedBox.square(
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
          ],
        ),
      ),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: n800),
          gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [a900, surface]),
        ),
        child: Row(
          children: [
            SizedBox.square(
              dimension: 112,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox.expand(
                    child: CircularProgressIndicator(
                      value: paused ? 0 : v.pct,
                      strokeWidth: 6,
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
                        style: ts(paused || next == null ? 18 : 24, w: w5, ls: -0.02).copyWith(fontFeatures: tabular),
                      ),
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
            const SizedBox(width: 18),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    next == null ? 'NO MORE BREAKS TODAY' : 'UP NEXT · ${clock(next.at)}',
                    style: ts(11, c: n400, ls: 0.07),
                  ),
                  const SizedBox(height: 6),
                  Text(moveList(nextMoves), style: ts(16, w: w5)),
                  const SizedBox(height: 6),
                  Text('${aboutMin(nextMoves)} · no equipment', style: ts(12, c: n300, h: 1.4)),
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
      ),
      const SizedBox(height: 16),
      Row(
        children: [
          _tile(Text('${v.taken}/${v.slots.length}', style: big.copyWith(color: a300)), 'breaks taken'),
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
    ]);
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
}

class Moves extends StatelessWidget {
  const Moves({super.key});
  @override
  Widget build(BuildContext context) {
    final on = desk.moves.where((m) => m.on).length;
    return page([
      pageTitle(
        'Your rotation',
        'Moves',
        trailing: SizedBox.square(
          dimension: 40,
          child: IconButton.outlined(
            tooltip: 'Add a move',
            onPressed: () => editMove(context, null),
            style: IconButton.styleFrom(
              side: const BorderSide(color: divider),
              foregroundColor: text,
            ),
            icon: const Icon(Ph.plus, size: 18),
          ),
        ),
      ),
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
    ]);
  }
}

class Schedule extends StatelessWidget {
  const Schedule({super.key});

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

  void _perBreak(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    backgroundColor: surface,
    builder: (c) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Moves per break', style: ts(16, w: w5)),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              children: [
                for (var n = 1; n <= 5; n++)
                  Pill(
                    '$n',
                    on: desk.prefs['perBreak'] == n,
                    px: 18,
                    onTap: () {
                      desk.setPref('perBreak', n);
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

  @override
  Widget build(BuildContext context) {
    final p = desk.prefs, s = desk.sched;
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
    Widget toggle(String key, String l, String sub) => InkWell(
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
            Toggle(p[key] == 1),
          ],
        ),
      ),
    );
    const rule = Divider(height: 1, color: Color(0x14E9E9ED));
    return page([
      pageTitle('Reminders', 'Schedule'),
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
          for (final m in [30, 45, 50, 60, 90]) Pill('$m min', on: s.every == m, onTap: () => desk.setPref('every', m)),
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
              () => _perBreak(context),
            ),
          ],
        ),
      ),
      const SizedBox(height: 14),
      Card2(
        pad: const EdgeInsets.symmetric(horizontal: 14),
        child: Column(
          children: [
            toggle('vibrate', 'Vibrate with reminder', 'Gentle buzz, no sound'),
            rule,
            toggle('repeat', 'Repeat if ignored', 'Nudge again after 5 min, once'),
            rule,
            toggle('fullScreen', 'Full-screen reminder', 'Shows over the lock screen, like an alarm'),
          ],
        ),
      ),
    ]);
  }
}
