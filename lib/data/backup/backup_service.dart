import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' as raw;

import '../../core/network/preference_service.dart';
import '../../domain/repositories/sales_repository.dart';
import '../datasources/local/app_database.dart';
import '../repositories/sales_repository_impl.dart' show backupFormatVersion;

/// What a backup holds, shown before anything is replaced.
class BackupSummary {
  final DateTime? createdAt;
  final int sales;
  final int products;
  final int customers;
  final int purchases;
  final int expenses;

  const BackupSummary({
    required this.createdAt,
    required this.sales,
    required this.products,
    required this.customers,
    required this.purchases,
    required this.expenses,
  });
}

/// The file isn't a Salescheck backup, or it is damaged.
class NotABackupException extends FormatException {
  const NotABackupException([super.message = 'Not a Salescheck backup']);
}

/// A backup file that was read and checked, ready to restore. Call
/// [BackupService.restore] or [discard] when done with it.
class OpenedBackup {
  final BackupSummary summary;
  final Directory _dir;

  /// Set for an older JSON backup (Drive backups made before 1.3).
  final Object? _legacyJson;

  OpenedBackup._(this.summary, this._dir, [this._legacyJson]);

  File get _database => File(p.join(_dir.path, BackupService._databaseName));
  File get _settings => File(p.join(_dir.path, BackupService._settingsName));
  Directory get _images => Directory(p.join(_dir.path, BackupService._imagesFolder));

  Future<void> discard() async {
    try {
      if (await _dir.exists()) await _dir.delete(recursive: true);
    } catch (_) {}
  }
}

/// Full backups as one zip: a snapshot of the whole database, the sale
/// photos, the shop's preferences and a manifest.
///
/// The database is copied as a file, so every table and column is in the
/// backup without listing them here. A backup from an older version is
/// brought up to date by the database's own migrations before it is
/// restored; one from a newer version is refused.
class BackupService {
  final AppDatabase db;
  final SalesRepository sales;
  final PreferenceService preferences;
  final Future<Directory> Function() documentsDir;
  final Future<Directory> Function() tempDir;
  final String appVersion;

  /// Runs after a restore (reload screens that don't watch the database).
  final Future<void> Function()? onRestored;

  BackupService({
    required this.db,
    required this.sales,
    required this.preferences,
    required this.documentsDir,
    required this.tempDir,
    required this.appVersion,
    this.onRestored,
  });

  static const kind = 'salescheck-backup';

  /// The zip layout. Raise it only for changes older apps can't read.
  static const archiveFormat = 1;

  static const _manifestName = 'manifest.json';
  static const _databaseName = 'data.sqlite';
  static const _settingsName = 'settings.json';
  static const _imagesFolder = 'images';

  /// Where sale photos live (see ImageUtils.saveImagePermanently).
  static const photosFolder = 'product_images';

  // ------------------------------------------------------------------ create

  /// Writes a backup zip into [into] (the temp folder by default) and
  /// returns it.
  Future<File> create({Directory? into, String? fileName}) async {
    final now = DateTime.now();
    final outDir = into ?? await tempDir();
    await outDir.create(recursive: true);
    final out = File(p.join(
      outDir.path,
      fileName ?? 'Salescheck-backup-${DateFormat('yyyy-MM-dd-HHmm').format(now)}.zip',
    ));
    final work = await _workDir();
    try {
      final snapshot = File(p.join(work.path, _databaseName));
      await db.customStatement('VACUUM INTO ?', [snapshot.path]);
      final photos = await _photoFiles();
      final manifest = {
        'kind': kind,
        'format': archiveFormat,
        'schemaVersion': db.schemaVersion,
        'appVersion': appVersion,
        'createdAt': now.millisecondsSinceEpoch,
        'counts': await _counts(db),
        'photos': photos.length,
      };

      if (await out.exists()) await out.delete();
      final zip = ZipFileEncoder()..create(out.path);
      zip.addArchiveFile(ArchiveFile.string(_manifestName, jsonEncode(manifest)));
      zip.addArchiveFile(ArchiveFile.string(
        _settingsName,
        jsonEncode(preferences.backupSettings()),
      ));
      await zip.addFile(snapshot, _databaseName);
      for (final photo in photos) {
        await zip.addFile(photo, '$_imagesFolder/${p.basename(photo.path)}');
      }
      await zip.close();
      return out;
    } catch (_) {
      if (await out.exists()) await out.delete();
      rethrow;
    } finally {
      await _deleteQuietly(work);
    }
  }

  /// A backup for the share sheet. The app's share folder is emptied first:
  /// the last shared file may still be in use until the next save.
  Future<File> createForSharing() async {
    final shared = Directory(p.join((await tempDir()).path, 'shared-backups'));
    await _deleteQuietly(shared);
    return create(into: shared);
  }

