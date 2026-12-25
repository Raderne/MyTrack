// Blocks building blocks shared by every module.
import 'package:flutter/material.dart';

import 'ph.dart';
import 'theme.dart';

// ——— blocks ———

/// A full-width field of colour with a rounded top, stacked on the one before it by [BlockPage]. [pct] fills it from
/// the left, so the block itself is the progress bar; with [drawn] the child paints that fill.
class Block extends StatelessWidget {
  const Block({
    super.key,
    this.tone = lilac,
    this.color,
    this.pct,
    this.drawn = false,
    this.onTap,
    this.pad = const EdgeInsets.fromLTRB(24, 24, 24, 28),
    required this.child,
  });

  /// A neutral sheet (settings, lists) that keeps [tone] for what's on it.
  const Block.sheet({
    super.key,
    this.tone = lilac,
    this.pad = const EdgeInsets.fromLTRB(24, 20, 24, 24),
    required this.child,
  }) : color = surface,
       pct = null,
       drawn = false,
       onTap = null;

  final Tone tone;
  final Color? color;
  final double? pct;
  final bool drawn;
  final VoidCallback? onTap;
  final EdgeInsets pad;
  final Widget child;
  Color get back => color ?? tone.field;

  /// What shows in the corners of the block below: the fill where it reaches that side.
  Gradient get _under {
    final l = (pct ?? 0) > .05 ? tone.fill : back, r = (pct ?? 0) >= 1 ? tone.fill : back;
    return LinearGradient(colors: [l, l, r, r], stops: const [0, .5, .5, 1]);
  }

  @override
  Widget build(BuildContext context) => Toned(
    tone,
    child: Material(
      color: back,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(36)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Stack(
          fit: StackFit.passthrough,
          children: [
            if (pct case final p? when !drawn)
              Positioned.fill(
                child: FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: p,
                  child: Ink(color: tone.fill),
                ),
              ),
            Padding(padding: pad, child: child),
          ],
        ),
      ),
    ),
  );
}

/// A scrolling page: [head] on [top], then [blocks] stacked under it. The last block reaches the bottom of the
/// screen; [bottom] stays put below them.
class BlockPage extends StatelessWidget {
  const BlockPage({
    super.key,
    this.top = bg,
    required this.head,
    required this.blocks,
    this.bottom,
    this.stretch = true,
  });
  final Color top;
  final Widget head;
  final List<Block> blocks;
  final Widget? bottom;

  /// Off when the last block holds a list or a LayoutBuilder: stretching has to ask it for its own height.
  final bool stretch;

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.paddingOf(context), end = blocks.isEmpty ? top : blocks.last.back;
    Widget on(int i) => i == 0
        ? ColoredBox(color: top, child: blocks[i])
        : DecoratedBox(
            decoration: BoxDecoration(gradient: blocks[i - 1]._under),
            child: blocks[i],
          );
    final last = blocks.length - 1;
    return ColoredBox(
      color: end,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ColoredBox(
            color: top,
            child: SizedBox(height: inset.top),
          ),
          Expanded(
            child: CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: ColoredBox(color: top, child: head),
                ),
                for (var i = 0; i < last; i++) SliverToBoxAdapter(child: on(i)),
                if (last >= 0)
                  stretch
                      ? SliverFillRemaining(hasScrollBody: false, child: on(last))
                      : SliverToBoxAdapter(child: on(last)),
              ],
            ),
          ),
          if (bottom != null) Padding(padding: const EdgeInsets.fromLTRB(24, 12, 24, 20), child: bottom),
          SizedBox(height: inset.bottom),
        ],
      ),
    );
  }
}

/// The one number a block is about. Shrinks to fit rather than wrap.
class Big extends StatelessWidget {
  const Big(this.s, {super.key, this.size = 88});
  final String s;
  final double size;
  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: Alignment.centerLeft,
    child: Text(
      s,
      maxLines: 1,
      style: ts(size, w: w9, ls: -0.045, h: 0.95, c: Toned.of(context).big).copyWith(fontFeatures: tabular),
    ),
  );
}

/// [children] in rows of [per] equal cells.
Widget grid(int per, List<Widget> children, {double gap = 6}) => Column(
  spacing: gap,
  children: [
    for (var i = 0; i < children.length; i += per)
      Row(
        spacing: gap,
        children: [
          for (var k = i; k < i + per; k++) Expanded(child: k < children.length ? children[k] : const SizedBox()),
        ],
      ),
  ],
);

// ——— pages ———

