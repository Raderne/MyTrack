// The Bad Habits module's tabs: Habits, Stats, Settings — plus the habit icons and Dr. Layla.
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/ph.dart';
import '../core/theme.dart';
import '../core/update.dart';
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

class Tabs extends StatefulWidget {
  const Tabs({super.key});
  @override
  State<Tabs> createState() => _TabsState();
}

class _TabsState extends State<Tabs> {
  var tab = 0;

  @override
  Widget build(BuildContext context) {
    const nav = [
      (Ph.listChecks, PhFill.listChecks, 'Habits'),
      (Ph.chartBar, PhFill.chartBar, 'Stats'),
      (Ph.gearSix, PhFill.gearSix, 'Settings'),
    ];
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListenableBuilder(
          listenable: store,
          // Not const: a const tab is the same instance every time, so Flutter would skip rebuilding it
          // and store changes (ticking clocks, toggles, deletes) wouldn't show until the tab is reopened.
          // ignore: prefer_const_constructors
          builder: (_, _) => [Home(), Stats(), Settings()][tab],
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

Color statusColor(HabitView v) => v.target == null ? n400 : (v.beat ? a300 : fail);

// ——— tabs ———

class Home extends StatelessWidget {
  const Home({super.key});
  @override
  Widget build(BuildContext context) {
    final views = store.views;
    return page([
      pageTitle(
        todayLabel(DateTime.now()),
        'Habits',
        trailing: SizedBox.square(
          dimension: 40,
          child: IconButton.outlined(
            onPressed: () => openAdd(context),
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
        margin: const EdgeInsets.only(bottom: 16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: n800),
          gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [a900, surface]),
        ),
        child: Row(
          children: [
            Doctor(switch (views.where((v) => v.beat).length) {
              _ when views.isEmpty => Mood.idle,
              final n when n == views.length => Mood.cheer,
              0 => Mood.wag,
              _ => Mood.thumbs,
            }),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${views.where((v) => v.beat).length}/${views.length}',
                    style: ts(26, w: w5, c: a300).copyWith(fontFeatures: tabular),
                  ),
                  Text(
                    'have already beaten their ${store.prefs['beatBest']! ? 'best' : 'last interval'}. '
                    'The rest fail if you slip now.',
                    style: ts(12, c: n300, h: 1.35),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      if (views.isEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 24),
          child: Text('Nothing tracked yet. Tap + to start a clock.', style: ts(13, c: n500)),
        ),
      for (final v in views)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Card2(
            pad: const EdgeInsets.fromLTRB(16, 14, 16, 13),
            onTap: () => openDetail(context, v.habit.id),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(color: a900, borderRadius: BorderRadius.circular(10)),
                      child: Icon(iconOf(v.habit.icon), size: 17, color: a300),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(v.habit.name, style: ts(14, w: w5)),
                    ),
                    const Icon(PhFill.flame, size: 13, color: accent),
                    const SizedBox(width: 3),
                    Text('${v.streak}', style: ts(13, c: n400)),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  fmt(v.el),
                  style: ts(26, w: w5, ls: -0.02).copyWith(fontFeatures: tabular),
                ),
                const SizedBox(height: 8),
                Bar(v.pct),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Text(v.statusText, style: ts(11.5, c: statusColor(v))),
                    ),
                    Text(v.targetText, style: ts(11.5, c: n500)),
                  ],
                ),
              ],
            ),
          ),
        ),
    ]);
  }
}

