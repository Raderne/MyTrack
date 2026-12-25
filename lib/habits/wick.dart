// Wick and the Murk: the little lantern who pushes the dark back, and the dark. Drawn on the claude.ai artifact
// "MyTrack habit fighters"; `assets/wick.json` holds its shapes and keyframes. Every actor in it stands on y = 0 at
// x = 0, so the scenes here only say who is where, and when.
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../core/theme.dart';
import 'logic.dart';
import 'store.dart';

// ——— the drawings ———

/// One moving part over time: a transform (x, y, turn, skew, scale x, scale y) or, with a single value, an opacity.
class _Track {
  _Track(List<dynamic> j, List<Curve> eases)
    : len = (j.first as num).toDouble(),
      keys = [
        for (final k in j.skip(1)) [for (final n in k as List) (n as num).toDouble()],
      ],
      curves = [
        for (final k in j.skip(1))
          switch ((k as List).last as int) {
            -1 => const Threshold(1), // holds until the next key
            -2 => Curves.linear,
            final e => eases[e],
          },
      ];
  final double len;
  final List<List<double>> keys; // time, then the values, then the ease (see [curves])
  final List<Curve> curves;

  List<double> at(double t) {
    t %= len;
    var i = keys.length - 1;
    while (i > 0 && keys[i][0] > t) {
      i--;
    }
    final a = keys[i], b = keys[min(i + 1, keys.length - 1)], d = b[0] - a[0];
    final k = d <= 0 ? 0.0 : curves[i].transform(((t - a[0]) / d).clamp(0.0, 1.0));
    return [for (var n = 1; n < a.length - 1; n++) a[n] + (b[n] - a[n]) * k];
  }
}

/// A group of parts, or one shape.
class _Node {
  _Node(Map<String, dynamic> j, List<_Track> tracks)
    : matrix = switch (j['m']) {
        final List<dynamic> m => _matrix([for (final n in m) (n as num).toDouble()]),
        _ => null,
      },
      track = switch (j['a']) {
        final int i => tracks[i],
        _ => null,
      },
      clip = switch (j['c']) {
        final List<dynamic> r => _rect(r),
        _ => null,
      },
      kids = [for (final k in (j['n'] ?? const []) as List) _Node(k as Map<String, dynamic>, tracks)],
      path = _shape(j),
      fill = j['f'] as int?,
      stroke = j['s'] == null
          ? null
          : (Paint()
              ..color = Color(0xFF000000 | (j['s'] as int))
              ..style = PaintingStyle.stroke
              ..strokeWidth = (j['w'] as num).toDouble()
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round);
  final Float64List? matrix;
  final _Track? track;
  final Rect? clip;
  final List<_Node> kids;
  final Path? path;
  final int? fill; // 0 is the block's own colour
  final Paint? stroke;

  void paint(Canvas c, double t, Color ground) {
    if (path case final p?) {
      if (fill case final f?) c.drawPath(p, Paint()..color = f == 0 ? ground : Color(0xFF000000 | f));
      if (stroke case final s?) c.drawPath(p, s);
      return;
    }
    final v = track?.at(t);
    if (v != null && v.length == 1 && v[0] < .01) return;
    c.save();
    if (matrix case final m?) c.transform(m);
    var layer = false;
    if (v != null && v.length > 1) {
      c.translate(v[0], v[1]);
      if (v[2] != 0) c.rotate(v[2] * pi / 180);
      if (v[3] != 0) c.skew(tan(v[3] * pi / 180), 0);
      c.scale(v[4], v[5]);
    } else if (v != null && v[0] < .99) {
      layer = true;
      c.saveLayer(null, Paint()..color = Color.fromRGBO(0, 0, 0, v[0]));
    }
    if (clip case final r?) c.clipRect(r);
    for (final k in kids) {
      k.paint(c, t, ground);
    }
    if (layer) c.restore();
    c.restore();
  }

