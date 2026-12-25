import 'package:flutter/material.dart';

// Blocks, dark (claude.ai artifact "MyTrack design directions"): each module is one flat colour, shared screens are
// neutral. Deep [Tone.field]s hold the content, [Tone.bright] marks what you can press.
const bg = Color(0xFF120B1E), surface = Color(0xFF1F1633), text = Color(0xFFF6F0FF);
const ink = Color(0xFF1D1030), bar = Color(0xFF0A0612); // on bright colours; the bottom bar and switch tracks
const n300 = Color(0xFFDCD3EE), n400 = Color(0xFFC9BFDB), n500 = Color(0xFFB9AECB), n600 = Color(0xFF9D92B0);
const n700 = Color(0xFF6D5F87), n800 = Color(0xFF382C4F), n900 = Color(0xFF2A1F42);
const fail = Color(0xFFFF9C9F);

/// A module's colour. [alt] is a second field, so stacked blocks of one module stay apart; [fill] is progress on a
/// field; [dim] is a quiet tile on [surface]; [big] is for the large numbers.
class Tone {
  const Tone({
    required this.field,
    required this.alt,
    required this.fill,
    required this.mid,
    required this.dim,
    required this.bright,
    required this.big,
  });
  final Color field, alt, fill, mid, dim, bright, big;
}

const lilac = Tone(
  field: Color(0xFF2F2458),
  alt: Color(0xFF3A2D6B),
  fill: Color(0xFF4B3B8C),
  mid: Color(0xFF7F69D6),
  dim: Color(0xFF2E2350),
  bright: Color(0xFFCBBCFF),
  big: Color(0xFFD9CEFF),
);
const orange = Tone(
  field: Color(0xFF6E240C),
  alt: Color(0xFF7E2E13),
  fill: Color(0xFFA3441F),
  mid: Color(0xFFDB6D45),
  dim: Color(0xFF43211F),
  bright: Color(0xFFFF7D54),
  big: Color(0xFFFFA283),
);

/// The tone of the module around a widget; the shared buttons and switches take their colour from it.
class Toned extends InheritedWidget {
  const Toned(this.tone, {super.key, required super.child});
  final Tone tone;
  static Tone of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<Toned>()?.tone ?? lilac;
  @override
  bool updateShouldNotify(Toned old) => old.tone != tone;
}

const tabular = [FontFeature.tabularFigures()];

/// Archivo, one family per weight: that's how google_fonts names what main() loads. Naming them here instead of
/// calling google_fonts keeps styles const-cheap and tests off the network.
String archivo(FontWeight w) => 'Archivo_${w == FontWeight.w400 ? 'regular' : w.value}';

TextStyle ts(double size, {FontWeight w = FontWeight.w400, Color? c, double? ls, double? h}) => TextStyle(
  fontFamily: archivo(w),
  fontSize: size,
  fontWeight: w,
  color: c,
  letterSpacing: ls == null ? null : ls * size,
  height: h,
);
const w5 = FontWeight.w500, w6 = FontWeight.w600, w7 = FontWeight.w700, w8 = FontWeight.w800, w9 = FontWeight.w900;
