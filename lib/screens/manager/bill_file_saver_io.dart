import 'dart:io';
import 'dart:typed_data';
import 'package:path_provider/path_provider.dart';

Future<String?> trySavePdfToDownloads(Uint8List bytes, String filename) async {
  final safeName = filename.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
  if (Platform.isAndroid) {
    try {
      final dlDir = Directory('/storage/emulated/0/Download');
      if (await dlDir.exists()) {
        final target = File('${dlDir.path}/$safeName');
        await target.writeAsBytes(bytes, flush: true);
        return target.path;
      }
    } catch (_) {
      // Scoped storage fallback handled below
    }
  }
  try {
    final docsDir = await getApplicationDocumentsDirectory();
    final target = File('${docsDir.path}/$safeName');
    await target.writeAsBytes(bytes, flush: true);
    return target.path;
  } catch (_) {
    return null;
  }
}