  /// Every sale photo that is still on the device, once each.
  Future<List<File>> _photoFiles() async {
    final docs = await documentsDir();
    final rows = await db
        .customSelect(
          "SELECT images FROM sales WHERE images IS NOT NULL AND images != ''",
        )
        .get();
    final byName = <String, File>{};
    for (final row in rows) {
      for (final path in _decodePaths(row.read<String>('images'))) {
        final file = _locatePhoto(path, docs);
        if (file != null) byName.putIfAbsent(p.basename(file.path), () => file);
      }
    }
    return byName.values.toList();
  }

  /// The photo at [path], or the one with its name in the photos folder
  /// (iOS moves the app's folder, which breaks stored full paths).
  static File? _locatePhoto(String path, Directory docs) {
    final file = File(path);
    if (file.existsSync()) return file;
    final moved = File(p.join(docs.path, photosFolder, p.basename(path)));
    return moved.existsSync() ? moved : null;
  }

  static List<String> _decodePaths(String json) {
    try {
      final decoded = jsonDecode(json);
      if (decoded is List) return decoded.whereType<String>().toList();
    } catch (_) {}
    return const [];
  }

  // -------------------------------------------------------------------- open

  /// Reads and checks a backup file (a zip, or an older JSON backup).
  /// Throws [NotABackupException] or [UnsupportedBackupFormatException].
  Future<OpenedBackup> open(File file) async {
    if (!await _isZip(file)) return _openLegacyJson(file);
    final work = await _workDir();
    late final Map<String, dynamic> manifest;
    try {
      final input = InputFileStream(file.path);
      try {
        final Archive archive;
        try {
          archive = ZipDecoder().decodeStream(input);
        } catch (_) {
          throw const NotABackupException();
        }
        final manifestFile = archive.findFile(_manifestName);
        if (manifestFile == null) throw const NotABackupException();
        try {
          manifest = Map<String, dynamic>.from(
            jsonDecode(utf8.decode(manifestFile.content)) as Map,
          );
        } catch (_) {
          throw const NotABackupException();
        }
        if (manifest['kind'] != kind) throw const NotABackupException();
        final format = manifest['format'];
        final schema = manifest['schemaVersion'];
        if (format is! int || schema is! int) throw const NotABackupException();
        if (format > archiveFormat || schema > db.schemaVersion) {
          throw const UnsupportedBackupFormatException();
        }

        // Only the files a backup should have; names are never trusted as
        // paths.
        for (final entry in archive.files) {
          if (!entry.isFile) continue;
          final String target;
          if (entry.name == _databaseName || entry.name == _settingsName) {
            target = p.join(work.path, entry.name);
          } else if (p.posix.dirname(entry.name) == _imagesFolder) {
            final name = p.posix.basename(entry.name);
            if (name.isEmpty || name.startsWith('.')) continue;
            target = p.join(work.path, _imagesFolder, name);
          } else {
            continue;
          }
          await Directory(p.dirname(target)).create(recursive: true);
          final output = OutputFileStream(target);
          entry.writeContent(output);
          await output.close();
        }
      } finally {
        await input.close();
      }

      final database = File(p.join(work.path, _databaseName));
      if (!await database.exists()) throw const NotABackupException();
      _checkDatabaseFile(database.path, maxSchema: db.schemaVersion);

      // Bring an older backup up to this version with the app's own
      // migrations, then count what it holds.
      // A second database, on another file: not the shared-executor mistake
      // drift warns about.
      final warn = driftRuntimeOptions.dontWarnAboutMultipleDatabases;
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      final copy = AppDatabase.file(database);
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = warn;
      final Map<String, int> counts;
      try {
        counts = await _counts(copy);
      } finally {
        await copy.close();
      }
      final created = manifest['createdAt'];
      return OpenedBackup._(
        BackupSummary(
          createdAt: created is int ? DateTime.fromMillisecondsSinceEpoch(created) : null,
          sales: counts['sales'] ?? 0,
          products: counts['products'] ?? 0,
          customers: counts['customers'] ?? 0,
          purchases: counts['purchases'] ?? 0,
          expenses: counts['expenses'] ?? 0,
        ),
        work,
      );
    } catch (e) {
      await _deleteQuietly(work);
      if (e is FormatException) rethrow;
      throw NotABackupException('Damaged backup: $e');
    }
  }

  /// A readable SQLite file from this app's schema, no newer than ours.
  static void _checkDatabaseFile(String path, {required int maxSchema}) {
    final raw.Database file;
    try {
      file = raw.sqlite3.open(path, mode: raw.OpenMode.readOnly);
    } catch (_) {
      throw const NotABackupException();
    }
    try {
      final version = file.userVersion;
      if (version < 1) throw const NotABackupException();
      if (version > maxSchema) throw const UnsupportedBackupFormatException();
      final check = file.select('PRAGMA quick_check');
      if (check.isEmpty || check.first.values.first != 'ok') {
        throw const NotABackupException('Damaged backup');
      }
    } on raw.SqliteException {
      throw const NotABackupException('Damaged backup');
    } finally {
      file.close();
    }
  }

