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
    : Navigator.push(context, MaterialPageRoute(builder: (_) => Toned(orange, child: BreakRun(at, moves))));

void openReminder(BuildContext context, int at, List<Move> moves) => Navigator.push(
  context,
  MaterialPageRoute(fullscreenDialog: true, builder: (_) => Toned(orange, child: Reminder(at, moves))),
);

void editMove(BuildContext context, Move? m) =>
    Navigator.push(context, MaterialPageRoute(builder: (_) => Toned(orange, child: MoveEdit(m))));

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
  var finished = false; // the last timer and a tap on Finish break can come together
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
        } else {
          _next(); // a hold that's over moves on by itself, and the last one finishes the break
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
      // Only between two timed moves: with reps on either side you set your own pace.
      final g = widget.moves[i].timed && widget.moves[i + 1].timed ? desk.prefs['getReady']! : 0;
      setState(() {
        i++;
        now = DateTime.now();
        ready = g > 0 ? now.add(Duration(seconds: g)) : null;
        moveStart = now;
      });
      return;
    }
    if (finished) return;
    finished = true;
    final secs = DateTime.now().difference(started).inSeconds;
    final nav = Navigator.of(context), ctx = nav.context;
    await desk.logBreak(widget.at, done: true, secs: secs);
    if (mounted) nav.pop(); // unless it was closed while saving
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
    final next = i + 1 < ms.length ? 'Next: ${ms[i + 1].name}, ${ms[i + 1].amountText}' : 'Last move';
    return Scaffold(
      backgroundColor: orange.field,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              topBar(context, Ph.x, 'Desk break', Text('Move ${i + 1} of ${ms.length}', style: ts(16, w: w6))),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 18),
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
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  children: [
                    Container(
                      height: 150,
                      decoration: BoxDecoration(color: orange.alt, borderRadius: BorderRadius.circular(36)),
                      child: Icon(areaIcon(m), size: 104, color: orange.big),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      getReady ? 'Get ready, up next' : m.area,
                      style: ts(17, w: w7, c: orange.big),
                    ),
                    const SizedBox(height: 4),
                    Text(m.name, style: ts(32, w: w8, ls: -0.02, h: 1.1)),
                    if (m.how.isNotEmpty) ...[const SizedBox(height: 8), Text(m.how, style: ts(17, w: w5, h: 1.4))],
                    const SizedBox(height: 18),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Flexible(
                          child: Big(
                            getReady ? '${(left + 999) ~/ 1000}' : (m.timed ? countdown(left + 999) : '${m.amount}'),
                            size: 112,
                          ),
                        ),
                        if (!m.timed || getReady) ...[
                          const SizedBox(width: 12),
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Text(getReady ? 'then ${m.amountText}' : 'reps', style: ts(20, w: w7)),
                          ),
                        ],
                      ],
                    ),
                    if (!getReady) ...[const SizedBox(height: 10), Text(next, style: ts(17, w: w5))],
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Column(
                  children: [
                    getReady
                        ? Primary('Start now', icon: PhFill.play, onTap: _next)
                        : Primary(i < ms.length - 1 ? 'Done, next move' : 'Finish break', icon: Ph.check, onTap: _next),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: Primary(
                            'Snooze 10 min',
                            h: 52,
                            fs: 16,
                            color: text,
                            onTap: () {
                              _leave(snoozeBreak);
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Primary('Skip break', h: 52, fs: 16, color: fail, onTap: () => _leave(skipBreak)),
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
      backgroundColor: orange.field,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 32, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                clock(t),
                textAlign: TextAlign.center,
                style: ts(96, w: w9, ls: -0.045, h: 1, c: orange.big).copyWith(fontFeatures: tabular),
              ),
              const SizedBox(height: 10),
              Text(
                'Time to move',
                textAlign: TextAlign.center,
                style: ts(24, w: w8),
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
                      h: 52,
                      fs: 16,
                      color: text,
                      onTap: () => _then((c) => snoozeBreak(c, widget.at)),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Primary(
                      'Skip this one',
                      h: 52,
                      fs: 16,
                      color: fail,
                      onTap: () => _then((c) => skipBreak(c, widget.at)),
                    ),
                  ),
                ],
              ),
            ],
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
      dimension: 256,
      child: CustomPaint(
        painter: _Arcs([for (final m in moves) m.secs]),
        child: Center(
          child: Material(
            color: orange.bright,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onTap,
              child: SizedBox.square(
                dimension: 208,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(PhFill.play, size: 48, color: ink),
                    const SizedBox(height: 4),
                    Text(
                      'Start',
                      style: ts(28, w: w8, c: ink),
                    ),
                    Text(
                      '${breakMin(moves)} min',
                      style: ts(16, w: w7, c: ink),
                    ),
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
    final r = Rect.fromCircle(center: s.center(Offset.zero), radius: s.width / 2 - 5);
    final gap = secs.length > 1 ? 0.13 : 0.0,
        p = Paint()
          ..color = orange.big
          ..style = PaintingStyle.stroke
          ..strokeWidth = 10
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
    hintStyle: ts(17, c: n500),
    filled: true,
    fillColor: surface,
    contentPadding: const EdgeInsets.all(16),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(18),
      borderSide: const BorderSide(color: n800, width: 2),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(18),
      borderSide: BorderSide(color: orange.bright, width: 2),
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
        title: Text('Delete ${m.name}?'),
        content: Text('It leaves your rotation for good. Breaks you already took keep their time.'),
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
      child: Text(t, style: ts(17, w: w7)),
    );
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            topBar(context, Ph.caretLeft, widget.move == null ? 'Add a move' : 'Edit move'),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(24, 4, 24, 20),
                children: [
                  label('Name'),
                  TextField(
                    controller: name,
                    style: ts(17),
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
                          icon: Icon(Ph.minus, size: 22, color: orange.bright),
                        ),
                        Expanded(
                          child: Text(
                            m.timed ? countdown(m.amount * 1000) : '${m.amount} reps',
                            textAlign: TextAlign.center,
                            style: ts(24, w: w8).copyWith(fontFeatures: tabular),
                          ),
                        ),
                        IconButton(
                          tooltip: 'More',
                          onPressed: () => setState(() => m = m.copy(amount: m.amount + step)),
                          icon: Icon(Ph.plus, size: 22, color: orange.bright),
                        ),
                      ],
                    ),
                  ),
                  label('How to do it'),
                  TextField(
                    controller: how,
                    style: ts(17, h: 1.45),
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
                              Text('In rotation', style: ts(17, w: w7)),
                              Text('Off keeps it here without picking it for breaks', style: ts(15, c: n500)),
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
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
              child: Column(
                children: [
                  Primary('Save', icon: Ph.check, onTap: name.text.trim().isEmpty ? null : _save),
                  if (widget.move != null) ...[
                    const SizedBox(height: 10),
                    Primary('Delete move', h: 52, fs: 16, color: fail, onTap: _delete),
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
