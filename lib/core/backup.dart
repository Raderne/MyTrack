// Backup files: one JSON file with a section per module, and the screens to save and restore it.
// Shape: {"app": "MyTrack", "format": 1, "exportedAt": ISO 8601, "appVersion": "1.1.0+8", "modules": {<key>: {...}}}.
// Each module owns its section (BackupHooks); this file only wraps, checks and moves them.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'format.dart';
import 'module.dart';
import 'ph.dart';
import 'theme.dart';
import 'update.dart';
import 'widgets.dart';

/// The envelope's version. Raise it only if the envelope itself changes; sections carry their own versions.
const backupFormat = 1;

/// How long Undo restore stays offered.
const undoDays = 7;

/// Why a file can't be restored. [title] and [body] are what the person reads.
class BackupError implements Exception {
  const BackupError(this.title, this.body, {this.newer = false});
  final String title, body;
  final bool newer;
  static const unchanged = 'Nothing on this phone was changed.';
  static const notOurs = BackupError('Not a MyTrack backup', 'Pick the .json file that Back up now saved. $unchanged');
  static const damaged = BackupError(
    'This file is damaged',
    'Part of it is missing or garbled. Try a copy from somewhere else. $unchanged',
  );
  static const nothing = BackupError(
    'Nothing to restore',
    'The file has no sections this version of MyTrack knows. $unchanged',
  );
  static const tooNew = BackupError(
    'This backup is from a newer MyTrack',
    'Update the app, then restore again. $unchanged',
    newer: true,
  );
  @override
  String toString() => title;
}

/// For a module's `check`: the section's `version` is one this app can read.
void checkVersion(Map<String, Object?> section, int newest) {
  final v = section['version'];
  if (v is! int) throw const FormatException('no version');
  if (v > newest) throw BackupError.tooNew;
}

/// A backup file that passed every check.
class BackupFile {
  const BackupFile(this.at, this.appVersion, this.sections, {this.name = ''});
  final DateTime at;
  final String appVersion, name;
  final Map<String, Map<String, Object?>> sections;
}

Future<String> _appVersion() async {
  try {
    final i = await PackageInfo.fromPlatform();
    return '${i.version}+${i.buildNumber}';
  } catch (_) {
    return ''; // tests
  }
}

/// Every backed-up module's section, wrapped.
Future<Map<String, Object?>> makeBackup(List<Module> modules) async => {
  'app': 'MyTrack',
  'format': backupFormat,
  'exportedAt': DateTime.now().toIso8601String(),
  'appVersion': await _appVersion(),
  'modules': {
    for (final m in modules)
      if (m.backup case final h?) h.key: await h.save(),
  },
};

Uint8List encodeBackup(Map<String, Object?> b) =>
    Uint8List.fromList(utf8.encode(const JsonEncoder.withIndent(' ').convert(b)));

Future<BackupError> _tooNew(String fileVersion) async {
  final mine = (await _appVersion()).split('+').first;
  return BackupError(
    BackupError.tooNew.title,
    '${fileVersion.isEmpty ? 'It was saved by a newer version' : 'It was saved by MyTrack $fileVersion'}'
    '${mine.isEmpty ? '' : ', and this phone has $mine'}. ${BackupError.tooNew.body}',
    newer: true,
  );
}

/// Parses and checks a backup file; throws [BackupError] before anything is written. Sections no module here
/// knows are skipped, so a backup from an app with more modules still restores the ones this app has.
Future<BackupFile> readBackup(List<int> bytes, List<Module> modules, {String name = ''}) async {
  Object? j;
  try {
    j = jsonDecode(utf8.decode(bytes));
  } catch (_) {
    throw BackupError.notOurs;
  }
  if (j is! Map<String, Object?> || j['app'] != 'MyTrack' || j['format'] is! int) throw BackupError.notOurs;
  final fileVersion = '${j['appVersion'] ?? ''}'.split('+').first;
  if (j['format'] as int > backupFormat) throw await _tooNew(fileVersion);
  final at = DateTime.tryParse('${j['exportedAt']}');
  final mods = j['modules'];
  if (at == null || mods is! Map<String, Object?>) throw BackupError.damaged;
  final sections = <String, Map<String, Object?>>{};
  for (final m in modules) {
    final h = m.backup;
    if (h == null || !mods.containsKey(h.key)) continue;
    final s = mods[h.key];
    if (s is! Map<String, Object?>) throw BackupError.damaged;
    try {
      h.check(s);
    } on BackupError catch (e) {
      throw e.newer ? await _tooNew(fileVersion) : e;
    } catch (_) {
      throw BackupError.damaged;
    }
    sections[h.key] = s;
  }
  if (sections.isEmpty) throw BackupError.nothing;
  return BackupFile(at, fileVersion, sections, name: name);
}