/// The heading of a tab, with [sub] as one line under it.
Widget pageTitle(String title, {String? sub, Widget? trailing}) => Padding(
  padding: const EdgeInsets.fromLTRB(24, 12, 24, 14),
  child: ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 48),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: ts(30, w: w8, ls: -0.02, h: 1.1)),
              if (sub != null)
                Text(
                  sub,
                  style: ts(17, w: w6, c: n300, h: 1.3),
                ),
            ],
          ),
        ),
        ?trailing,
      ],
    ),
  ),
);

Widget page(List<Widget> children) => ListView(padding: const EdgeInsets.fromLTRB(24, 12, 24, 20), children: children);

/// The heading of a pushed screen, with a button to leave it.
Widget topBar(BuildContext context, IconData icon, String title, [Widget? trailing]) => Padding(
  padding: const EdgeInsets.fromLTRB(24, 12, 24, 12),
  child: Row(
    children: [
      RoundButton(icon, icon == Ph.x ? 'Close' : 'Back', () => Navigator.pop(context)),
      const SizedBox(width: 14),
      Expanded(
        child: Text(
          title,
          style: ts(22, w: w8, ls: -0.02, h: 1.1),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      ?trailing,
    ],
  ),
);

/// A heading over a group on a page.
Widget sectionHead(String title, {double top = 22}) => Padding(
  padding: EdgeInsets.only(top: top, bottom: 10),
  child: Text(title, style: ts(17, w: w8)),
);

/// [rows] with a line between each.
Widget lined(List<Widget> rows) => Column(
  crossAxisAlignment: CrossAxisAlignment.stretch,
  children: [
    for (final (i, r) in rows.indexed) ...[if (i > 0) Container(height: 2, color: n800), r],
  ],
);

/// A row that opens something: a setting's value, a page.
class LinkRow extends StatelessWidget {
  const LinkRow(this.label, {super.key, this.value = '', this.sub, required this.onTap});
  final String label, value;
  final String? sub;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 18),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: ts(17, w: w7)),
                if (sub case final s?) Text(s, style: ts(15, c: n500, h: 1.3)),
              ],
            ),
          ),
          const SizedBox(width: 10),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 160),
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: ts(16, w: w5).copyWith(fontFeatures: tabular),
            ),
          ),
          const SizedBox(width: 10),
          const Icon(Ph.caretRight, size: 16, color: text),
        ],
      ),
    ),
  );
}

/// A setting that's on or off.
class ToggleRow extends StatelessWidget {
  const ToggleRow(this.label, this.sub, {super.key, required this.on, required this.onTap});
  final String label, sub;
  final bool on;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Semantics(
    toggled: on,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: ts(17, w: w7)),
                  const SizedBox(height: 2),
                  Text(sub, style: ts(15, c: n500, h: 1.3)),
                ],
              ),
            ),
            const SizedBox(width: 16),
            Toggle(on),
          ],
        ),
      ),
    ),
  );
}

// ——— controls ———

class RoundButton extends StatelessWidget {
  const RoundButton(this.icon, this.tip, this.onTap, {super.key, this.quiet = false});
  final IconData icon;
  final String tip;
  final VoidCallback onTap;
  final bool quiet;
  @override
  Widget build(BuildContext context) {
    final t = Toned.of(context);
    return IconButton(
      tooltip: tip,
      onPressed: onTap,
      style: IconButton.styleFrom(
        fixedSize: const Size.square(48),
        backgroundColor: quiet ? t.fill : t.bright,
        foregroundColor: quiet ? text : ink,
      ),
      icon: Icon(icon, size: 22),
    );
  }
}

/// The main button: filled with the module's colour. Given a [color] it's a quieter outline in that colour.
class Primary extends StatelessWidget {
  const Primary(this.label, {super.key, this.icon, this.onTap, this.h = 60, this.fs = 18, this.color});
  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final double h, fs;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final fg = color ?? ink, back = color == null ? Toned.of(context).bright : Colors.transparent;
    return Opacity(
      opacity: onTap == null ? 0.45 : 1,
      child: OutlinedButton(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          minimumSize: Size(double.infinity, h),
          backgroundColor: back,
          disabledBackgroundColor: back,
          foregroundColor: fg,
          disabledForegroundColor: fg,
          side: color == null ? BorderSide.none : BorderSide(color: fg.withValues(alpha: .6), width: 2),
          shape: const StadiumBorder(),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          textStyle: ts(fs, w: w7),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[Icon(icon, size: fs + 3), const SizedBox(width: 10)],
            Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
          ],
        ),
      ),
    );
  }
}

