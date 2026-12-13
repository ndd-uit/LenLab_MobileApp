import 'dart:js_interop';

import 'package:file_selector/file_selector.dart';
import 'package:web/web.dart' as web;

// Installed only while the modal is open, including when the pointer is over Flutter's canvas.
void Function() listenForFiles(
  void Function(List<XFile>) onFiles,
  void Function() onError,
) {
  final over = ((web.Event e) => e.preventDefault()).toJS;
  final drop = ((web.DragEvent event) {
    event.preventDefault();
    final list = event.dataTransfer?.files;
    if (list == null || list.length == 0) return;
    final files = [for (int i = 0; i < list.length; i++) list.item(i)!];
    if (files.fold<double>(0, (sum, f) => sum + f.size) > 22 * 1024 * 1024) {
      onError();
      return;
    }
    Future.wait(
      files.map(
        (file) async => XFile.fromData(
          (await file.arrayBuffer().toDart).toDart.asUint8List(),
          name: file.name,
        ),
      ),
    ).then(onFiles, onError: (Object _) => onError());
  }).toJS;
  web.document.addEventListener('dragover', over);
  web.document.addEventListener('drop', drop);
  return () {
    web.document.removeEventListener('dragover', over);
    web.document.removeEventListener('drop', drop);
  };
}
