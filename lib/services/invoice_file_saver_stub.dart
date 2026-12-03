import 'dart:typed_data';

import 'package:printing/printing.dart';

Future<String?> saveInvoiceBytes(Uint8List bytes, String filename) async {
  final ok = await Printing.sharePdf(bytes: bytes, filename: filename);
  return ok ? filename : null;
}
