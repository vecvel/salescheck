import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'export_sink.dart';

/// Saves the Assistant's files in the app's documents folder under
/// `exports/`, then tells the chat ([onSaved]) so it can show a card.
///
/// Names are made safe for the file system; a name already taken gets
/// " (2)", " (3)"… so an older card keeps its own file.
class AppExportSink implements ExportSink {
  /// Called with each saved file, e.g. `AssistantController.addFile`.
  final void Function(ExportedFile file)? onSaved;

  /// The folder `exports/` goes in. Defaults to the documents folder.
  final Future<Directory> Function() _root;

  AppExportSink({this.onSaved, Future<Directory> Function()? root})
    : _root = root ?? getApplicationDocumentsDirectory;

  static const folder = 'exports';

  /// [path] (a file this sink saved) as the chat keeps it: relative to the
  /// documents folder, e.g. `exports/Sales.pdf`. iOS moves the app's
  /// folder on updates and restores, so a full path would go stale.
  static String storedPath(String path) =>
      p.posix.join(folder, p.basename(path));

  /// Where a [stored] path is now, under the documents folder [rootPath].
  /// Older chats kept full paths; those are looked for under `exports/`
  /// by their name.
  static String resolve(String stored, String rootPath) {
    final relative = p.isAbsolute(stored) || p.posix.isAbsolute(stored)
        ? storedPath(stored)
        : stored;
    return p.normalize(p.join(rootPath, relative));
  }

  /// Longest file name kept, extension included.
  static const maxNameLength = 100;

  @override
  Future<ExportedFile> save({
    required String name,
    required String mimeType,
    required Uint8List bytes,
  }) async {
    final dir = Directory(p.join((await _root()).path, folder));
    await dir.create(recursive: true);
    final file = await _freeFile(dir, safeFileName(name, mimeType));
    await file.writeAsBytes(bytes, flush: true);
    final saved = ExportedFile(
      name: p.basename(file.path),
      path: file.path,
      mimeType: mimeType,
    );
    onSaved?.call(saved);
    return saved;
  }

  Future<File> _freeFile(Directory dir, String name) async {
    final base = p.basenameWithoutExtension(name);
    final ext = p.extension(name);
    var candidate = File(p.join(dir.path, name));
    for (var n = 2; await candidate.exists(); n++) {
      candidate = File(p.join(dir.path, '$base ($n)$ext'));
    }
    return candidate;
  }

  /// [name] without characters file systems reject, trimmed, at most
  /// [maxNameLength] long, with an extension that fits [mimeType] when it
  /// has none.
  static String safeFileName(String name, String mimeType) {
    var clean = name
        .replaceAll(RegExp(r'[\x00-\x1f\x7f/\\:*?"<>|]'), '-')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    // No hidden files or "..".
    clean = clean.replaceFirst(RegExp(r'^[.\s-]+'), '').trim();
    var ext = p.extension(clean);
    var base = clean.substring(0, clean.length - ext.length).trim();
    final known = _extensionFor(mimeType);
    if (known.isNotEmpty && ext.toLowerCase() != known) {
      // "Sales v1.2" as a PDF is "Sales v1.2.pdf".
      base = clean;
      ext = known;
    } else if (ext.length > 6) {
      base = clean;
      ext = '';
    }
    if (base.isEmpty) base = 'export';
    final room = maxNameLength - ext.length;
    if (base.length > room) base = base.substring(0, room).trim();
    return '$base$ext';
  }

  static String _extensionFor(String mimeType) => switch (mimeType) {
    'application/pdf' => '.pdf',
    'text/csv' => '.csv',
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet' =>
      '.xlsx',
    'text/plain' => '.txt',
    'application/json' => '.json',
    _ => '',
  };
}