  static Float64List _matrix(List<double> m) =>
      Float64List.fromList([m[0], m[1], 0, 0, m[2], m[3], 0, 0, 0, 0, 1, 0, m[4], m[5], 0, 1]);
  static Rect _rect(List<dynamic> r) {
    final [x, y, w, h, ...] = [for (final n in r) (n as num).toDouble()];
    return Rect.fromLTWH(x, y, w, h);
  }

  static Path? _shape(Map<String, dynamic> j) {
    if (j['e'] case final List<dynamic> e) {
      final [x, y, rx, ry] = [for (final n in e) (n as num).toDouble()];
      return Path()..addOval(Rect.fromCenter(center: Offset(x, y), width: rx * 2, height: ry * 2));
    }
    if (j['r'] case final List<dynamic> r) {
      return Path()..addRRect(RRect.fromRectAndRadius(_rect(r), Radius.circular((r[4] as num).toDouble())));
    }
    if (j['p'] case final List<dynamic> ops) {
      final p = Path();
      var i = 0;
      double n() => (ops[i++] as num).toDouble();
      while (i < ops.length) {
        switch (n().toInt()) {
          case 0:
            p.moveTo(n(), n());
          case 1:
            p.lineTo(n(), n());
          case 2:
            p.quadraticBezierTo(n(), n(), n(), n());
          case 3:
            p.cubicTo(n(), n(), n(), n(), n(), n());
          case 4:
            p.close();
          case 5:
            final r = Radius.elliptical(n(), n()), large = n() == 1, sweep = n() == 1;
            p.arcToPoint(Offset(n(), n()), radius: r, largeArc: large, clockwise: sweep);
        }
      }
      return p;
    }
    return null;
  }
}

typedef _Art = Map<String, _Node>;
final Future<_Art> _loading = rootBundle.load('assets/wick.json').then((d) {
  final j = jsonDecode(utf8.decode(d.buffer.asUint8List(d.offsetInBytes, d.lengthInBytes))) as Map<String, dynamic>;
  final eases = [
    for (final e in j['ease'] as List)
      if ([for (final n in e as List) (n as num).toDouble()] case [final a, final b, final c, final d])
        Cubic(a, b, c, d),
  ];
  final tracks = [for (final t in j['tracks'] as List) _Track(t as List, eases)];
  return _art = {
    for (final MapEntry(:key, :value) in (j['actors'] as Map<String, dynamic>).entries)
      key: _Node(value as Map<String, dynamic>, tracks),
  };
});
_Art? _art;

// ——— the light ———

/// The scalloped right edge of the light, from [y] down to [bottom], with its middle on x = 0.
void _scallops(Path p, double y, double bottom, {double seg = 58, double amp = 34, int seed = 0, double x = 0}) {
  final k = max(2, ((bottom - y) / seg).round()), h = (bottom - y) / k;
  final c = [for (var i = 0; i < k; i++) amp * (1 + .3 * sin(i * 2.3 + seed))];
  final e = x + c.reduce((a, b) => a + b) / k / 3;
  p.lineTo(e, y);
  for (var i = 0; i < k; i++) {
    p.quadraticBezierTo(e - c[i], y + h * (i + .5), e, y + h * (i + 1));
  }
}

/// A block's fill: its edge is exactly how far the gap has come.
class LightPainter extends CustomPainter {
  LightPainter(this.edge, {this.seed = 2, this.seg = 58, super.repaint});
  final double? Function(double width) edge;
  final int seed;
  final double seg;
  @override
  void paint(Canvas c, Size s) {
    final e = edge(s.width);
    if (e == null) return;
    final p = Path()..moveTo(-s.width * 2, 0);
    _scallops(p, 0, s.height, seed: seed, seg: seg);
    p.lineTo(-s.width * 2, s.height);
    c.clipRect(Offset.zero & s);
    c.drawPath(p.shift(Offset(e, 0)), Paint()..color = lilac.fill);
  }

