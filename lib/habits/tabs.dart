// The Bad Habits pages: the Habits tab, its pieces of Today and You, and the interval stats.
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/format.dart';
import '../core/ph.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import 'icons.dart';
import 'logic.dart';
import 'screens.dart';
import 'store.dart';
import 'wick.dart';

// ——— pages ———

/// The Habits tab: a block per habit. The one nearest its bar gets the whole fight, Wick against the Murk; the others
/// only show how far their light has come.
class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  var _views = store.views;
  (int id, Turn turn)? _play; // what just happened, until it has been shown

  @override
  void didUpdateWidget(Home old) {
    super.didUpdateWidget(old);
    final was = {for (final v in _views) v.habit.id: v}, shown = _featured?.habit.id;
    _views = store.views;
    if (_play != null && !_views.any((v) => v.habit.id == _play!.$1)) _play = null;
    if (!store.ticking || MediaQuery.disableAnimationsOf(context)) return;
    for (final v in _views) {
      final id = v.habit.id, w = was[id];
      if (w == null) continue;
      if (v.ints.length > w.ints.length) {
        _play = (id, Turn.slip(w.target == null ? 0 : w.pct));
      } else if (v.beat && !w.beat && id == shown && v.target == w.target) {
        _play = (id, const Turn.best());
      }
    }
  }

  /// Whose fight is on: the one something just happened to, or else the one nearest its bar.
  HabitView? get _featured {
    double near(HabitView v) => v.beat ? -2 : (v.target == null ? -1 : v.pct);
    return _views.where((v) => v.habit.id == _play?.$1).firstOrNull ??
        _views.fold<HabitView?>(null, (a, v) => a == null || near(v) > near(a) ? v : a);
  }

  @override
  Widget build(BuildContext context) {
    final shown = _featured, many = _views.length > 1;
    final (title, sub) = _next(_views);
    return BlockPage(
      head: pageTitle(
        'Habits',
        sub: many ? title : null,
        trailing: RoundButton(Ph.plus, 'Add a habit', () => openAdd(context)),
      ),
      blocks: [
        for (final (i, v) in _views.indexed)
          v == shown
              ? _fightBlock(
                  context,
                  v,
                  i,
                  small: _views.length > 2,
                  turn: _play?.$2,
                  onDone: () => mounted ? setState(() => _play = null) : null,
                )
              : habitBlock(context, v, i),
        if (!many) ...[
          if (shown == null) Block(pad: EdgeInsets.zero, child: Drawn.empty()),
          Block.sheet(
            pad: const EdgeInsets.fromLTRB(24, 28, 24, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(title, style: ts(28, w: w8, ls: -0.02, h: 1.08)),
                const SizedBox(height: 8),
                Text(sub, style: ts(17, c: n300, h: 1.4)),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

Color _field(int i) => i.isOdd ? lilac.alt : lilac.field;

/// Tappable but see-through, so what's painted under it shows and the touch still ripples on top.
Widget _tap(VoidCallback? onTap, Widget child) => Material(
  type: MaterialType.transparency,
  child: InkWell(onTap: onTap, child: child),
);

/// A block that Wick's light fills up to [pct]; null is still dark.
Block _litBlock(
  double? pct,
  int seed, {
  Color? color,
  required EdgeInsets pad,
  VoidCallback? onTap,
  required Widget child,
}) => Block(
  color: color,
  pct: pct,
  drawn: true,
  pad: EdgeInsets.zero,
  child: Stack(
    fit: StackFit.passthrough,
    children: [
      Positioned.fill(
        child: CustomPaint(
          painter: LightPainter(
            (w) => switch (pct) {
              null => null,
              >= 1 => w + 50,
              final p => w * p,
            },
            seed: seed,
            seg: 48,
          ),
        ),
      ),
      _tap(onTap, Padding(padding: pad, child: child)),
    ],
  ),
);

/// A habit's clock with the fight under it. [small] leaves room for the blocks below.
Block _fightBlock(BuildContext context, HabitView v, int i, {bool small = false, Turn? turn, VoidCallback? onDone}) {
  Widget side(Widget child) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 24),
    child: SizedBox(width: double.infinity, child: child),
  );
  return Block(
    color: _field(i),
    pct: v.target == null ? null : v.pct,
    drawn: true,
    pad: EdgeInsets.zero,
    child: Fight(
      v,
      key: ValueKey(v.habit.id),
      turn: turn,
      onDone: onDone,
      z: small ? .73 : 1,
      ground: _field(i),
      builder: (scene) => _tap(
        () => openDetail(context, v.habit.id),
        Padding(
          padding: EdgeInsets.only(top: small ? 22 : 24, bottom: small ? 16 : 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              side(_name(v)),
              SizedBox(height: small ? 12 : 20),
              side(Big(fmt(v.el), size: small ? 80 : 112)),
              SizedBox(height: small ? 8 : 10),
              side(Text('since ${_since(v)}', style: ts(17, w: w5))),
              const SizedBox(height: 16),
              scene,
              const SizedBox(height: 14),
              side(_status(v)),
            ],
          ),
        ),
      ),
    ),
  );
}

/// One habit's clock without the fight, here and on Today: its light, and who's in the dark beyond it. [i] is its place
/// in the stack.
Block habitBlock(BuildContext context, HabitView v, int i, {double size = 60}) => _litBlock(
  v.target == null ? null : v.pct, // a first gap has nothing to fill up to
  i,
  color: _field(i),
  pad: const EdgeInsets.fromLTRB(24, 20, 24, 14),
  onTap: () => openDetail(context, v.habit.id),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _name(v),
      const SizedBox(height: 4),
      Row(
        spacing: 12,
        children: [
          Expanded(child: Big(fmt(v.el), size: size)),
          Drawn.peek(past: v.beat),
        ],
      ),
      const SizedBox(height: 2),
      _status(v),
    ],
  ),
);

Widget _name(HabitView v) => Row(
  children: [
    Icon(iconOf(v.habit.icon), size: 24),
    const SizedBox(width: 12),
    Expanded(
      child: Text(
        v.habit.name,
        style: ts(19, w: w7),
        overflow: TextOverflow.ellipsis,
      ),
    ),
    const Icon(Ph.caretRight, size: 20),
  ],
);

Widget _status(HabitView v) => Wrap(
  alignment: WrapAlignment.spaceBetween,
  spacing: 12,
  children: [
    Text(v.statusText, style: ts(16, w: w7)),
    if (v.target != null) Text(v.targetText, style: ts(16, w: w7)),
  ],
);

/// "Tuesday, 7:43 AM", or "Nov 17, 7:43 AM" once that's more than a week back.
String _since(HabitView v) {
  final d = DateTime.fromMillisecondsSinceEpoch(v.habit.slips.last);
  final time = shortStamp(d).split(' ').skip(1).join(' ');
  return '${v.el < 7 * 24 * hour ? weekdays[d.weekday - 1] : shortDate(d)}, $time';
}

/// What beats the bar next: a sheet under one habit, a line under the title for several.
(String title, String sub) _next(List<HabitView> views) {
  final n = views.where((v) => v.beat).length, bar = store.prefs['beatBest']! ? 'best' : 'last gap';
  return switch (views) {
    [] => ('Start your first clock', 'Tap + and add something you want to do less.'),
    [final v] => switch (lookOf(v)) {
      Look.first => ('Your clock is running', 'This first gap sets the bar to beat.'),
      Look.past => ('You beat your $bar', 'That makes ${v.streak} in a row. Keep going.'),
      Look.slipped => (
        'One ember is enough',
        'A new gap has started. Get past ${fmt(v.target!)} ${v.best ? 'for a new best' : 'to beat your last'}.',
      ),
      Look.way => (
        'Make every gap longer',
        v.streak == 0
            ? 'Get past ${fmt(v.target!)} and you start a new streak.'
            : 'Get past ${fmt(v.target!)} and you have ${v.streak + 1} in a row.',
      ),
    },
    _ when n == views.length => ('All past your $bar', ''),
    _ when n == 0 => ('Make every gap longer', ''),
    _ => ('$n of ${views.length} past your $bar', ''),
  };
}

/// Bad Habits' blocks on the Today feed: every clock.
List<Block> habitsToday(BuildContext context) {
  final views = store.views;
  if (views.isEmpty) {
    return [
      Block(
        onTap: () => openAdd(context),
        child: Row(
          children: [
            Expanded(
              child: Text('Track something you want to do less', style: ts(22, w: w8, ls: -0.01, h: 1.15)),
            ),
            const SizedBox(width: 16),
            const Icon(Ph.plus, size: 24),
          ],
        ),
      ),
    ];
  }
  return [for (final (i, v) in views.indexed) habitBlock(context, v, i, size: views.length > 1 ? 60 : 78)];
}

(int pass, int all) _tally() {
  final o = [for (final v in store.views) ...v.outcomes];
  return (o.where((x) => x).length, o.length);
}

String _tallyText(int pass, int all) => all == 0
    ? 'Your second gap is the first that counts'
    : '$pass of $all gaps beat your ${store.prefs['beatBest']! ? 'best' : 'last'}';

/// The share of gaps that beat the bar, on You. Opens the full stats.
Block passRate({VoidCallback? onTap}) {
  final (pass, all) = _tally();
  final rate = pass / max(1, all);
  return _litBlock(
    pass == 0 ? null : rate,
    2,
    pad: const EdgeInsets.fromLTRB(24, 24, 24, 28),
    onTap: onTap,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text('Bad habits', style: ts(17, w: w7)),
            ),
            const Icon(Ph.caretRight, size: 20),
          ],
        ),
        const SizedBox(height: 12),
        Big(all == 0 ? '—' : '${(rate * 100).round()}%'),
        const SizedBox(height: 10),
        Text(_tallyText(pass, all), style: ts(17, w: w6)),
      ],
    ),
  );
}