  Future<OpenedBackup> _openLegacyJson(File file) async {
    final Object? data;
    try {
      data = jsonDecode(await file.readAsString());
    } catch (_) {
      throw const NotABackupException();
    }
    int count(String key) => data is Map && data[key] is List ? (data[key] as List).length : 0;
    final format = data is Map ? data['format'] : 1;
    if (data is Map && format is num && format > backupFormatVersion) {
      throw const UnsupportedBackupFormatException();
    }
    if (data is! Map && data is! List) throw const NotABackupException();
    final exported = data is Map ? data['exportedAt'] : null;
    return OpenedBackup._(
      BackupSummary(
        createdAt: exported is int ? DateTime.fromMillisecondsSinceEpoch(exported) : null,
        sales: data is List ? data.length : count('sales'),
        products: count('products'),
        customers: count('customers'),
        purchases: count('purchases'),
        expenses: count('expenses'),
      ),
      await _workDir(),
      data,
    );
  }

  // ----------------------------------------------------------------- restore

  /// Replaces everything on this device with [backup]. A copy of the current
  /// data is saved first as `backups/before-restore.zip` in the documents
  /// folder. All or nothing: if copying fails, nothing changes.
  Future<void> restore(OpenedBackup backup) async {
    try {
      final docs = await documentsDir();
      await create(
        into: Directory(p.join(docs.path, 'backups')),
        fileName: 'before-restore.zip',
      );

      if (backup._legacyJson != null) {
        await sales.importBackup(backup._legacyJson);
      } else {
        await _copyPhotos(backup._images, docs);
        await _replaceDatabase(backup._database, docs);
        if (await backup._settings.exists()) {
          try {
            final values = jsonDecode(await backup._settings.readAsString());
            if (values is Map) {
              await preferences.restoreBackupSettings(Map<String, Object?>.from(values));
            }
          } catch (_) {}
        }
      }
      db.markTablesUpdated(db.allTables);
      await onRestored?.call();
    } finally {
      await backup.discard();
    }
  }

  Future<void> _copyPhotos(Directory from, Directory docs) async {
    if (!await from.exists()) return;
    final to = Directory(p.join(docs.path, photosFolder));
    await to.create(recursive: true);
    await for (final entry in from.list()) {
      if (entry is File) await entry.copy(p.join(to.path, p.basename(entry.path)));
    }
  }

  /// Copies every table of [source] over this database's, column by column
  /// as the app defines them, then points sale photos at this device.
  Future<void> _replaceDatabase(File source, Directory docs) async {
    await db.customStatement('ATTACH DATABASE ? AS backup_source', [source.path]);
    try {
      await db.transaction(() async {
        await db.customStatement('PRAGMA defer_foreign_keys = ON');
        for (final table in db.allTables) {
          await db.customStatement('DELETE FROM main."${table.actualTableName}"');
        }
        for (final table in db.allTables) {
          final columns = table.$columns.map((c) => '"${c.name}"').join(', ');
          await db.customStatement(
            'INSERT INTO main."${table.actualTableName}" ($columns) '
            'SELECT $columns FROM backup_source."${table.actualTableName}"',
          );
        }
        await _relinkPhotos(docs);
      });
    } finally {
      await db.customStatement('DETACH DATABASE backup_source');
    }
  }

  Future<void> _relinkPhotos(Directory docs) async {
    final rows = await db
        .customSelect(
          "SELECT id, images FROM sales WHERE images IS NOT NULL AND images != ''",
        )
        .get();
    for (final row in rows) {
      final paths = _decodePaths(row.read<String>('images'));
      if (paths.isEmpty) continue;
      // The copy restored into this device's photos folder wins.
      final relinked = [
        for (final path in paths)
          if (File(p.join(docs.path, photosFolder, p.basename(path))) case final copy
              when copy.existsSync())
            copy.path
          else
            path,
      ];
      await db.customStatement(
        'UPDATE sales SET images = ? WHERE id = ?',
        [jsonEncode(relinked), row.read<int>('id')],
      );
    }
  }

  // ----------------------------------------------------------------- helpers

  static Future<Map<String, int>> _counts(AppDatabase from) async {
    final counts = <String, int>{};
    for (final table in ['sales', 'products', 'customers', 'purchases', 'expenses']) {
      final row = await from.customSelect('SELECT COUNT(*) AS c FROM $table').getSingle();
      counts[table] = row.read<int>('c');
    }
    return counts;
  }

  static Future<bool> _isZip(File file) async {
    final raf = await file.open();
    try {
      final head = await raf.read(2);
      return head.length == 2 && head[0] == 0x50 && head[1] == 0x4b; // "PK"
    } finally {
      await raf.close();
    }
  }

  Future<Directory> _workDir() async {
    final base = await tempDir();
    return base.createTemp('salescheck-backup-');
  }

  static Future<void> _deleteQuietly(FileSystemEntity entity) async {
    try {
      if (await entity.exists()) await entity.delete(recursive: true);
    } catch (_) {}
  }
}
