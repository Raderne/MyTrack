// Desk Breaks full screens: the guided break, the alarm-style reminder and the move editor.
import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/ph.dart';
import '../core/system.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import 'logic.dart';
import 'store.dart';
import 'tabs.dart' show areaIcon;

/// Runs break [at] (its slot time, or now for an unscheduled one) with [moves].
void startBreak(BuildContext context, int at, List<Move> moves) => moves.isEmpty
    ? _toast(context, 'Turn on a move in Moves first')
    : Navigator.push(context, MaterialPageRoute(builder: (_) => BreakRun(at, moves)));

void openReminder(BuildContext context, int at, List<Move> moves) =>
    Navigator.push(context, MaterialPageRoute(fullscreenDialog: true, builder: (_) => Reminder(at, moves)));

void editMove(BuildContext context, Move? m) => Navigator.push(context, MaterialPageRoute(builder: (_) => MoveEdit(m)));

void _toast(BuildContext context, String s) =>
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(s), duration: const Duration(seconds: 3)));

Future<void> snoozeBreak(BuildContext context, int at) async {
  await desk.snooze(at);
  if (context.mounted) _toast(context, 'Snoozed — reminding you in 10 min');
}

Future<void> skipBreak(BuildContext context, int at) async {
  await desk.logBreak(at, done: false);
  if (context.mounted) _toast(context, 'Break skipped');
}

class BreakRun extends StatefulWidget {
  const BreakRun(this.at, this.moves, {super.key});
  final int at;
  final List<Move> moves;
  @override
  State<BreakRun> createState() => _BreakRunState();
}

class _BreakRunState extends State<BreakRun> {
  var i = 0;
  final started = DateTime.now();
  var moveStart = DateTime.now(), now = DateTime.now();