class Stats extends StatelessWidget {
  const Stats({super.key});
  @override
  Widget build(BuildContext context) {
    final views = store.views, now = store.now;
    final pass = views.fold(0, (n, v) => n + v.outcomes.where((o) => o).length);
    final fails = views.fold(0, (n, v) => n + v.outcomes.where((o) => !o).length);
    final weekSlips = store.habits.fold(0, (n, h) => n + h.slips.where((t) => t > now - 7 * 24 * hour).length);
    final rate = pass / max(1, pass + fails);
    Widget stat(String n, Color c, String label) => Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: n,
            style: ts(17, w: w5, c: c),
          ),
          TextSpan(text: ' $label'),
        ],
      ),
      style: ts(12, c: n400),
    );

    return page([
      pageTitle('All habits', 'Stats'),
      Card2(
        pad: const EdgeInsets.all(16),
        child: Row(
          children: [
            SizedBox.square(
              dimension: 96,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox.expand(
                    child: CircularProgressIndicator(
                      value: rate,
                      strokeWidth: 7,
                      color: accent,
                      backgroundColor: fail.withValues(alpha: .55),
                    ),
                  ),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('${(rate * 100).round()}%', style: ts(22, w: w5)),
                      Text('pass rate', style: ts(10, c: n500)),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 18),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 8,
                children: [
                  stat(
                    '$pass',
                    text,
                    store.prefs['beatBest']! ? 'intervals that beat your best' : 'intervals longer than the one before',
                  ),
                  stat('$fails', fail, 'fails'),
                  stat('$weekSlips', text, 'slips in the last 7 days'),
                ],
              ),
            ),
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(0, 20, 0, 8),
        child: Text('Last 8 intervals per habit', style: ts(12, w: w5)),
      ),
      for (final v in views) ...[_StatCard(v), const SizedBox(height: 8)],
    ]);
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard(this.v);
  final HabitView v;
  @override
  Widget build(BuildContext context) {
    final o = v.outcomes, last8 = o.sublist(max(0, o.length - 8));
    final g = v.ints.length > 1 ? ((v.ints.last / v.ints.first - 1) * 100).round() : 0;
    final avg = v.ints.isEmpty ? '—' : fmt(v.ints.reduce((a, b) => a + b) ~/ v.ints.length);
    return Card2(
      pad: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      onTap: () => openDetail(context, v.habit.id),
      child: Column(
        children: [
          Row(
            children: [
              Icon(iconOf(v.habit.icon), size: 14, color: a300),
              const SizedBox(width: 8),
              Expanded(
                child: Text(v.habit.name, style: ts(13, w: w5)),
              ),
              Text('${g >= 0 ? '+' : ''}$g% since start', style: ts(12, c: g >= 0 ? a300 : fail)),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(0, 10, 0, 8),
            child: Row(
              spacing: 6,
              children: [
                for (var i = 0; i < 8; i++)
                  Expanded(
                    child: Container(
                      height: 8,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(4),
                        color: switch (i - (8 - last8.length)) {
                          < 0 => n800,
                          final j => last8[j] ? accent : fail.withValues(alpha: .6),
                        },
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Best ${v.bestInterval == null ? '—' : fmt(v.bestInterval!)}', style: ts(11.5, c: n500)),
              Text('Avg $avg', style: ts(11.5, c: n500)),
            ],
          ),
        ],
      ),
    );
  }
}

class Settings extends StatelessWidget {
  const Settings({super.key});
  @override
  Widget build(BuildContext context) {
    const toggles = [
      ('beatBest', 'Beat my best time', 'Off: only the interval right before counts'),
      ('passAlert', 'Notify when I beat my bar', 'The moment the clock passes it'),
      ('nearAlert', 'Warn before the danger zone', "30 min before you'd beat it — hold on"),
      ('summary', 'Daily summary', '9:00 pass / fail report'),
      ('seconds', 'Show seconds on widgets', 'Under one hour only'),
      ('haptics', 'Haptic on log', 'Heavy buzz on a fail'),
    ];
    return page([
      pageTitle('Preferences', 'Settings'),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        margin: const EdgeInsets.only(bottom: 16),
        decoration: BoxDecoration(color: a900, borderRadius: BorderRadius.circular(14)),
        child: Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: 'Rule:',
                style: ts(12, w: w5),
              ),
              TextSpan(
                text:
                    ' an interval passes only if it is longer than '
                    '${store.prefs['beatBest']! ? 'your best interval so far' : 'the previous interval'}. '
                    'Equal or shorter is a fail and resets the streak.',
              ),
            ],
          ),
          style: ts(12, c: a200, h: 1.5),
        ),
      ),
      Card2(
        pad: const EdgeInsets.symmetric(horizontal: 14),
        child: Column(
          children: [
            for (final (key, label, sub) in toggles)
              Semantics(
                key: ValueKey('pref-$key'),
                toggled: store.prefs[key],
                child: InkWell(
                  onTap: () => store.setPref(key, !store.prefs[key]!),
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(label, style: ts(13.5, w: w5)),
                                  const SizedBox(height: 1),
                                  Text(sub, style: ts(11.5, c: n500)),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            Toggle(store.prefs[key]!),
                          ],
                        ),
                      ),
                      const FadeRule(),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(0, 20, 0, 8),
        child: Text('About', style: ts(12, w: w5)),
      ),
      Card2(
        pad: const EdgeInsets.symmetric(horizontal: 14),
        child: ListenableBuilder(
          listenable: Listenable.merge([appVersion, updateStatus]),
          builder: (context, _) => Column(
            children: [
              _InfoRow('Version', appVersion.value.isEmpty ? '—' : appVersion.value),
              const FadeRule(),
              InkWell(
                onTap: () => latest != null ? showUpdate(context) : checkForUpdate(),
                child: _InfoRow('Check for updates', updateStatus.value, icon: Ph.arrowsClockwise),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 24),
      Primary(
        'Export history (CSV)',
        icon: Ph.export,
        h: 44,
        fs: 14,
        color: text,
        border: divider,
        onTap: () async {
          await Clipboard.setData(ClipboardData(text: await store.exportCsv()));
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('History copied as CSV')));
          }
        },
      ),
      const SizedBox(height: 8),
      Primary(
        'Reset all intervals',
        h: 44,
        fs: 14,
        color: const Color(0xFFF2A2A3),
        border: fail.withValues(alpha: .5),
        onTap: () async {
          final ok = await showDialog<bool>(
            context: context,
            builder: (c) => AlertDialog(
              backgroundColor: surface,
              title: const Text('Reset all intervals?'),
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
    ]);
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow(this.label, this.sub, {this.icon});
  final String label, sub;
  final IconData? icon;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 13),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: ts(13.5, w: w5)),
              const SizedBox(height: 1),
              Text(sub, style: ts(11.5, c: latest != null && icon != null ? a300 : n500)),
            ],
          ),
        ),
        if (icon != null) Icon(icon, size: 18, color: n500),
      ],
    ),
  );
}
