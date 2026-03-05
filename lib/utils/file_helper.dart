import 'dart:io';
import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:open_filex/open_filex.dart';
import 'package:flutter/material.dart';
import 'package:gal/gal.dart';

class FileHelper {
  static final Dio _dio = Dio();

  static Future<void> downloadFile(
      BuildContext context, String url, String fileName) async {
    try {
      // Always download to app-specific temp first (no permissions needed)
      final tempDir = await getTemporaryDirectory();
      final tempPath = '${tempDir.path}/$fileName';

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Downloading $fileName...'),
            backgroundColor: const Color(0xDD1a1a2e),
          ),
        );
      }

      await _dio.download(url, tempPath);

      // Move to visible Downloads folder
      String finalPath = tempPath;
      if (Platform.isAndroid) {
        finalPath = await _saveToDownloads(tempPath, fileName);
      }

      if (context.mounted) {
        if (finalPath == 'Gallery') {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Saved to Photos Gallery'),
              backgroundColor: Color(0xDD1a1a2e),
            ),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Saved: $fileName'),
              backgroundColor: const Color(0xDD1a1a2e),
              action: SnackBarAction(
                label: 'OPEN',
                textColor: const Color(0xFF6366f1),
                onPressed: () => openFile(finalPath),
              ),
            ),
          );
        }
      }
    } catch (e) {
      debugPrint('Error downloading file: $e');
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content:
                Text('Download failed: ${e.toString().split(':').last.trim()}'),
            backgroundColor: const Color(0xDDff4757),
          ),
        );
      }
    }
  }

  /// Save file to Downloads directory or Gallery with proper Android scoped storage handling
  static Future<String> _saveToDownloads(
      String tempPath, String fileName) async {
    final isImage = fileName.toLowerCase().endsWith('.jpg') ||
        fileName.toLowerCase().endsWith('.jpeg') ||
        fileName.toLowerCase().endsWith('.png');

    // 1. If it's an image, save directly to Gallery making it visible in Photos app
    if (isImage) {
      try {
        final hasAccess = await Gal.hasAccess(toAlbum: false);
        if (!hasAccess) {
          await Gal.requestAccess(toAlbum: false);
        }

        await Gal.putImage(tempPath, album: 'MyChatBot');

        // Clean up temp
        try {
          File(tempPath).deleteSync();
        } catch (_) {}

        // Gal successfully saved, but doesn't return the raw system path.
        // Returning a placeholder that the UI can catch or ignore.
        return 'Gallery';
      } catch (e) {
        debugPrint('Gallery save failed: $e');
      }
    }

    // 2. For Documents/PDFs, try app-accessible public directories in order of visibility
    final directories = <Directory>[];

    final extDir = await getExternalStorageDirectory();
    if (extDir != null) {
      // Try resolving to the public Documents path instead of app-specific Downloads
      // Android scoped storage allows access to /storage/emulated/0/Documents
      final publicDocs = Directory('/storage/emulated/0/Documents/MyChatBot');
      if (!publicDocs.existsSync()) {
        try {
          publicDocs.createSync(recursive: true);
        } catch (_) {}
      }
      if (publicDocs.existsSync()) {
        directories.add(publicDocs);
      }

      // Fallback to app-specific Downloads
      final downloadsDir = Directory('${extDir.path}/Downloads');
      if (!downloadsDir.existsSync()) {
        downloadsDir.createSync(recursive: true);
      }
      directories.add(downloadsDir);
    }

    // Fallback: app documents directory
    final docsDir = await getApplicationDocumentsDirectory();
    directories.add(docsDir);

    // Try each directory
    for (final dir in directories) {
      try {
        final savePath = '${dir.path}/$fileName';
        await File(tempPath).copy(savePath);

        // Clean up temp file
        try {
          File(tempPath).deleteSync();
        } catch (_) {}

        // Trigger media scan so it shows in file manager
        try {
          await Process.run('am', [
            'broadcast',
            '-a',
            'android.intent.action.MEDIA_SCANNER_SCAN_FILE',
            '-d',
            'file://$savePath',
          ]);
        } catch (_) {}

        return savePath;
      } catch (e) {
        debugPrint('Failed to save to ${dir.path}: $e');
        continue;
      }
    }

    // If all fail, return the temp path (file still accessible)
    return tempPath;
  }

  static Future<void> openFile(String filePath) async {
    try {
      await OpenFilex.open(filePath);
    } catch (e) {
      debugPrint('Error opening file: $e');
    }
  }
}