  /// While set, a get-ready countdown before move [i] starts at this time.
  DateTime? ready;
  late final Timer _t;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(milliseconds: 250), (_) {
      final was = _left();
      setState(() => now = DateTime.now());
      final left = _left();
      if (was <= 0) return;
      if (left == 0) {
        HapticFeedback.heavyImpact(); // hold's over, or go
        if (desk.prefs['beeps'] == 1) beep(long: true);
        if (ready case final r?) {
          setState(() {
            moveStart = r;
            ready = null;
          });
        }
      } else if (left <= 3000 && (was + 999) ~/ 1000 != (left + 999) ~/ 1000) {
        if (desk.prefs['beeps'] == 1) beep(); // 3, 2, 1
      }
    });
  }

  @override
  void dispose() {
    _t.cancel();
    super.dispose();
  }

  /// Ms left on the get-ready countdown or the timed hold; 0 for reps.
  int _left() {
    final m = widget.moves[i];
    if (ready case final r?) return max(0, r.difference(now).inMilliseconds);
    return m.timed ? max(0, m.amount * 1000 - now.difference(moveStart).inMilliseconds) : 0;
  }

  void _go() => setState(() {
    moveStart = now = DateTime.now();
    ready = null;
  });

  Future<void> _next() async {
    if (ready != null) return _go();
    if (i < widget.moves.length - 1) {
      final g = desk.prefs['getReady']!;
      setState(() {
        i++;
        now = DateTime.now();
        ready = g > 0 ? now.add(Duration(seconds: g)) : null;
        moveStart = now;
      });
      return;
    }
    final secs = DateTime.now().difference(started).inSeconds;
    final nav = Navigator.of(context), ctx = nav.context;
    await desk.logBreak(widget.at, done: true, secs: secs);
    nav.pop();
    if (ctx.mounted) _toast(ctx, 'Break done — ${max(1, (secs / 60).round())} min moving. Back to it.');
  }

  Future<void> _leave(Future<void> Function(BuildContext, int) f) async {
    final nav = Navigator.of(context);
    nav.pop();
    await f(nav.context, widget.at);
  }

  @override
  Widget build(BuildContext context) {
    final ms = widget.moves, m = ms[i], left = _left(), getReady = ready != null;
    final pct = getReady ? 0.0 : (m.timed ? 1 - left / (m.amount * 1000) : 0.5);
    final next = i + 1 < ms.length ? 'next: ${ms[i + 1].name}, ${ms[i + 1].amountText}' : 'last move';
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(0, 0, 0, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              topBar(
                context,
                Ph.x,
                'Desk break',
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Text('Move ${i + 1} of ${ms.length}', style: ts(12, c: n500)),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
                child: Row(
                  children: [
                    for (var k = 0; k < ms.length; k++) ...[
                      if (k > 0) const SizedBox(width: 6),
                      Expanded(child: Bar(k < i ? 1 : (k == i ? pct : 0))),
                    ],
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  children: [
                    Container(
                      height: 220,
                      decoration: BoxDecoration(
                        color: section,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: sectionGlow),
                      ),
                      child: Icon(areaIcon(m), size: 120, color: a300),
                    ),
                    const SizedBox(height: 22),
                    Text(
                      (getReady ? 'Get ready · up next' : '${m.area} · ${m.timed ? 'hold' : 'reps'}').toUpperCase(),
                      style: ts(11, c: getReady ? a300 : n400, ls: 0.07),
                    ),
                    const SizedBox(height: 6),
                    Text(m.name, style: ts(26, w: w5, ls: -0.02)),
                    if (m.how.isNotEmpty) ...[const SizedBox(height: 8), Text(m.how, style: ts(13.5, c: n300, h: 1.5))],
                    const SizedBox(height: 24),
                    Center(
                      child: Text(
                        getReady ? '${(left + 999) ~/ 1000}' : (m.timed ? countdown(left + 999) : '${m.amount}'),
                        style: ts(
                          56,
                          w: w5,
                          ls: -0.03,
                          h: 1,
                          c: getReady ? a300 : null,
                        ).copyWith(fontFeatures: tabular),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Center(
                      child: Text(
                        getReady
                            ? 'get into position · then ${m.amountText}'
                            : '${m.timed ? 'of ${countdown(m.amount * 1000)}' : 'reps'} · $next',
                        style: ts(12, c: n500),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Column(
                  children: [
                    getReady
                        ? Primary('Start now', icon: Ph.play, onTap: _next)
                        : Primary(i < ms.length - 1 ? 'Done, next move' : 'Finish break', icon: Ph.check, onTap: _next),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: Primary(
                            'Snooze 10 min',
                            h: 44,
                            fs: 14,
                            color: text,
                            border: divider,
                            onTap: () {
                              _leave(snoozeBreak);
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Primary(
                            'Skip break',
                            h: 44,
                            fs: 14,
                            color: fail,
                            border: fail.withValues(alpha: .5),
                            onTap: () => _leave(skipBreak),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// What a firing reminder opens: full screen, over the lock screen while it's up.
class Reminder extends StatefulWidget {
  const Reminder(this.at, this.moves, {super.key});
  final int at;
  final List<Move> moves;
  @override
  State<Reminder> createState() => _ReminderState();
}

class _ReminderState extends State<Reminder> {
  @override
  void initState() {
    super.initState();
    showOverLock(true);
    if (desk.prefs['vibrate'] == 1) buzz(); // follows You › "Vibrate with reminder"
  }

  @override
  void dispose() {
    showOverLock(false);
    super.dispose();
  }

  void _then(void Function(BuildContext) f) {
    final nav = Navigator.of(context);
    nav.pop();
    f(nav.context);
  }

  // Design A (claude.ai artifact "Break reminder designs"): one big Start you can't miss from across the desk.
  // The moves themselves show once the break starts.
  @override
  Widget build(BuildContext context) {
    final t = DateTime.fromMillisecondsSinceEpoch(widget.at), ms = widget.moves;
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: RadialGradient(center: Alignment(0, -0.6), radius: 1, colors: [section, bg], stops: [0, 0.8]),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 32, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  clock(t),
                  textAlign: TextAlign.center,
                  style: ts(56, w: w5, ls: -0.03, h: 1).copyWith(fontFeatures: tabular),
                ),
                const SizedBox(height: 10),
                Text(
                  'Time to move',
                  textAlign: TextAlign.center,
                  style: ts(15, c: n300),
                ),
                Expanded(
                  child: Center(
                    child: _StartRing(ms, onTap: ms.isEmpty ? null : () => _then((c) => startBreak(c, widget.at, ms))),
                  ),
                ),
                Row(
                  children: [
                    Expanded(
                      child: Primary(
                        'Snooze 10 min',
                        h: 44,
                        fs: 14,
                        color: text,
                        border: divider,
                        onTap: () => _then((c) => snoozeBreak(c, widget.at)),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Primary(
                        'Skip this one',
                        h: 44,
                        fs: 14,
                        color: fail,
                        border: fail.withValues(alpha: .5),
                        onTap: () => _then((c) => skipBreak(c, widget.at)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The reminder's Start: a big round button in a ring split by move, longer moves taking longer arcs.
class _StartRing extends StatelessWidget {
  const _StartRing(this.moves, {required this.onTap});
  final List<Move> moves;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Start break, ${aboutMin(moves).toLowerCase()}',
    excludeSemantics: true,
    child: SizedBox.square(
      dimension: 232,
      child: CustomPaint(
        painter: _Arcs([for (final m in moves) m.secs]),
        child: Center(
          child: Material(
            color: a900,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onTap,
              child: SizedBox.square(
                dimension: 188,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Ph.play, size: 44, color: a200),
                    const SizedBox(height: 4),
                    Text(
                      'Start',
                      style: ts(24, w: w5, c: a200),
                    ),
                    Text('${breakMin(moves)} min', style: ts(13, c: n300)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _Arcs extends CustomPainter {
  const _Arcs(this.secs);
  final List<int> secs;

  @override
  void paint(Canvas c, Size s) {
    final total = secs.fold(0, (n, x) => n + x);
    if (total == 0) return;
    final r = Rect.fromCircle(center: s.center(Offset.zero), radius: s.width / 2 - 4);
    final gap = secs.length > 1 ? 0.13 : 0.0,
        p = Paint()
          ..color = accent
          ..style = PaintingStyle.stroke
          ..strokeWidth = 7
          ..strokeCap = StrokeCap.round;
    var a = -pi / 2;
    for (final x in secs) {
      final sweep = 2 * pi * x / total;
      c.drawArc(r, a + gap / 2, max(0.01, sweep - gap), false, p);
      a += sweep;
    }
  }

  @override
  bool shouldRepaint(_Arcs old) => old.secs.join() != secs.join();
}

/// Edits [move], or adds a new one when it's null.
class MoveEdit extends StatefulWidget {
  const MoveEdit(this.move, {super.key});
  final Move? move;
  @override
  State<MoveEdit> createState() => _MoveEditState();
}

class _MoveEditState extends State<MoveEdit> {
  late var m = widget.move ?? const Move(name: '', area: 'Core', amount: 10);
  late final name = TextEditingController(text: m.name), how = TextEditingController(text: m.how);

  @override
  void dispose() {
    name.dispose();
    how.dispose();
    super.dispose();
  }

  InputDecoration _box(String hint) => InputDecoration(
    hintText: hint,
    hintStyle: ts(14, c: n600),
    filled: true,
    fillColor: surface,
    contentPadding: const EdgeInsets.all(14),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: n800),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: accent),
    ),
  );

  Future<void> _save() async {
    await desk.saveMove(m.copy(name: name.text.trim(), how: how.text.trim()));
    if (mounted) Navigator.pop(context);
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: surface,
        title: Text('Delete ${m.name}?', style: ts(17, w: w5)),
        content: Text('It leaves your rotation for good. Breaks you already took keep their time.', style: ts(13)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Delete', style: TextStyle(color: fail)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await desk.deleteMove(m.id);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final step = m.timed ? 15 : 1;
    Widget label(String t) => Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 8),
      child: Text(t, style: ts(12, w: w5)),
    );
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            topBar(context, Ph.caretLeft, widget.move == null ? 'Add a move' : 'Edit move'),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                children: [
                  label('Name'),
                  TextField(
                    controller: name,
                    style: ts(14),
                    textCapitalization: TextCapitalization.sentences,
                    decoration: _box('e.g. Wall sit'),
                    onChanged: (_) => setState(() {}),
                  ),
                  label('Body area'),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final a in areas)
                        Pill(
                          a,
                          on: m.area == a,
                          h: 32,
                          fs: 12.5,
                          onTap: () => setState(() => m = m.copy(area: a)),
                        ),
                    ],
                  ),
                  label('Count by'),
                  Row(
                    children: [
                      for (final (t, l) in [(false, 'Reps'), (true, 'Time')]) ...[
                        if (t) const SizedBox(width: 8),
                        Expanded(
                          child: Pill(
                            l,
                            on: m.timed == t,
                            onTap: () => setState(() => m = m.copy(timed: t, amount: t ? 45 : 10)),
                          ),
                        ),
                      ],
                    ],
                  ),
                  label(m.timed ? 'How long' : 'How many'),
                  Card2(
                    pad: const EdgeInsets.all(6),
                    child: Row(
                      children: [
                        IconButton(
                          tooltip: 'Less',
                          onPressed: m.amount > step ? () => setState(() => m = m.copy(amount: m.amount - step)) : null,
                          icon: const Icon(Ph.minus, size: 18, color: a300),
                        ),
                        Expanded(
                          child: Text(
                            m.timed ? countdown(m.amount * 1000) : '${m.amount} reps',
                            textAlign: TextAlign.center,
                            style: ts(20, w: w5).copyWith(fontFeatures: tabular),
                          ),
                        ),
                        IconButton(
                          tooltip: 'More',
                          onPressed: () => setState(() => m = m.copy(amount: m.amount + step)),
                          icon: const Icon(Ph.plus, size: 18, color: a300),
                        ),
                      ],
                    ),
                  ),
                  label('How to do it'),
                  TextField(
                    controller: how,
                    style: ts(14, h: 1.45),
                    minLines: 3,
                    maxLines: 6,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: _box('A line or two the break screen shows'),
                  ),
                  const SizedBox(height: 14),
                  Card2(
                    onTap: () => setState(() => m = m.copy(on: !m.on)),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('In rotation', style: ts(13.5, w: w5)),
                              Text('Off keeps it here without picking it for breaks', style: ts(11.5, c: n500)),
                            ],
                          ),
                        ),
                        Toggle(m.on),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
              child: Column(
                children: [
                  Primary('Save', icon: Ph.check, onTap: name.text.trim().isEmpty ? null : _save),
                  if (widget.move != null) ...[
                    const SizedBox(height: 10),
                    Primary(
                      'Delete move',
                      h: 44,
                      fs: 14,
                      color: fail,
                      border: fail.withValues(alpha: .5),
                      onTap: _delete,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
