// The Desk Breaks pages: the Breaks tab (Today / Moves / Schedule) and its pieces of the Today feed and You.
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';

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
        const Card2(
          onTap: askFullScreen,
          child: Row(
            children: [
              Icon(Ph.alarm, size: 24, color: fail),
              SizedBox(width: 14),
              Expanded(child: _BlockedText()),
              SizedBox(width: 10),
              Icon(Ph.caretRight, size: 16),
            ],
          ),
        ),
        const SizedBox(height: 16),
      ]
    : [];

class _BlockedText extends StatelessWidget {
  const _BlockedText();
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('Allow full-screen reminders', style: ts(17, w: w7)),
      Text('Android shows them as a plain notification. Tap, then switch on MyTrack.', style: ts(15, c: n500, h: 1.3)),
    ],
  );
}

IconData areaIcon(Move m) => m.timed ? Ph.personSimpleTaiChi : (m.area == 'Core' ? Ph.barbell : Ph.personSimple);

/// Which part of the Breaks tab is showing. Kept here so it survives rebuilds and links can pick one.
final breaksView = ValueNotifier(0);

/// The Breaks tab: a Today / Moves / Schedule switch, and that part's page.
class BreaksPage extends StatelessWidget {
  const BreaksPage({super.key});
  @override
  Widget build(BuildContext context) {
    final paused = desk.paused, view = breaksView.value;
    final (top, sheet) = switch (view) {
      1 => (_movesHead(), _moves(context)),
      2 => (_scheduleHead(), _schedule(context)),
      _ => (_NextBreak(size: 132, inline: true), _today(context)),
    };
    return Toned(
      orange,
      child: BlockPage(
        key: ValueKey(view), // each part starts at its own top
        top: orange.field,
        stretch: view != 1,
        head: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            pageTitle(
              'Breaks',
              trailing: view == 1
                  ? RoundButton(Ph.plus, 'Add a move', () => editMove(context, null))
                  : RoundButton(
                      paused ? PhFill.play : PhFill.pause,
                      paused ? 'Resume reminders' : 'Pause reminders until tomorrow',
                      desk.togglePause,
                    ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 2, 24, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Segmented(const ['Today', 'Moves', 'Schedule'], selected: view, onTap: (i) => breaksView.value = i),
                  const SizedBox(height: 18),
                  top,
                ],
              ),
            ),
          ],
        ),
        blocks: [sheet],
      ),
    );
  }
}

String _count(int n, String one) => '$n $one${n == 1 ? '' : 's'}';

/// The wait for the next break, what it holds, and Start. On the Breaks tab its time sits beside the number
/// ([inline]); on Today it has a line of its own above.
class _NextBreak extends StatelessWidget {
  const _NextBreak({required this.size, this.inline = false});
  final double size;
  final bool inline;