/// One of a few options; the chosen one is filled.
class Pill extends StatelessWidget {
  const Pill(
    this.label, {
    super.key,
    required this.on,
    required this.onTap,
    this.h = 44,
    this.px = 16,
    this.fs = 16,
    this.r = 28,
  });
  final String label;
  final bool on;
  final VoidCallback onTap;
  final double h, px, fs, r;
  @override
  Widget build(BuildContext context) {
    final t = Toned.of(context);
    return Semantics(
      selected: on,
      button: true,
      child: Material(
        color: on ? t.bright : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(r),
          side: BorderSide(color: on ? t.bright : t.big, width: 2),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(r),
          onTap: onTap,
          child: Container(
            height: h,
            padding: EdgeInsets.symmetric(horizontal: px),
            // widthFactor 1: hug the label in a Wrap; under Expanded the tight width still centers it.
            child: Center(
              widthFactor: 1,
              child: Text(
                label,
                style: ts(fs, w: w7, c: on ? ink : text),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A switch between a few views or choices in one track; the chosen one is filled.
class Segmented extends StatelessWidget {
  const Segmented(this.labels, {super.key, required this.selected, required this.onTap});
  final List<String> labels;
  final int selected;
  final void Function(int i) onTap;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(5),
    decoration: BoxDecoration(color: bar, borderRadius: BorderRadius.circular(28)),
    child: Row(
      children: [
        for (final (i, l) in labels.indexed)
          Expanded(
            child: Semantics(
              selected: selected == i,
              button: true,
              child: Material(
                color: selected == i ? Toned.of(context).bright : Colors.transparent,
                shape: const StadiumBorder(),
                child: InkWell(
                  customBorder: const StadiumBorder(),
                  onTap: () => onTap(i),
                  child: SizedBox(
                    height: 46,
                    child: Center(
                      child: Text(
                        l,
                        style: ts(16, w: w7, c: selected == i ? ink : text),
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

class Toggle extends StatelessWidget {
  const Toggle(this.on, {super.key});
  final bool on;
  @override
  Widget build(BuildContext context) {
    final t = Toned.of(context);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      width: 56,
      height: 34,
      padding: const EdgeInsets.all(3),
      alignment: on ? Alignment.centerRight : Alignment.centerLeft,
      decoration: BoxDecoration(
        color: on ? t.bright : Colors.transparent,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: on ? t.bright : n600, width: 2),
      ),
      child: Container(
        width: 24,
        height: 24,
        decoration: BoxDecoration(color: on ? ink : n600, shape: BoxShape.circle),
      ),
    );
  }
}

class Bar extends StatelessWidget {
  const Bar(this.pct, {super.key, this.h = 8});
  final double pct, h;
  @override
  Widget build(BuildContext context) {
    final t = Toned.of(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(h / 2),
      child: LinearProgressIndicator(
        value: pct,
        minHeight: h,
        color: t.bright,
        backgroundColor: t.fill,
        borderRadius: BorderRadius.circular(h / 2),
      ),
    );
  }
}

/// A quiet card, for groups on the screens that aren't blocks.
class Card2 extends StatelessWidget {
  const Card2({super.key, required this.child, this.pad = const EdgeInsets.all(16), this.onTap});
  final Widget child;
  final EdgeInsets pad;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Material(
    color: n900,
    borderRadius: BorderRadius.circular(20),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(padding: pad, child: child),
    ),
  );
}

/// A text box; its border takes the module's colour while you type.
class Input extends StatelessWidget {
  const Input(
    this.c,
    this.hint, {
    super.key,
    this.fill = surface,
    this.autofocus = false,
    this.minLines,
    this.maxLines = 1,
    this.onChanged,
  });
  final TextEditingController c;
  final String hint;
  final Color fill;
  final bool autofocus;
  final int? minLines, maxLines;
  final ValueChanged<String>? onChanged;
  @override
  Widget build(BuildContext context) {
    OutlineInputBorder edge(Color c) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(18),
      borderSide: BorderSide(color: c, width: 2),
    );
    return TextField(
      controller: c,
      autofocus: autofocus,
      minLines: minLines,
      maxLines: maxLines,
      onChanged: onChanged,
      textCapitalization: TextCapitalization.sentences,
      style: ts(17, c: text, h: maxLines == 1 ? null : 1.45),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: ts(17, c: n500),
        filled: true,
        fillColor: fill,
        contentPadding: const EdgeInsets.all(16),
        enabledBorder: edge(n800),
        focusedBorder: edge(Toned.of(context).bright),
      ),
    );
  }
}

/// Asks before something that can't be undone; true only when [action] was tapped.
Future<bool> confirm(BuildContext context, String title, String body, String action) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            style: TextButton.styleFrom(foregroundColor: fail),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;