void openStats(BuildContext context) => Navigator.push(context, MaterialPageRoute(builder: (_) => const Stats()));

/// Every habit's last 8 gaps, opened from the pass rate on You.
class Stats extends StatelessWidget {
  const Stats({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    body: ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final (pass, all) = _tally();
        final week = store.habits.fold(0, (n, h) => n + h.slips.where((t) => t > store.now - 7 * 24 * hour).length);
        return BlockPage(
          top: lilac.field,
          head: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              topBar(context, Ph.caretLeft, 'Habit stats'),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 26),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 6,
                  children: [
                    Big(all == 0 ? '—' : '${(pass / all * 100).round()}%', size: 104),
                    Text(_tallyText(pass, all), style: ts(17, w: w7)),
                    Text('${plural(week, 'slip')} in the last 7 days', style: ts(17, w: w5)),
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
                  sectionHead('Last 8 gaps', top: 4),
                  lined([for (final v in store.views) _StatRow(v)]),
                ],
              ),
            ),
          ],
        );
      },
    ),
  );
}

class _StatRow extends StatelessWidget {
  const _StatRow(this.v);
  final HabitView v;
  @override
  Widget build(BuildContext context) {
    final o = v.outcomes, last8 = o.sublist(max(0, o.length - 8));
    final g = v.ints.length > 1 ? ((v.ints.last / v.ints.first - 1) * 100).round() : 0;
    final avg = v.ints.isEmpty ? '—' : fmt(v.ints.reduce((a, b) => a + b) ~/ v.ints.length);
    return InkWell(
      onTap: () => openDetail(context, v.habit.id),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            Row(
              children: [
                Icon(iconOf(v.habit.icon), size: 22),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(v.habit.name, style: ts(17, w: w7)),
                ),
                const SizedBox(width: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 160),
                  child: Text('${g >= 0 ? '+' : ''}$g% since start', style: ts(15, c: n500)),
                ),
              ],
            ),
            Row(
              spacing: 6,
              children: [
                for (var i = 0; i < 8; i++)
                  Expanded(
                    child: Container(
                      height: 14,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(7),
                        color: switch (i - (8 - last8.length)) {
                          < 0 => n900,
                          final j => last8[j] ? lilac.bright : lilac.fill,
                        },
                      ),
                    ),
                  ),
              ],
            ),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 12,
              children: [
                Text('Best ${v.bestInterval == null ? '—' : fmt(v.bestInterval!)}', style: ts(15, w: w6)),
                Text('Average $avg', style: ts(15, w: w6)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Bad Habits' settings, opened from You: what a gap has to beat, then the switches.
class HabitSettings extends StatelessWidget {
  const HabitSettings({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    body: ListenableBuilder(
      listenable: store,
      builder: (context, _) => BlockPage(
        top: lilac.field,
        head: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            topBar(context, Ph.caretLeft, 'Habit settings'),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 10, 24, 26),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('A gap counts when it beats', style: ts(24, w: w8, ls: -0.02, h: 1.1)),
                  const SizedBox(height: 16),
                  Segmented(
                    const ['My best', 'The one before'],
                    selected: store.prefs['beatBest']! ? 0 : 1,
                    onTap: (i) => store.setPref('beatBest', i == 0),
                  ),
                  const SizedBox(height: 12),
                  Text('Equal or shorter resets your streak.', style: ts(16, w: w5, h: 1.4)),
                ],
              ),
            ),
          ],
        ),
        blocks: [
          Block.sheet(
            pad: const EdgeInsets.fromLTRB(24, 14, 24, 24),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: habitSettings(context)),
          ),
        ],
      ),
    ),
  );
}

