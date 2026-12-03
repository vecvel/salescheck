import 'dart:typed_data';

/// A file a tool made for the user, such as a PDF or a CSV sheet.
class ExportedFile {
  /// Shown to the user, e.g. "Sales 1-31 Oct 2026.pdf".
  final String name;

  /// Where the file was written on this phone.
  final String path;

  /// `application/pdf` or `text/csv`.
  final String mimeType;

  const ExportedFile({
    required this.name,
    required this.path,
    required this.mimeType,
  });
}

/// Where export tools put their files. The app writes them to its own
/// folder and shows a card in the chat to open or share them; tests keep
/// them in memory.
abstract class ExportSink {
  /// Saves [bytes] as [name] and tells the chat about it.
  Future<ExportedFile> save({
    required String name,
    required String mimeType,
    required Uint8List bytes,
  });
}
