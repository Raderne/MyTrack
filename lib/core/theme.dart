import 'package:flutter/material.dart';

// Nocturne tokens (bad-habits-tracking-app/project/_ds/.../styles.css)
const bg = Color(0xFF161826), surface = Color(0xFF232532), text = Color(0xFFE9E9ED);
const accent = Color(0xFF9184D9), divider = Color(0x29E9E9ED);
const n300 = Color(0xFFCFD3E5), n400 = Color(0xFFB2B6CA), n500 = Color(0xFF9397AB), n600 = Color(0xFF75798C);
const n700 = Color(0xFF595D6C), n800 = Color(0xFF3F424D), n900 = Color(0xFF292B31);
const a200 = Color(0xFFE7E5FE), a300 = Color(0xFFD2CEFD), a500 = Color(0xFF968AE0), a600 = Color(0xFF796CBF);
const a700 = Color(0xFF5D5294), a800 = Color(0xFF423A6A), a900 = Color(0xFF2B2741);
const section = Color(0xFF262A60), sectionGlow = Color(0xFF353B80), sectionGhost = Color(0xFF4C5397);
const fail = Color(0xFFEF9497); // oklch(0.76 0.11 18)
const tabular = [FontFeature.tabularFigures()];

TextStyle ts(double size, {FontWeight w = FontWeight.w400, Color? c, double? ls, double? h}) =>
    TextStyle(fontSize: size, fontWeight: w, color: c, letterSpacing: ls == null ? null : ls * size, height: h);
const w5 = FontWeight.w500;
