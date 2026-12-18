import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

class RequestReviewFilePicker extends FilePicker {
  static const filename = 'review-evidence.pdf';

  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    bool allowCompression = false,
    int compressionQuality = 0,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async {
    final bytes = Uint8List.fromList('%PDF-1.4\nreview fixture'.codeUnits);
    return FilePickerResult([
      PlatformFile(name: filename, size: bytes.length, bytes: bytes),
    ]);
  }
}