// ——— local state: when the last backup was saved, and the copy Undo restore puts back ———

/// Where the state files live; tests point it at a temp folder. Default: next to the databases, so Android's
/// own nightly backup carries them too.
String? backupDir;
Future<File> _file(String name) async => File(p.join(backupDir ?? await getDatabasesPath(), name));

/// Epoch ms of the last saved backup, and until when Undo restore is offered; null when never / not offered.
final lastBackup = ValueNotifier<int?>(null), undoUntil = ValueNotifier<int?>(null);

Future<void> initBackup() async {
  try {
    final s = jsonDecode(await (await _file('backup_state.json')).readAsString()) as Map<String, Object?>;
    lastBackup.value = s['lastBackup'] as int?;
    undoUntil.value = s['undoUntil'] as int?;
  } catch (_) {} // first run
  if ((undoUntil.value ?? 0) < DateTime.now().millisecondsSinceEpoch) await _dropUndo();
}

Future<void> _saveState() async =>
    (await _file('backup_state.json'))
        .writeAsString(jsonEncode({'lastBackup': lastBackup.value, 'undoUntil': undoUntil.value}));

Future<void> _dropUndo() async {
  undoUntil.value = null;
  final f = await _file('undo.json');
  if (await f.exists()) await f.delete();
  await _saveState();
}

/// Replaces the [keys] modules' data with [b]'s, after setting every module's current data aside for Undo.
Future<void> applyRestore(List<Module> modules, BackupFile b, Set<String> keys) async {
  await (await _file('undo.json')).writeAsBytes(encodeBackup(await makeBackup(modules)), flush: true);
  undoUntil.value = DateTime.now().add(const Duration(days: undoDays)).millisecondsSinceEpoch;
  await _saveState();
  for (final m in modules) {
    final h = m.backup;
    if (h != null && keys.contains(h.key)) await h.restore(b.sections[h.key]!);
  }
}

/// Puts back what [applyRestore] set aside.
Future<void> undoRestore(List<Module> modules) async {
  final b = await readBackup(await (await _file('undo.json')).readAsBytes(), modules);
  for (final m in modules) {
    final h = m.backup;
    if (h != null && b.sections.containsKey(h.key)) await h.restore(b.sections[h.key]!);
  }
  await _dropUndo();
}

// ——— screens ———

String _ago(int ms) {
  final d = DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(ms)).inDays;
  return '${shortDate(DateTime.fromMillisecondsSinceEpoch(ms))} · ${switch (d) {
    0 => 'today',
    1 => 'yesterday',
    _ => '$d days ago',
  }}';
}

void _toast(BuildContext context, String s, {SnackBarAction? action}) =>
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text(s), action: action, duration: const Duration(seconds: 6)));

Widget _row(IconData icon, String label, String sub, VoidCallback onTap, {bool strong = false}) => InkWell(
  onTap: onTap,
  child: Padding(
    padding: const EdgeInsets.symmetric(vertical: 14),
    child: Row(
      children: [
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(color: strong ? lilac.bright : lilac.field, shape: BoxShape.circle),
          child: Icon(icon, size: 22, color: strong ? ink : lilac.big),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: ts(17, w: w7, c: strong ? lilac.bright : text),
              ),
              const SizedBox(height: 1),
              Text(sub, style: ts(15, c: n500)),
            ],
          ),
        ),
        const Icon(Ph.caretRight, size: 16),
      ],
    ),
  ),
);

/// Backup and restore, opened from You.
class BackupPage extends StatelessWidget {
  const BackupPage(this.modules, {super.key});
  final List<Module> modules;
  @override
  Widget build(BuildContext context) => Scaffold(
    body: ListenableBuilder(
      listenable: Listenable.merge([lastBackup, undoUntil]),
      builder: (context, _) => BlockPage(
        head: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            topBar(context, Ph.caretLeft, 'Backup and restore'),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 10, 24, 28),
              child: Text(
                'A file is the copy you control. Android also keeps one in your Google account about once a night, '
                'and puts it back if you reinstall.',
                style: ts(17, w: w5, h: 1.4),
              ),
            ),
          ],
        ),
        blocks: [
          Block.sheet(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: backupSection(context, modules)),
          ),
        ],
      ),
    ),
  );
}

List<Widget> backupSection(BuildContext context, List<Module> modules) {
  final last = lastBackup.value, undo = undoUntil.value;
  return [
    lined([
      _row(
        Ph.downloadSimple,
        'Back up now',
        last == null ? 'Never backed up' : 'Last backup: ${_ago(last)}',
        () => backUpNow(context, modules),
      ),
      _row(Ph.uploadSimple, 'Restore from file', 'Pick a MyTrack backup (.json)', () => pickRestore(context, modules)),
      if (undo != null)
        _row(
          Ph.arrowCounterClockwise,
          'Undo restore',
          'Back to your data from before, until ${shortDate(DateTime.fromMillisecondsSinceEpoch(undo))}',
          () => _undo(context, modules),
          strong: true,
        ),
    ]),
  ];
}

