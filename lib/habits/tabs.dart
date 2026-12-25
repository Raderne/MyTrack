// The Bad Habits pages: the Habits list, its pieces of Today and You, the interval stats, the habit icons and Dr. Layla.
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/format.dart';
import '../core/ph.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import 'logic.dart';
import 'screens.dart';
import 'store.dart';

final icons = <String, IconData>{
  'ph-cigarette': Ph.cigarette,
  'ph-device-mobile': Ph.deviceMobile,
  'ph-cookie': Ph.cookie,
  'ph-moon': Ph.moon,
  'ph-wine': Ph.wine,
  'ph-game-controller': Ph.gameController,
  'ph-coffee': Ph.coffee,
  'ph-hamburger': Ph.hamburger,
  'ph-shopping-cart': Ph.shoppingCart,
  'ph-television': Ph.television,
  'ph-hand': Ph.hand,
  'ph-lightning': Ph.lightning,
};
IconData iconOf(String key) => icons[key] ?? Ph.hand;

/// Dr. Layla, the pixel mascot. `assets/sprites/layla.png` holds one 64×48 animation per row, in [Mood] order.
/// The sheet comes from the Dr. Stop Sprite artifact; frame counts and fps here must match it.
enum Mood { idle, stop, wag, thumbs, cheer, okay }

const _frames = [8, 8, 6, 6, 6, 8], _fps = [6, 7, 8, 6, 8, 6];

class Doctor extends StatefulWidget {
  const Doctor(this.mood, {super.key, this.scale = 2});
  final Mood mood;
  final double scale;
  @override
  State<Doctor> createState() => _DoctorState();
}

class _DoctorState extends State<Doctor> with SingleTickerProviderStateMixin {
  static final _sheet = rootBundle
      .load('assets/sprites/layla.png')
      .then((d) => decodeImageFromList(d.buffer.asUint8List()));
  ui.Image? _img;
  int _ms = 0, _onceAt = -1; // _onceAt: when a tap started the STOP sign, -1 when not playing
  late final _ticker = createTicker((d) => setState(() => _ms = d.inMilliseconds));

  @override
  void initState() {
    super.initState();
    _sheet.then((i) {
      if (!mounted) return;
      setState(() => _img = i);
      if (store.ticking) _ticker.start();
    });
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = Size(64 * widget.scale, 48 * widget.scale);
    if (_img == null) return SizedBox.fromSize(size: s);
    var m = widget.mood.index, t = _ms;
    if (_onceAt >= 0 && _ms - _onceAt < _frames[1] * 1000 ~/ _fps[1]) {
      m = Mood.stop.index;
      t = _ms - _onceAt;
    }
    final col = (t * _fps[m] ~/ 1000) % _frames[m];
    return GestureDetector(
      onTap: () => setState(() => _onceAt = _ms),
      child: CustomPaint(size: s, painter: _Frame(_img!, m, col)),
    );
  }
}

class _Frame extends CustomPainter {
  _Frame(this.img, this.row, this.col);
  final ui.Image img;
  final int row, col;
  @override
  void paint(Canvas c, Size s) => c.drawImageRect(
    img,
    Rect.fromLTWH(col * 64.0, row * 48.0, 64, 48),
    Offset.zero & s,
    Paint()..filterQuality = FilterQuality.none,
  );
  @override
  bool shouldRepaint(_Frame o) => o.row != row || o.col != col || o.img != img;
}

// ——— pages ———

/// The Habits tab: a block per habit, and Dr. Layla on what comes next.
class Home extends StatelessWidget {
  const Home({super.key});
  @override
  Widget build(BuildContext context) {
    final views = store.views;
    return BlockPage(
      head: pageTitle('Habits', trailing: RoundButton(Ph.plus, 'Add a habit', () => openAdd(context))),
      blocks: [
        for (final (i, v) in views.indexed) habitBlock(context, v, i, size: views.length > 1 ? 84 : 112, since: true),
        Block.sheet(pad: const EdgeInsets.fromLTRB(24, 28, 0, 0), child: _Next(views)),
      ],
    );
  }
}

