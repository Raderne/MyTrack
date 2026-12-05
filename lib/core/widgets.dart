// Nocturne building blocks shared by every module.
import 'dart:math';

import 'package:flutter/material.dart';

import 'theme.dart';

/// Surface card with the 1px edge Nocturne uses instead of shadows.
class Card2 extends StatelessWidget {
  const Card2({
    super.key,
    required this.child,
    this.pad = const EdgeInsets.all(14),
    this.onTap,
    this.r = 14,
    this.border = true,
  });
  final Widget child;
  final EdgeInsets pad;
  final VoidCallback? onTap;
  final double r;
  final bool border;
  @override
  Widget build(BuildContext context) => Material(
    color: surface,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(r),
      side: border ? const BorderSide(color: n800) : BorderSide.none,
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(padding: pad, child: child),
    ),
  );
}

class Bar extends StatelessWidget {
  const Bar(this.pct, {super.key, this.h = 4});
  final double pct, h;
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(h / 2),
    child: LinearProgressIndicator(value: pct, minHeight: h, color: accent, backgroundColor: n800),
  );
}

/// A rule that fades out over 48px at each end.
class FadeRule extends StatelessWidget {
  const FadeRule({super.key});
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, c) {
      final f = min(0.5, 48 / c.maxWidth);
      return Container(
        height: 1,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: const [Colors.transparent, divider, divider, Colors.transparent],
            stops: [0, f, 1 - f, 1],
          ),
        ),
      );
    },
  );
}

class Pill extends StatelessWidget {
  const Pill(this.label, {super.key, required this.on, required this.onTap, this.h = 36, this.px = 14, this.fs = 13});
  final String label;
  final bool on;
  final VoidCallback onTap;
  final double h, px, fs;
  @override
  Widget build(BuildContext context) => Material(
    color: on ? a900 : Colors.transparent,
    shape: StadiumBorder(side: BorderSide(color: on ? accent : n700)),
    child: InkWell(
      customBorder: const StadiumBorder(),
      onTap: onTap,
      child: Container(
        height: h,
        padding: EdgeInsets.symmetric(horizontal: px),
        // widthFactor 1: hug the label in a Wrap; under Expanded the tight width still centers it.
        child: Center(
          widthFactor: 1,
          child: Text(label, style: ts(fs, c: on ? a200 : n300)),
        ),
      ),
    ),
  );
}

/// Nocturne primary: an accent outline, never a fill.
class Primary extends StatelessWidget {
  const Primary(
    this.label, {
    super.key,
    this.icon,
    this.onTap,
    this.h = 48,
    this.fs = 15,
    this.color = accent,
    this.border,
  });
  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final double h, fs;
  final Color color;
  final Color? border;
  @override
  Widget build(BuildContext context) => Opacity(
    opacity: onTap == null ? 0.45 : 1,
    child: OutlinedButton(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        minimumSize: Size(double.infinity, h),
        foregroundColor: color,
        disabledForegroundColor: color,
        side: BorderSide(color: border ?? color),
        shape: const StadiumBorder(),
        textStyle: ts(fs, w: w5),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: fs + 3), const SizedBox(width: 6)],
          Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
        ],
      ),
    ),
  );
}

Widget pageTitle(String kicker, String title, {Widget? trailing}) => Padding(
  padding: const EdgeInsets.only(bottom: 18),
  child: Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(kicker, style: ts(12, c: n500)),
            Text(title, style: ts(28, w: w5, ls: -0.02, h: 1.15)),
          ],
        ),
      ),
      ?trailing,
    ],
  ),
);

Widget page(List<Widget> children) => ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 20), children: children);

Widget topBar(BuildContext context, IconData icon, String title, [Widget? trailing]) => Padding(
  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
  child: Row(
    children: [
      IconButton(
        onPressed: () => Navigator.pop(context),
        icon: Icon(icon, size: 18, color: accent),
        constraints: const BoxConstraints.tightFor(width: 40, height: 40),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: Text(title, style: ts(15, w: w5)),
      ),
      ?trailing,
    ],
  ),
);

class Toggle extends StatelessWidget {
  const Toggle(this.on, {super.key});
  final bool on;
  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: const Duration(milliseconds: 150),
    width: 42,
    height: 24,
    padding: const EdgeInsets.all(3),
    alignment: on ? Alignment.centerRight : Alignment.centerLeft,
    decoration: BoxDecoration(
      color: on ? a800 : n900,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: on ? accent : n700),
    ),
    child: Container(
      width: 16,
      height: 16,
      decoration: BoxDecoration(color: on ? a300 : n600, shape: BoxShape.circle),
    ),
  );
}

/// The heading over a section of the Today feed, with an optional "… ›" link on the right.
Widget sectionHead(String title, {String? trailing, VoidCallback? onTap}) => InkWell(
  onTap: onTap,
  child: Padding(
    padding: const EdgeInsets.only(top: 18, bottom: 10),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(title, style: ts(12, w: w5)),
        const SizedBox(width: 12),
        if (trailing != null)
          Expanded(
            child: Text(
              onTap == null ? trailing : '$trailing ›',
              textAlign: TextAlign.end,
              overflow: TextOverflow.ellipsis,
              style: ts(11.5, c: n500),
            ),
          ),
      ],
    ),
  ),
);

/// The small caps label over a group on the You page.
Widget groupLabel(String title) => Padding(
  padding: const EdgeInsets.only(top: 18, bottom: 8),
  child: Text(
    title.toUpperCase(),
    style: ts(11, w: w5, c: n400, ls: 0.07),
  ),
);

/// A row of equal options in one track, the chosen one outlined; the Breaks tab's view switch and its interval picker.
class Segmented extends StatelessWidget {
  const Segmented(this.labels, {super.key, required this.selected, required this.onTap, this.dim = const {}});
  final List<String> labels;
  final int selected;
  final void Function(int i) onTap;

  /// Indexes drawn in a muted color (a debug-only choice).
  final Set<int> dim;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(
      color: surface,
      borderRadius: BorderRadius.circular(22),
      border: Border.all(color: n800),
    ),
    child: Row(
      children: [
        for (final (i, l) in labels.indexed)
          Expanded(
            child: Semantics(
              selected: selected == i,
              button: true,
              child: Material(
                color: selected == i ? a900 : Colors.transparent,
                shape: StadiumBorder(side: BorderSide(color: selected == i ? accent : Colors.transparent)),
                child: InkWell(
                  customBorder: const StadiumBorder(),
                  onTap: () => onTap(i),
                  child: SizedBox(
                    height: 34,
                    child: Center(
                      child: Text(
                        l,
                        style: ts(13, w: w5, c: selected == i ? a200 : (dim.contains(i) ? n600 : n400)),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}