Future<void> _undo(BuildContext context, List<Module> modules) async {
  try {
    await undoRestore(modules);
    if (context.mounted) _toast(context, 'Your data from before the restore is back.');
  } catch (_) {
    if (context.mounted) _toast(context, "Couldn't undo: the set-aside copy is missing or damaged.");
  }
}

/// The Back up now sheet: what goes in the file, the privacy note, then Android's Save as… dialog.
Future<void> backUpNow(BuildContext context, List<Module> modules) async {
  final b = await makeBackup(modules), bytes = encodeBackup(b);
  final t = DateTime.now(), name = 'mytrack-backup-${t.toIso8601String().substring(0, 10)}.json';
  if (!context.mounted) return;
  final save = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (c) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Back up MyTrack', style: ts(22, w: w8)),
            const SizedBox(height: 4),
            Text(
              'One file with everything below. Restore it on this phone or a new one.',
              style: ts(15, c: n500, h: 1.4),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: n800),
              ),
              child: Column(
                children: [
                  for (final m in modules)
                    if (m.backup case final h?)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Row(
                          children: [
                            Icon(Ph.check, size: 16, color: lilac.bright),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(m.name, style: ts(17, w: w7)),
                                  Text(
                                    '${h.describe((b['modules'] as Map)[h.key] as Map<String, Object?>)} · settings',
                                    style: ts(15, c: n500),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: lilac.field, borderRadius: BorderRadius.circular(20)),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Ph.lock, size: 16, color: lilac.bright),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      "The file isn't encrypted, and your slip notes and triggers are in it. Keep it somewhere "
                      'private, like your own Drive, not a shared chat.',
                      style: ts(15, c: lilac.big, h: 1.5),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Text(
              '$name · ${(bytes.length / 1024).ceil()} KB',
              style: ts(15, c: n400).copyWith(fontFeatures: tabular),
            ),
            const SizedBox(height: 16),
            Primary('Save file…', onTap: () => Navigator.pop(c, true)),
            const SizedBox(height: 4),
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              style: TextButton.styleFrom(foregroundColor: n400, minimumSize: const Size.fromHeight(52)),
              child: const Text('Cancel'),
            ),
          ],
        ),
      ),
    ),
  );
  if (save != true) return;
  try {
    final uri = await FilePicker.saveFile(fileName: name, bytes: bytes, mimeType: 'application/json');
    if (uri == null) return; // cancelled in the Save as… dialog
    lastBackup.value = DateTime.now().millisecondsSinceEpoch;
    await _saveState();
    if (context.mounted) _toast(context, 'Backup saved as $name');
  } catch (e) {
    if (context.mounted) _toast(context, "Couldn't save the backup: $e");
  }
}

/// Restore from file: Android's file picker, then the preview, or the screen saying why it can't.
Future<void> pickRestore(BuildContext context, List<Module> modules) async {
  // FileType.any: some file providers don't report .json as application/json, which would grey the file out.
  final PlatformFile? f;
  try {
    f = await FilePicker.pickFile(dialogTitle: 'Pick a MyTrack backup');
  } catch (e) {
    if (context.mounted) _toast(context, "Couldn't open the file picker: $e");
    return;
  }
  if (f == null || !context.mounted) return;
  Widget next;
  try {
    next = RestorePage(await readBackup(await f.readAsBytes(), modules, name: f.name), modules);
  } on BackupError catch (e) {
    next = RefusedPage(e, modules);
  } catch (_) {
    next = RefusedPage(BackupError.damaged, modules);
  }
  if (context.mounted) await Navigator.push(context, MaterialPageRoute(builder: (_) => next));
}

/// What's in the file against what's on the phone, a checkbox per module, then Replace.
class RestorePage extends StatefulWidget {
  const RestorePage(this.file, this.modules, {super.key});
  final BackupFile file;
  final List<Module> modules;
  @override
  State<RestorePage> createState() => _RestorePageState();
}

class _RestorePageState extends State<RestorePage> {
  late final mods = [
    for (final m in widget.modules)
      if (m.backup case final h? when widget.file.sections.containsKey(h.key)) (m, h),
  ];
  late final picked = {for (final (_, h) in mods) h.key};
  final now = <String, String>{};
  var busy = false;

  @override
  void initState() {
    super.initState();
    for (final (_, h) in mods) {
      h.save().then((s) {
        if (mounted) setState(() => now[h.key] = h.describe(s));
      });
    }
  }