List<Widget> habitSettings(BuildContext context) {
  const toggles = [
    ('passAlert', 'New best alert', 'The moment you pass the bar'),
    ('nearAlert', 'Almost there alert', '30 min before you pass it'),
    ('summary', 'Daily summary', 'Every day at 9:00'),
    ('seconds', 'Seconds on widgets', 'Only in the first hour'),
    ('haptics', 'Buzz when I log', 'Stronger when a gap falls short'),
  ];
  return [
    lined([
      for (final (key, label, sub) in toggles)
        ToggleRow(
          label,
          sub,
          key: ValueKey('pref-$key'),
          on: store.prefs[key]!,
          onTap: () => store.setPref(key, !store.prefs[key]!),
        ),
    ]),
    const SizedBox(height: 16),
    Primary(
      'Export history (CSV)',
      icon: Ph.export,
      onTap: () async {
        await Clipboard.setData(ClipboardData(text: await store.exportCsv()));
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('History copied as CSV')));
        }
      },
    ),
    const SizedBox(height: 10),
    Primary(
      'Reset all gaps',
      h: 52,
      fs: 16,
      color: fail,
      onTap: () async {
        final ok = await confirm(
          context,
          'Reset all gaps?',
          'Every logged slip is deleted and all clocks restart now. This cannot be undone.',
          'Reset',
        );
        if (ok) await store.resetAll();
      },
    ),
  ];
}