  @override
  Widget build(BuildContext context) {
    final v = desk.today, next = v.next;
    final moves = next == null
        ? movesFor(desk.moves, DateTime.now(), v.slots.length, v.sched.perBreak)
        : v.movesOf(next);
    final left = next == null ? 0 : ((next.at.millisecondsSinceEpoch - v.now) / minute).ceil();
    final at = next == null || !inline ? '' : ',\nat ${clock(next.at)}';
    final (big, unit) = desk.paused
        ? ('Paused', 'until tomorrow')
        : next == null
        ? (v.slots.isEmpty ? ('Free', 'no breaks on days off') : ('Done', 'for today'))
        : left <= 0
        ? ('Now', 'time to move')
        : left < 100
        ? ('$left', 'min${inline ? ' ' : '\n'}to go$at')
        : (hm(left), 'hours${inline ? ' ' : '\n'}to go$at');
    final word = big.length > 3 && !big.contains(':');
    final n = moves.length, mins = _count(breakMin(moves), 'minute');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!inline) ...[
          Row(
            children: [
              Expanded(
                child: Text('Next break', style: ts(17, w: w7)),
              ),
              if (next != null)
                Text(
                  clock(next.at),
                  style: ts(17, w: w7).copyWith(fontFeatures: tabular),
                ),
            ],
          ),
          const SizedBox(height: 8),
        ],
        // A word is too wide to share its line with the rest.
        if (word) ...[
          Big(big, size: size * .7),
          const SizedBox(height: 6),
          Text(unit, style: ts(20, w: w7, h: 1.15)),
        ] else
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Flexible(child: Big(big, size: size)),
              const SizedBox(width: 10),
              Padding(
                padding: EdgeInsets.only(bottom: size * .1),
                child: Text(unit, style: ts(inline ? 20 : 24, w: w8, ls: -0.01, h: 1.12)),
              ),
            ],
          ),
        const SizedBox(height: 14),
        Text(
          moves.isEmpty
              ? 'No moves are on. Turn one on in Moves.'
              : n == 1
              ? '${moves.first.name}, about $mins.'
              : '$n moves, about $mins. ${inline ? 'No equipment.' : '${moves.first.name} first.'}',
          style: ts(17, w: w5, h: 1.35),
        ),
        const SizedBox(height: 16),
        Primary(
          next == null ? 'Move anyway' : 'Start now',
          icon: PhFill.play,
          onTap: moves.isEmpty ? null : () => startBreak(context, next?.at.millisecondsSinceEpoch ?? v.now, moves),
        ),
      ],
    );
  }
}

/// Desk Breaks' block on the Today feed: the next break and today's slots. [more] opens the Breaks tab.
Block breaksToday(VoidCallback more) {
  final v = desk.today, n = v.slots.length;
  return Block(
    tone: orange,
    onTap: more,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _NextBreak(size: 172),
        if (n > 0) ...[
          const SizedBox(height: 22),
          // Two rows once a full day's breaks would be too narrow to read.
          grid(n > 8 ? (n / 2).ceil() : n, [for (final s in v.slots) _SlotTile(s)]),
        ],
      ],
    ),
  );
}

class _SlotTile extends StatelessWidget {
  const _SlotTile(this.s);
  final Slot s;
  @override
  Widget build(BuildContext context) => Tooltip(
    message: '${clock(s.at)}, ${s.state.name}',
    child: Column(
      children: [
        Container(
          height: 40,
          decoration: BoxDecoration(
            color: switch (s.state) {
              SlotState.done => orange.mid,
              SlotState.next => orange.bright,
              SlotState.later => null,
              _ => orange.fill,
            },
            borderRadius: BorderRadius.circular(12),
            border: s.state == SlotState.later ? Border.all(color: orange.big, width: 2) : null,
          ),
          child: s.state == SlotState.done ? const Center(child: Icon(Ph.check, size: 20, color: ink)) : null,
        ),
        const SizedBox(height: 6),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            clock(s.at),
            style: ts(13, w: s.state == SlotState.next ? w8 : w5).copyWith(fontFeatures: tabular),
          ),
        ),
      ],
    ),
  );
}

