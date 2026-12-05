import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:image_picker/image_picker.dart';

/// A picture the user chose: its bytes and its file name.
typedef PickedImage = ({Uint8List bytes, String name});

/// Opens the photo gallery (phones, tablets) or a file dialog (computers).
Future<PickedImage?> pickImageFromDevice() async {
  final file = await ImagePicker().pickImage(
    source: ImageSource.gallery,
    requestFullMetadata: false,
  );
  if (file == null) return null;
  return (bytes: await file.readAsBytes(), name: file.name);
}

/// Picture types a board file may name; anything else (HEIC, TIFF...) is
/// converted to PNG first.
const Set<String> boardImageTypes = {
  'png',
  'jpg',
  'jpeg',
  'gif',
  'webp',
  'bmp',
};

/// The picture as bytes the board can keep, with their file type.
Future<({Uint8List bytes, String type})> boardImageFrom(
  PickedImage picked,
) async {
  final dot = picked.name.lastIndexOf('.');
  final type = dot < 0 ? '' : picked.name.substring(dot + 1).toLowerCase();
  if (boardImageTypes.contains(type)) return (bytes: picked.bytes, type: type);
  final codec = await ui.instantiateImageCodec(picked.bytes);
  final frame = await codec.getNextFrame();
  final png = await frame.image.toByteData(format: ui.ImageByteFormat.png);
  frame.image.dispose();
  codec.dispose();
  if (png == null) throw const FormatException('Could not read the picture');
  return (bytes: png.buffer.asUint8List(), type: 'png');
}
