import 'dart:io';

Future<void> deleteTempFileIfExists(String? path) async {
  if (path == null || path.trim().isEmpty) return;
  try {
    final file = File(path);
    if (await file.exists()) {
      await file.delete();
    }
  } catch (_) {
    // Ignore cleanup errors for transient OS cache files.
  }
}