  Future<void> _replace() async {
    final f = widget.file, at = shortDate(f.at);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Replace your data?', style: ts(22, w: w8)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (m, h) in mods)
              if (picked.contains(h.key))
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(m.name, style: ts(16, w: w5)),
                      const SizedBox(height: 4),
                      Text(
                        '${now[h.key] ?? '…'}  →  ${h.describe(f.sections[h.key]!)}',
                        style: ts(15, c: n300).copyWith(fontFeatures: tabular),
                      ),
                    ],
                  ),
                ),
            const SizedBox(height: 4),
            Text(
              'Anything you logged after $at goes away. Your current data is set aside first, so Undo restore, '
              'under Backup and restore, can bring it back for $undoDays days.',
              style: ts(15, c: n300, h: 1.5),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            style: TextButton.styleFrom(foregroundColor: fail),
            child: const Text('Replace'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => busy = true);
    final nav = Navigator.of(context), ctx = nav.context;
    try {
      await applyRestore(widget.modules, f, picked);
      nav.popUntil((r) => r.isFirst);
      if (ctx.mounted) {
        _toast(
          ctx,
          'Restored from $at. Reminders updated.',
          action: SnackBarAction(label: 'Undo', onPressed: () => _undo(ctx, widget.modules)),
        );
      }
    } catch (e) {
      if (mounted) setState(() => busy = false);
      if (ctx.mounted) {
        _toast(ctx, 'Restore stopped: $e. Undo restore, under Backup and restore, puts everything back.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final f = widget.file, t = f.at.toLocal();

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            topBar(context, Ph.caretLeft, 'Restore'),
            Expanded(
              child: page([
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), color: lilac.field),
                  child: Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(color: lilac.fill, borderRadius: BorderRadius.circular(16)),
                        child: Icon(Ph.fileText, size: 22, color: lilac.big),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              f.name.isEmpty ? 'MyTrack backup' : f.name,
                              style: ts(17, w: w7),
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Saved ${shortDate(t)}, ${t.year} · ${t.hour}:${'${t.minute}'.padLeft(2, '0')}'
                              '${f.appVersion.isEmpty ? '' : ' · MyTrack ${f.appVersion}'}',
                              style: ts(15, c: n400),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                sectionHead('Choose what to restore'),
                Card2(
                  pad: const EdgeInsets.symmetric(horizontal: 6),
                  child: Column(
                    children: [
                      for (final (m, h) in mods)
                        CheckboxListTile(
                          value: picked.contains(h.key),
                          onChanged: (v) => setState(() => v! ? picked.add(h.key) : picked.remove(h.key)),
                          controlAffinity: ListTileControlAffinity.leading,
                          activeColor: lilac.bright,
                          checkColor: ink,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                          title: Text(m.name, style: ts(17, w: w7)),
                          subtitle: Text(
                            'In the file: ${h.describe(f.sections[h.key]!)}\n'
                            'On this phone now: ${now[h.key] ?? '…'}',
                            style: ts(15, c: n400, h: 1.45),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  "Restoring replaces what's checked; it doesn't merge. Your current data is set aside first, "
                  'so you can undo this.',
                  style: ts(15, c: n400, h: 1.5),
                ),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
              child: Column(
                children: [
                  Primary(
                    busy ? 'Restoring…' : 'Replace ${picked.length} module${picked.length == 1 ? '' : 's'}…',
                    color: fail,
                    onTap: picked.isEmpty || busy ? null : _replace,
                  ),
                  const SizedBox(height: 4),
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    style: TextButton.styleFrom(foregroundColor: n400, minimumSize: const Size.fromHeight(52)),
                    child: const Text('Cancel'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A file that can't be restored, and why. Nothing has been written at this point.
class RefusedPage extends StatelessWidget {
  const RefusedPage(this.error, this.modules, {super.key});
  final BackupError error;
  final List<Module> modules;
  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          topBar(context, Ph.caretLeft, 'Restore'),
          Expanded(
            child: page([
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: fail.withValues(alpha: .5)),
                  ),
                  child: const Icon(Ph.fileX, size: 26, color: fail),
                ),
              ),
              const SizedBox(height: 18),
              Text(error.title, style: ts(28, w: w8, ls: -0.02, h: 1.2)),
              const SizedBox(height: 8),
              Text(error.body, style: ts(17, c: n300, h: 1.55)),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
            child: Column(
              children: [
                if (error.newer) ...[
                  Primary(
                    'Check for updates',
                    onTap: () async {
                      await checkForUpdate();
                      if (!context.mounted) return;
                      latest != null ? showUpdate(context) : _toast(context, updateStatus.value);
                    },
                  ),
                  const SizedBox(height: 4),
                ],
                TextButton(
                  onPressed: () {
                    final nav = Navigator.of(context);
                    nav.pop();
                    pickRestore(nav.context, modules);
                  },
                  style: TextButton.styleFrom(foregroundColor: n400, minimumSize: const Size.fromHeight(52)),
                  child: const Text('Choose another file'),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
