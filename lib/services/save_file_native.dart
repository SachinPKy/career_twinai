import 'dart:io';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';

Future<void> saveBytes(
    {required String fileName,
    required Uint8List bytes,
    required String mime}) async {
  final path =
      await FilePicker.platform.saveFile(fileName: fileName, bytes: bytes);
  // Desktop pickers only return the selected path. Mobile plugins write the bytes.
  if (path != null && !Platform.isAndroid && !Platform.isIOS) {
    await File(path).writeAsBytes(bytes, flush: true);
  }
}