/// One habit's clock as a block that fills up on the way to the bar. [i] is its place in the stack.
Block habitBlock(BuildContext context, HabitView v, int i, {double size = 78, bool since = false}) => Block(
  color: i.isOdd ? lilac.alt : lilac.field,
  pct: v.target == null ? null : v.pct, // a first gap has nothing to fill up to
  onTap: () => openDetail(context, v.habit.id),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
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
      ),
      SizedBox(height: since ? 20 : 12),
      Big(fmt(v.el), size: size),
      if (since) ...[const SizedBox(height: 10), Text('since ${_since(v)}', style: ts(17, w: w5))],
      SizedBox(height: since ? 18 : 12),
      SizedBox(
        width: double.infinity,
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 12,
          children: [
            Text(v.statusText, style: ts(16, w: w7)),
            if (v.target != null) Text(v.targetText, style: ts(16, w: w7)),
          ],
        ),
      ),
    ],
  ),
);

/// "Tuesday, 7:43 AM", or "Nov 17, 7:43 AM" once that's more than a week back.
String _since(HabitView v) {
  final d = DateTime.fromMillisecondsSinceEpoch(v.habit.slips.last);
  final time = shortStamp(d).split(' ').skip(1).join(' ');
  return '${v.el < 7 * 24 * hour ? weekdays[d.weekday - 1] : shortDate(d)}, $time';
}

/// The foot of the Habits tab: what beats the bar next, said by Dr. Layla.
class _Next extends StatelessWidget {
  const _Next(this.views);
  final List<HabitView> views;
  @override
  Widget build(BuildContext context) {
    final n = views.where((v) => v.beat).length, bar = store.prefs['beatBest']! ? 'best' : 'last gap';
    final (mood, title, sub) = switch (views) {
      [] => (Mood.idle, 'Start your first clock', 'Tap + and add something you want to do less.'),
      [final v] when v.target == null => (Mood.okay, 'Your clock is running', 'This first gap sets the bar to beat.'),
      [final v] when v.beat => (Mood.cheer, 'You beat your $bar', 'That makes ${v.streak} in a row. Keep going.'),
      [final v] => (
        Mood.wag,
        'Make every gap longer',
        v.streak == 0
            ? 'Get past ${fmt(v.target!)} and you start a new streak.'
            : 'Get past ${fmt(v.target!)} and you have ${v.streak + 1} in a row.',
      ),
      _ when n == views.length => (Mood.cheer, 'All past your $bar', 'Every minute now makes it longer.'),
      _ when n == 0 => (Mood.wag, 'Make every gap longer', 'None of your ${views.length} habits is past its $bar yet.'),
      _ => (Mood.thumbs, '$n of ${views.length} past your $bar', 'The rest are still on the way.'),
    };
    return Column(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(right: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: ts(28, w: w8, ls: -0.02, h: 1.08)),
              const SizedBox(height: 8),
              Text(sub, style: ts(17, c: n300, h: 1.4)),
            ],
          ),
        ),
        // Only the lower part of the sprite's cell takes room; her STOP sign may reach up beside the text.
        SizedBox(
          height: 160,
          child: OverflowBox(
            alignment: Alignment.bottomRight,
            minWidth: 0,
            minHeight: 0,
            maxWidth: 64 * 5,
            maxHeight: 48 * 5,
            // The cell is wider than she is; this brings her to the screen's edge.
            child: Transform.translate(offset: const Offset(50, 0), child: Doctor(mood, scale: 5)),
          ),
        ),
      ],
    );
  }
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
  return Block(
    pct: rate,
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
                    Text('$week slip${week == 1 ? '' : 's'} in the last 7 days', style: ts(17, w: w5)),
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
        final ok = await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: const Text('Reset all gaps?'),
            content: const Text('Every logged slip is deleted and all clocks restart now. This cannot be undone.'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
              TextButton(
                onPressed: () => Navigator.pop(c, true),
                style: TextButton.styleFrom(foregroundColor: fail),
                child: const Text('Reset'),
              ),
            ],
          ),
        );
        if (ok == true) await store.resetAll();
      },
    ),
  ];
}
