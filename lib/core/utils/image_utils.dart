import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;

class ImageUtils {
  static Future<String> saveImagePermanently(String tempPath) async {
    final directory = await getApplicationDocumentsDirectory();
    final name = p.basename(tempPath);
    
    // Create a unique name to avoid collisions if multiple images have same temp name
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final uniqueName = '${timestamp}_$name';
    
    final permanentPath = p.join(directory.path, 'product_images', uniqueName);
    
    // Ensure directory exists
    final folder = Directory(p.join(directory.path, 'product_images'));
    if (!await folder.exists()) {
      await folder.create(recursive: true);
    }

    final File tempFile = File(tempPath);
    final File newFile = await tempFile.copy(permanentPath);
    
    return newFile.path;
  }

  static Future<void> deleteImage(String path) async {
    try {
      final file = File(path);
      if (await file.exists()) {
        await file.delete();
      }
    } catch (e) {
      // Ignore errors during deletion
    }
  }
}