  @override
  bool shouldRepaint(LightPainter old) => true;
}

/// The bright room behind Wick, up to [e]: the same edge, with a scalloped top.
void _room(Canvas c, Size s, double e, double top, double inset, Color color, int seed) {
  final p = Path()..moveTo(-s.width * 2, s.height), n = (s.width * 2 / 52).round(), h = (s.width * 2 - inset) / n;
  p.lineTo(-s.width * 2, top);
  for (var i = 0; i < n; i++) {
    final x = -s.width * 2 + h * i;
    p.quadraticBezierTo(x + h / 2, top + 28 * (1 + .3 * sin(i * 1.9 + seed)), x + h, top);
  }
  _scallops(p, top, s.height, seg: 50, amp: 30, seed: seed, x: -inset);
  c.drawPath(p.shift(Offset(e, 0)), Paint()..color = color);
}

// ——— the scene ———

/// Where a gap stands, which is who is winning.
enum Look { first, slipped, way, past }

Look lookOf(HabitView v) => v.target == null
    ? Look.first
    : v.beat
    ? Look.past
    : v.el < hour && v.pct < .1
    ? Look.slipped
    : Look.way;

/// What just happened to a gap, played once: a slip that ended it at [from] of its bar, or the moment it passed the bar.
class Turn {
  const Turn.slip(this.from) : slip = true;
  const Turn.best() : slip = false, from = 1;
  final bool slip;
  final double from;
}

