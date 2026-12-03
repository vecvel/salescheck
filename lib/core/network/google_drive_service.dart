import 'dart:io';

import 'package:googleapis/drive/v3.dart' as drive;
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

class GoogleDriveService {
  final drive.DriveApi driveApi;

  GoogleDriveService(this.driveApi);

  Future<String> _getOrCreateFolder(String folderName, {String? parentId}) async {
    final query = "name = '$folderName' and mimeType = 'application/vnd.google-apps.folder' and trashed = false${parentId != null ? " and '$parentId' in parents" : ""}";
    final folderList = await driveApi.files.list(q: query);

    if (folderList.files != null && folderList.files!.isNotEmpty) {
      return folderList.files!.first.id!;
    } else {
      final folder = drive.File()
        ..name = folderName
        ..mimeType = 'application/vnd.google-apps.folder'
        ..parents = parentId != null ? [parentId] : null;
      final createdFolder = await driveApi.files.create(folder);
      return createdFolder.id!;
    }
  }

  Future<String> _ensurePath(List<String> pathSegments) async {
    String? currentParentId;
    for (final segment in pathSegments) {
      currentParentId = await _getOrCreateFolder(segment, parentId: currentParentId);
    }
    return currentParentId!;
  }

  static const _root = ['Vecvel', 'Tools', 'Salescheck-App'];

  /// Format-1 backups (bare list of sales), written by app versions before
  /// products. Old builds list every file in their folder and try to read it,
  /// so each new format gets a folder of its own.
  static const _legacyFolder = 'Backups';

  /// Format-2 and format-3 JSON backups (before 1.3).
  static const _jsonFolder = 'Backups-v2';

  /// Full backup files (zip: database, photos, settings).
  static const _folder = 'Backups-v3';

  /// Uploads a backup file made by BackupService.
  Future<void> uploadBackupFile(File backup) async {
    final folderId = await _ensurePath([..._root, _folder]);
    final file = drive.File()
      ..name = p.basename(backup.path)
      ..mimeType = 'application/zip'
      ..parents = [folderId];
    final media = drive.Media(
      backup.openRead(),
      await backup.length(),
      contentType: 'application/zip',
    );
    await driveApi.files.create(file, uploadMedia: media);
  }

  /// Backups in every format, newest first.
  Future<List<drive.File>> listBackups() async {
    final files = <drive.File>[
      for (final folder in [_folder, _jsonFolder, _legacyFolder])
        ...await _listFiles(await _ensurePath([..._root, folder])),
    ];
    final epoch = DateTime.fromMillisecondsSinceEpoch(0);
    files.sort((a, b) => (b.createdTime ?? epoch).compareTo(a.createdTime ?? epoch));
    return files;
  }

  Future<List<drive.File>> _listFiles(String folderId) async {
    final query = "'$folderId' in parents and trashed = false"
        " and mimeType != 'application/vnd.google-apps.folder'";
    final list = await driveApi.files.list(
      q: query,
      orderBy: 'createdTime desc',
      $fields: 'files(id, name, createdTime, size)',
    );
    return list.files ?? [];
  }

  /// Saves a backup from Drive into [target] (a zip or an older JSON file).
  Future<File> downloadBackup(String fileId, File target) async {
    final response = await driveApi.files.get(
      fileId,
      downloadOptions: drive.DownloadOptions.fullMedia,
    ) as drive.Media;
    final sink = target.openWrite();
    try {
      await sink.addStream(response.stream);
    } finally {
      await sink.close();
    }
    return target;
  }
}

class GoogleHttpClient extends http.BaseClient {
  final Map<String, String> _headers;
  final http.Client _client = http.Client();

  GoogleHttpClient(this._headers);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    request.headers.addAll(_headers);
    return _client.send(request);
  }
}
