import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';

class AssignmentPdf {
  static const maxBytes = 768000;
  final String name;
  final Uint8List bytes;
  const AssignmentPdf(this.name, this.bytes);

  static bool valid(Uint8List bytes) =>
      bytes.length >= 5 &&
      bytes.length <= maxBytes &&
      bytes[0] == 37 &&
      bytes[1] == 80 &&
      bytes[2] == 68 &&
      bytes[3] == 70 &&
      bytes[4] == 45;

  static Future<AssignmentPdf?> pick({bool allFiles = false}) async {
    final file = await FilePicker.pickFile(
      type: allFiles ? FileType.any : FileType.custom,
      allowedExtensions: allFiles ? null : ['pdf'],
      dialogTitle: 'Choose assignment PDF',
    );
    if (file == null) return null;
    if (!file.name.toLowerCase().endsWith('.pdf') ||
        await file.length() > maxBytes) {
      throw StateError('Choose a PDF no larger than 750 KB.');
    }
    final bytes = await file.readAsBytes();
    if (!valid(bytes)) throw StateError('Invalid PDF or file exceeds 750 KB.');
    var stem = file.name
        .substring(0, file.name.length - 4)
        .replaceAll(RegExp(r'[^a-zA-Z0-9._ -]'), '_')
        .trim();
    if (stem.isEmpty) stem = 'assignment';
    if (stem.length > 140) stem = stem.substring(0, 140);
    return AssignmentPdf('$stem.pdf', bytes);
  }
}

class AssignmentPdfButton extends StatefulWidget {
  final DocumentReference<Map<String, dynamic>> reference;
  final String name;
  final int size;
  const AssignmentPdfButton({
    super.key,
    required this.reference,
    required this.name,
    required this.size,
  });
  @override
  State<AssignmentPdfButton> createState() => _AssignmentPdfButtonState();
}

class _AssignmentPdfButtonState extends State<AssignmentPdfButton> {
  bool _busy = false;
  Future<void> _download() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (_busy || uid == null) return;
    setState(() => _busy = true);
    try {
      final snap = await widget.reference
          .collection('attachments')
          .doc('pdf')
          .get(const GetOptions(source: Source.server));
      final blob = snap.data()?['bytes'];
      if (blob is! Blob ||
          !AssignmentPdf.valid(blob.bytes) ||
          blob.bytes.length != widget.size) {
        throw StateError('Attachment unavailable or invalid.');
      }
      if (!mounted || FirebaseAuth.instance.currentUser?.uid != uid) return;
      final saved = await FilePicker.saveFile(
        fileName: widget.name,
        bytes: blob.bytes,
        mimeType: 'application/pdf',
        dialogTitle: 'Save assignment PDF',
      );
      if (mounted && saved != null) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('PDF saved.')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Download failed: $e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    onPressed: _busy ? null : _download,
    icon: const Icon(Icons.download),
    label: Text(_busy ? 'Downloading...' : widget.name),
  );
}