/// Desk Breaks' stats on You: breaks per day this week and minutes moving.
Block breaksStats() {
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
  return Block(
    tone: orange,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Desk breaks', style: ts(17, w: w7)),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              flex: 5,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Big('$total'),
                  const SizedBox(height: 10),
                  Text('this week,\n$mins min moving', style: ts(17, w: w6, h: 1.25)),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 7,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                spacing: 6,
                children: [
                  for (var i = 0; i < 7; i++)
                    Expanded(
                      child: Semantics(
                        label: '${weekdays[i]}, ${_count(week[i].length, 'break')}',
                        excludeSemantics: true,
                        child: Column(
                          children: [
                            Container(
                              height: week[i].isEmpty ? 8 : 24 + 56 * week[i].length / most,
                              decoration: BoxDecoration(
                                color: week[i].isEmpty ? orange.fill : orange.bright,
                                borderRadius: BorderRadius.circular(week[i].isEmpty ? 4 : 10),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(weekdays[i][0], style: ts(14, w: w6)),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

/// Desk Breaks' settings, opened from You: how a reminder behaves. When reminders come is Schedule, in the Breaks
/// tab, which [onSchedule] opens.
class BreakSettings extends StatelessWidget {
  const BreakSettings({super.key, required this.onSchedule});
  final VoidCallback onSchedule;
  @override
  Widget build(BuildContext context) => Toned(
    orange,
    child: Scaffold(
      body: ListenableBuilder(
        listenable: Listenable.merge([desk, fullScreenOk]),
        builder: (context, _) => BlockPage(
          top: orange.field,
          head: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              topBar(context, Ph.caretLeft, 'Break reminders'),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 10, 24, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('How a break gets your attention', style: ts(28, w: w8, ls: -0.02, h: 1.1)),
                    InkWell(
                      onTap: onSchedule,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Text.rich(
                          TextSpan(
                            children: [
                              const TextSpan(text: 'Times and work days are in '),
                              TextSpan(
                                text: 'Schedule',
                                style: ts(17, w: w8).copyWith(decoration: TextDecoration.underline),
                              ),
                              const TextSpan(text: '.'),
                            ],
                          ),
                          style: ts(17, w: w5, h: 1.35),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          blocks: [
            Block.sheet(
              tone: orange,
              pad: const EdgeInsets.fromLTRB(24, 14, 24, 24),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: breaksSettings()),
            ),
          ],
        ),
      ),
    ),
  );
}

List<Widget> breaksSettings() {
  const toggles = [
    ('vibrate', 'Vibrate', 'A gentle buzz, no sound'),
    ('repeat', 'Repeat if ignored', 'Once more, after 5 min'),
    ('fullScreen', 'Full-screen reminder', 'Shows over the lock screen, like an alarm'),
    ('beeps', 'Countdown beeps', 'Last 3 seconds of a hold or get-ready'),
  ];
  return [
    if (_fullScreenBlocked() case final b when b.isNotEmpty) ...[const SizedBox(height: 10), ...b],
    lined([
      for (final (key, label, sub) in toggles)
        ToggleRow(label, sub, on: desk.prefs[key] == 1, onTap: () => desk.setPref(key, desk.prefs[key] == 1 ? 0 : 1)),
    ]),
  ];
}

Block _today(BuildContext context) {
  final v = desk.today, n = v.slots.length;
  Widget stat(String value, String label) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(value, style: ts(28, w: w9, ls: -0.03, h: 1.1)),
      Text(label, style: ts(15, w: w5)),
    ],
  );
  final coming = [
    for (final s in v.slots)
      if (s.state case SlotState.next || SlotState.later) s,
  ];
  final past = [
    for (final s in v.slots)
      if (!coming.contains(s)) s,
  ];
  return Block.sheet(
    tone: orange,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ..._fullScreenBlocked(),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 16,
          runSpacing: 12,
          children: [
            stat(n == 0 ? '${v.taken}' : '${v.taken} of $n', 'breaks taken'),
            stat('${(v.movingSecs / 60).round()} min', 'moving today'),
            stat(_count(v.streak, 'day'), 'streak'),
          ],
        ),
        if (n == 0) ...[
          const SizedBox(height: 18),
          Text("No breaks today, it isn't one of your work days.", style: ts(17, c: n300, h: 1.4)),
        ],
        if (coming.isNotEmpty) ...[
          sectionHead('Still to come'),
          grid(2, gap: 8, [
            for (final s in coming)
              _SlotButton(v, s, s == coming.first ? 'Next' : (s == coming.last ? 'Last' : ''), wide: true),
          ]),
        ],
        if (past.isNotEmpty) ...[
          sectionHead('Earlier'),
          grid(5, [
            for (final s in past)
              _SlotButton(v, s, switch (s.state) {
                SlotState.done => 'Done',
                SlotState.skipped => 'Skipped',
                _ => 'Missed',
              }),
          ]),
        ],
      ],
    ),
  );
}

/// One of today's breaks; tapping starts it, unless it's done.
class _SlotButton extends StatelessWidget {
  const _SlotButton(this.v, this.s, this.label, {this.wide = false});
  final DayView v;
  final Slot s;
  final String label;
  final bool wide;
  @override
  Widget build(BuildContext context) {
    final next = s.state == SlotState.next, done = s.state == SlotState.done;
    final c = next || done ? ink : text;
    final time = Text(
      clock(s.at),
      style: ts(17, w: w8, c: c).copyWith(fontFeatures: tabular),
    );
    final r = BorderRadius.circular(wide ? 22 : 16);
    return Material(
      color: next
          ? orange.bright
          : done
          ? orange.mid
          : wide
          ? Colors.transparent
          : orange.dim,
      shape: RoundedRectangleBorder(
        borderRadius: r,
        side: wide && !next ? BorderSide(color: orange.big, width: 2) : BorderSide.none,
      ),
      child: InkWell(
        borderRadius: r,
        onTap: done ? null : () => startBreak(context, s.at.millisecondsSinceEpoch, v.movesOf(s)),
        child: Padding(
          padding: wide
              ? const EdgeInsets.symmetric(horizontal: 16, vertical: 12)
              : const EdgeInsets.symmetric(horizontal: 4, vertical: 9),
          child: wide
              ? Row(
                  children: [
                    Expanded(
                      child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: time),
                    ),
                    Text(
                      label,
                      style: ts(16, w: w7, c: c),
                    ),
                  ],
                )
              : FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Column(
                    children: [
                      time,
                      Text(
                        label,
                        style: ts(13, w: w6, c: c),
                      ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}

Widget _movesHead() {
  final on = desk.moves.where((m) => m.on).length, per = desk.sched.perBreak;
  return Text(
    '${on == 0
        ? 'No moves are on.'
        : per == 0 || per >= on
        ? 'Every break runs all $on, in this order.'
        : 'Each break takes the next $per of $on, in this order.'}\nDrag to reorder, tap to edit.',
    style: ts(17, w: w6, h: 1.35),
  );
}

Block _moves(BuildContext context) => Block.sheet(
  tone: orange,
  pad: const EdgeInsets.fromLTRB(0, 14, 0, 16),
  child: ReorderableListView(
    shrinkWrap: true,
    physics: const NeverScrollableScrollPhysics(),
    padding: EdgeInsets.zero,
    buildDefaultDragHandles: false,
    onReorderItem: desk.reorder,
    proxyDecorator: (child, _, _) => Material(
      color: n900,
      child: Toned(orange, child: child),
    ),
    children: [
      for (final (i, m) in desk.moves.indexed)
        InkWell(
          key: ValueKey(m.id),
          onTap: () => editMove(context, m),
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 24),
            constraints: const BoxConstraints(minHeight: 66),
            decoration: i == 0
                ? null
                : const BoxDecoration(
                    border: Border(top: BorderSide(color: n800, width: 2)),
                  ),
            child: Row(
              children: [
                SizedBox(
                  width: 44,
                  child: Text(
                    '${i + 1}',
                    style: ts(26, w: w9, c: m.on ? text : n600),
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          m.name,
                          style: ts(17, w: w7, c: m.on ? text : n500),
                        ),
                        Text(m.amountText, style: ts(15, c: n500)),
                      ],
                    ),
                  ),
                ),
                Semantics(
                  label: 'In rotation',
                  toggled: m.on,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => desk.saveMove(m.copy(on: !m.on)),
                    child: Padding(padding: const EdgeInsets.all(8), child: Toggle(m.on)),
                  ),
                ),
                ReorderableDragStartListener(
                  index: i,
                  child: const Padding(
                    padding: EdgeInsets.fromLTRB(10, 16, 0, 16),
                    child: Icon(Icons.drag_indicator, size: 24, color: n400, semanticLabel: 'Drag to reorder'),
                  ),
                ),
              ],
            ),
          ),
        ),
    ],
  ),
);

Future<void> _range(BuildContext context, String a, String b, String help) async {
  TimeOfDay t(int m) => TimeOfDay(hour: m ~/ 60, minute: m % 60);
  Widget toned(BuildContext c, Widget? child) => Theme(
    data: Theme.of(c).copyWith(
      colorScheme: Theme.of(c).colorScheme.copyWith(
        primary: orange.bright,
        primaryContainer: orange.fill,
        onPrimaryContainer: text,
        tertiaryContainer: orange.fill,
        onTertiaryContainer: text,
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: orange.bright,
          textStyle: ts(16, w: w7),
        ),
      ),
    ),
    child: child!,
  );
  final from = await showTimePicker(
    context: context,
    builder: toned,
    initialTime: t(desk.prefs[a]!),
    helpText: '$help starts',
  );
  if (from == null || !context.mounted) return;
  final to = await showTimePicker(
    context: context,
    builder: toned,
    initialTime: t(desk.prefs[b]!),
    helpText: '$help ends',
  );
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
      builder: (c) => Toned(
        orange,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(title, style: ts(22, w: w8, ls: -0.02)),
                const SizedBox(height: 18),
                Wrap(
                  spacing: 8,
                  runSpacing: 10,
                  children: [
                    for (final n in values)
                      Pill(
                        label(n),
                        on: desk.prefs[key] == n,
                        h: 52,
                        px: 22,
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
      ),
    );

String _readyText(int s) => s == 0 ? 'Off' : '$s s';

/// Moves per break: 0 is every move in rotation.
String _perText(int n) => n == 0 ? 'All' : '$n';

/// The reminder intervals offered, in minutes; 2 only in debug builds, to test reminders without waiting.
const _every = [if (kDebugMode) 2, 30, 45, 50, 60, 90];

Widget _scheduleHead() {
  final s = desk.sched, n = perDay(s);
  return Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Flexible(child: Big('$n', size: 104)),
          const SizedBox(width: 12),
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              'break${n == 1 ? '' : 's'} a day,\n${hm(s.start)} to ${hm(s.end)}',
              style: ts(20, w: w7, h: 1.15),
            ),
          ),
        ],
      ),
      sectionHead('Minutes between breaks', top: 16),
      grid(_every.length, [
        for (final m in _every) Pill('$m', on: s.every == m, h: 52, px: 0, onTap: () => desk.setPref('every', m)),
      ]),
      sectionHead('Work days', top: 18),
      grid(7, [
        for (var i = 0; i < 7; i++)
          Semantics(
            label: weekdays[i],
            child: Pill(
              weekdays[i][0],
              on: s.days >> i & 1 == 1,
              px: 0,
              r: 14,
              onTap: () => desk.setPref('days', s.days ^ (1 << i)),
            ),
          ),
      ]),
    ],
  );
}

Block _schedule(BuildContext context) {
  final s = desk.sched, per = movesFor(desk.moves, DateTime.now(), 0, s.perBreak);
  return Block.sheet(
    tone: orange,
    pad: const EdgeInsets.fromLTRB(24, 10, 24, 16),
    child: lined([
      LinkRow(
        'Working hours',
        value: '${hm(s.start)} to ${hm(s.end)}',
        onTap: () => _range(context, 'start', 'end', 'Work'),
      ),
      LinkRow(
        'Lunch, no breaks',
        value: '${hm(s.lunchStart)} to ${hm(s.lunchEnd)}',
        onTap: () => _range(context, 'lunchStart', 'lunchEnd', 'Lunch'),
      ),
      LinkRow(
        'Moves per break',
        value: '${_perText(s.perBreak)}, ${aboutMin(per).toLowerCase()}',
        onTap: () => _choose(context, 'Moves per break', 'perBreak', [1, 2, 3, 4, 5, 0], _perText),
      ),
      LinkRow(
        'Get ready time',
        value: _readyText(desk.prefs['getReady']!),
        onTap: () => _choose(context, 'Get ready between moves', 'getReady', [0, 5, 10, 15, 20, 30], _readyText),
      ),
    ]),
  );
}