/// Seconds that only pass while on screen, and the drawings once they're loaded.
mixin _Clock<T extends StatefulWidget> on State<T>, SingleTickerProviderStateMixin<T> {
  final now = ValueNotifier(0.0);
  var _last = Duration.zero;
  late final _ticker = createTicker((d) {
    // A pause under another page doesn't count: what was about to play still plays.
    now.value += min((d - _last).inMicroseconds / 1e6, .05);
    _last = d;
    onTick();
  });
  void onTick() {}

  @override
  void initState() {
    super.initState();
    if (_art == null) {
      _loading.then((_) {
        if (mounted) setState(() {});
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final moving = store.ticking && !MediaQuery.disableAnimationsOf(context);
    if (moving && !_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
    if (!moving && _ticker.isActive) _ticker.stop();
  }

  @override
  void dispose() {
    _ticker.dispose();
    now.dispose();
    super.dispose();
  }
}

class _Painter extends CustomPainter {
  _Painter(this.draw, {super.repaint});
  final void Function(Canvas, Size) draw;
  @override
  void paint(Canvas c, Size s) => draw(c, s);
  @override
  bool shouldRepaint(_Painter old) => true;
}

/// The fight over one gap, behind and under the clock. [builder] gets the scene to put in its column, full width.
class Fight extends StatefulWidget {
  const Fight(this.v, {super.key, this.turn, this.onDone, this.z = 1, required this.ground, required this.builder});
  final HabitView v;

  /// Played once, then [onDone].
  final Turn? turn;
  final VoidCallback? onDone;

  /// The size of the figures; 1 is a habit on its own.
  final double z;
  final Color ground;
  final Widget Function(Widget scene) builder;
  @override
  State<Fight> createState() => _FightState();
}

const _io = Cubic(.45, 0, .55, 1), _in = Cubic(.6, 0, .95, .45), _out = Cubic(.16, .8, .3, 1);

/// The moment to show when nothing may move, and where each loop starts.
const _still = {Look.first: 0.0, Look.slipped: 2.9, Look.way: 1.3, Look.past: .9};
const _label = {
  Look.first: 'Wick keeps watch while the Murk stares from the dark',
  Look.slipped: 'Wick shelters one ember while the Murk looks on',
  Look.way: 'Wick pushes the dark back with a match',
  Look.past: 'Wick sweeps up around a small dust bunny',
};

// Beats of the two turns, in seconds: the blow lands, Wick sinks, the ember takes over; Wick turns, the broom is out.
const _blow = .78, _sink = 2.08, _ember = 2.24, _slipEnd = 2.7, _spin = 2.53, _bestEnd = 2.66;

class _FightState extends State<Fight> with SingleTickerProviderStateMixin, _Clock {
  late var _look = lookOf(widget.v);
  late double _since = -_still[_look]!; // when this look began
  double? _turnAt;

  @override
  void initState() {
    super.initState();
    if (widget.turn != null) _start();
  }

  // A slip waits for the page over it to slide away.
  void _start() => _turnAt = now.value + (widget.turn!.slip ? .4 : 0);

  @override
  void didUpdateWidget(Fight old) {
    super.didUpdateWidget(old);
    if (widget.turn != old.turn && widget.turn != null) _start();
    if (widget.turn == null) _turnAt = null;
    final l = lookOf(widget.v);
    if (_turnAt == null && l != _look) {
      _look = l;
      _since = now.value;
    }
  }

  @override
  void onTick() {
    final turn = widget.turn, t = _turnAt;
    if (turn == null || t == null || now.value - t < (turn.slip ? _slipEnd : _bestEnd)) return;
    _look = lookOf(widget.v);
    _since = t + (turn.slip ? _ember : _bestEnd); // the loop that already runs goes on
    _turnAt = null;
    // The parent rebuilds this, so not in the middle of a frame.
    SchedulerBinding.instance.addPostFrameCallback((_) => widget.onDone?.call());
  }

  /// Where the light ends for a share [p] of the bar.
  static double _reach(double p, double w) => p >= 1
      ? w + 50
      : p < .02
      ? -14
      : w * p;
  static double _murkX(double p, double w) => (w * (1 + p) / 2).clamp(w - 86, w - 26);
  static double _murkS(double p, double w) => (w * (1 - p) / 190 * .8).clamp(.36, .8);

  /// Wick's feet: just inside the light, with room for his match to stop short of the Murk.
  static double _wickX(double p, double w) => p >= 1
      ? w * .46
      : p < .04
      ? 88
      : max(62, min(w * p - 62, _murkX(p, w) - 51 * _murkS(p, w) - 172));

  /// Seconds into the turn that's playing.
  double? get _m => _turnAt == null ? null : max(0, now.value - _turnAt!);

  double? _edge(double w) {
    final m = _m;
    if (m == null) return _look == Look.first ? null : _reach(widget.v.pct, w);
    if (!widget.turn!.slip) {
      return _mix(_reach(.99, w), _reach(1, w), const Cubic(.3, 0, .2, 1), m / .8);
    }
    final from = _reach(widget.turn!.from, w), lean = min(from, 205.0);
    return m < _blow
        ? _mix(from, lean, _io, m / .6)
        : _mix(lean, _reach(widget.v.pct, w), const Cubic(.5, 0, .4, 1.25), (m - _blow) / .42);
  }

  static double _mix(double a, double b, Curve c, double t) => a + (b - a) * c.transform(t.clamp(0.0, 1.0));
  static double _fade(double t) => t.clamp(0.0, 1.0);

  void _scene(Canvas c, Size s) {
    final art = _art;
    if (art == null) return;
    final w = s.width, z = widget.z, p = widget.v.pct, m = _m, t = now.value - _since;
    void act(
      String who,
      double x,
      double time, {
      double y = 0,
      double k = 1,
      double sx = 1,
      double sy = 1,
      double o = 1,
    }) {
      if (o <= 0) return;
      if (o < 1) c.saveLayer(null, Paint()..color = Color.fromRGBO(0, 0, 0, o));
      c.save();
      c.translate(x, s.height + y * z);
      c.scale(z * k * sx, z * k * sy);
      art[who]!.paint(c, time, widget.ground);
      c.restore();
      if (o < 1) c.restore();
    }

    void room() {
      final e = _edge(w);
      if (e == null) return;
      _room(c, s, e, 0, 7, lilac.mid, 1);
      _room(c, s, e, 8 * z, 20, lilac.bright, 3);
    }

    void wick(String who, double x, double time, Look look, {double o = 1}) {
      // Each pose comes in from the one before it: settling, straightening up, or turning over like a paper figure.
      final (sx, sy, on) = switch (look) {
        Look.slipped when time < .42 =>
          time < .21
              ? (_mix(1.02, 1.05, _io, time / .21), _mix(.96, .92, _io, time / .21), _fade(time / .1))
              : (_mix(1.05, 1, _io, time / .21 - 1), _mix(.92, 1, _io, time / .21 - 1), 1.0),
        Look.way when time < .3 =>
          time < .165
              ? (_mix(1.05, .98, _out, time / .165), _mix(.84, 1.04, _out, time / .165), 1.0)
              : (_mix(.98, 1, _io, (time - .165) / .135), _mix(1.04, 1, _io, (time - .165) / .135), 1.0),
        Look.past when time < .3 =>
          time < .18
              ? (_mix(.02, 1.06, _out, time / .18), _mix(1, .98, _out, time / .18), 1.0)
              : (_mix(1.06, 1, _io, (time - .18) / .12), _mix(.98, 1, _io, (time - .18) / .12), 1.0),
        _ => (1.0, 1.0, 1.0),
      };
      act(who, x, time, sx: sx, sy: sy, o: o * on);
    }

    void murk(String who, double p, double time, {double o = 1}) {
      final k = _murkS(p, w);
      act(who, _murkX(p, w), time, y: -106 + 20 * _fade((.6 - k) / .2), k: k, o: o);
    }

    if (m != null && widget.turn!.slip) {
      final from = widget.turn!.from, x0 = _wickX(from, w), lean = min(x0, 140.0), land = 88 + 49 * z;
      final x = m < _blow
          ? _mix(x0, lean, _io, m / .6)
          : _mix(lean, land, const Cubic(.5, 0, .4, 1.25), (m - _blow) / .42);
      act('lamp', x, 0, o: _fade((.36 - from) / .16) * (1 - _fade((m - _blow) / .2)));
      act('glow', _mix(x, 88, _io, (m - _blow) / .42), 0, o: _fade((m - _blow) / .3));
      room();
      act('blow', w - 90, m, y: -100, o: 1 - _fade((m - _sink) / .14));
      if (m >= _ember) murk('grin', 0, m - _ember, o: _fade((m - _ember) / .2));
      final sink = _fade((m - _sink) / (_ember - _sink));
      act('slip', x, m, sx: 1 + .06 * sink, sy: 1 - .16 * sink, o: 1 - _fade((m - _ember - .07) / .11));
      if (m >= _ember) wick('ember', 88, m - _ember, Look.slipped);
      return;
    }
    if (m != null) {
      final x = _mix(_wickX(.99, w), _wickX(1, w), const Cubic(.3, 0, .2, 1), m / .8);
      room();
      act('bun', w * .46, m);
      act('best', x, m, sx: _mix(1, .02, _in, (m - _spin) / (_bestEnd - _spin)));
      return;
    }
    switch (_look) {
      case Look.first:
        act('lamp', 104, 0);
        act('watch', w - 104, t, y: -104);
        wick('first', 104, t, _look);
      case Look.slipped:
        act('glow', 88, 0);
        room();
        murk('grin', p, t);
        wick('ember', 88, t, _look);
      case Look.way:
        final x = p < .04 ? 62.0 : _wickX(p, w);
        act('lamp', x, 0, o: _fade((.36 - p) / .16));
        room();
        murk(p < .3 ? 'stare' : 'wary', p, t);
        wick('way', x, t, _look);
      case Look.past:
        room();
        act('hop', w * .46, t);
        wick('past', w * .46, t, _look);
    }
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.passthrough,
    children: [
      Positioned.fill(
        child: RepaintBoundary(
          child: CustomPaint(painter: LightPainter(_edge, repaint: now)),
        ),
      ),
      widget.builder(
        Semantics(
          image: true,
          label: _label[_look],
          child: RepaintBoundary(
            child: CustomPaint(
              size: Size(double.infinity, 170 * widget.z),
              painter: _Painter(_scene, repaint: now),
            ),
          ),
        ),
      ),
    ],
  );
}

/// A drawing on its own, always moving: who peeks out of a smaller block, the empty tab, a slip's result.
class Drawn extends StatefulWidget {
  const Drawn._(this.size, this.label, this.cast, {this.set});

  /// The Murk's eyes in the dark, or the dust bunny it was.
  Drawn.peek({required bool past})
    : this._(
        const Size(100, 60),
        past ? 'A small dust bunny' : 'The Murk peeks out of the dark',
        (_) => [past ? ('bunny', 50, 58, 1) : ('peek', 50, 28, 1)],
      );

  /// No habits yet: Wick points at the button that adds one, and the Murk sleeps.
  Drawn.empty()
    : this._(
        const Size(double.infinity, 424),
        'Wick points at the add button while the Murk sleeps',
        (w) => [('lamp', 130, 424, 1.86), ('asleep', w - 68, 330, 1), ('hello', 130, 424, 1)],
      );

  /// The gap that's still burning, on top of its bar.
  Drawn.flame() : this._(const Size(26, 25), null, (_) => [('flame', 13, 31, 1)]);

  /// The gap beat its bar: lights on, and that's all the Murk ever was. [ground] is how far down they stand, [z] their
  /// size.
  Drawn.beat(double ground, double z)
    : this._(
        Size(double.infinity, ground + 60),
        'Wick cheers beside a small dust bunny',
        (w) => [('cheer', w / 3, ground + 7 * z, 1.18 * z), ('tame', w * .78, ground + 2, z)],
        set: (c, s) {
          c.drawColor(lilac.bright, BlendMode.src);
          c.drawRect(Rect.fromLTRB(0, ground, s.width, s.height), Paint()..color = lilac.mid);
          for (final (x, r) in [(-48.0, 4.0), (46.0, 3.0)]) {
            c.drawCircle(Offset(s.width * .78 + x * z, ground - 2), r * z, Paint()..color = bg);
          }
        },
      );

  /// The gap fell short, or was the first: the light is out, but for one ember.
  Drawn.short(double ground, double z)
    : this._(
        Size(double.infinity, ground + 60),
        'Wick shelters one ember in his hands',
        (w) => [
          ('glow', w * .385, ground, 1.3 * z),
          ('ember', w * .34, ground, 1.48 * z),
          ('glare', w * .77, ground - 212 * z, .86 * z),
        ],
        set: (c, s) => c.drawPath(
          Path()..addPolygon([
            Offset(s.width * .05, ground),
            Offset(s.width * .75, ground),
            Offset(s.width * .8, s.height),
            Offset(0, s.height),
          ], true),
          Paint()..color = lilac.alt,
        ),
      );
  final Size size;
  final String? label;
  final List<(String, double x, double y, double scale)> Function(double width) cast;

  /// What they stand on.
  final void Function(Canvas, Size)? set;
  @override
  State<Drawn> createState() => _DrawnState();
}

class _DrawnState extends State<Drawn> with SingleTickerProviderStateMixin, _Clock {
  @override
  Widget build(BuildContext context) => Semantics(
    image: widget.label != null,
    label: widget.label,
    child: RepaintBoundary(
      child: CustomPaint(
        size: widget.size,
        painter: _Painter((c, s) {
          c.clipRect(Offset.zero & s);
          widget.set?.call(c, s);
          for (final (who, x, y, k) in widget.cast(s.width)) {
            c.save();
            c.translate(x, y);
            c.scale(k);
            _art?[who]!.paint(c, now.value, lilac.field);
            c.restore();
          }
        }, repaint: now),
      ),
    ),
  );
}
