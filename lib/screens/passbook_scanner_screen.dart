import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../models/bank_details.dart';
import '../parsers/passbook_parser.dart';
import '../utils/ocr_service.dart';
import '../widgets/action_button.dart';
import '../widgets/extracted_data_card.dart';
import '../widgets/image_preview.dart';

class PassbookScannerScreen extends StatefulWidget {
  const PassbookScannerScreen({super.key});

  @override
  State<PassbookScannerScreen> createState() => _PassbookScannerScreenState();
}

class _PassbookScannerScreenState extends State<PassbookScannerScreen> {
  final OcrService _ocrService = OcrService();
  final PassbookParser _parser = PassbookParser();
  final ImagePicker _picker = ImagePicker();

  File? _imageFile;
  BankDetails? _bankDetails;
  bool _isProcessing = false;
  String? _errorMessage;

  @override
  void dispose() {
    _ocrService.dispose();
    super.dispose();
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final picked = await _picker.pickImage(
        source: source,
        imageQuality: 90,
      );
      if (picked == null) return;

      setState(() {
        _imageFile = File(picked.path);
        _bankDetails = null;
        _errorMessage = null;
        _isProcessing = true;
      });

      await _processImage(_imageFile!);
    } catch (e) {
      setState(() {
        _errorMessage = 'Failed to pick image: $e';
        _isProcessing = false;
      });
    }
  }

  Future<void> _processImage(File file) async {
    try {
      final rawText = await _ocrService.extractText(file);
      final details = _parser.parsePassbook(rawText);

      setState(() {
        _bankDetails = details;
        _isProcessing = false;
        _errorMessage = details.hasData ? null : 'Could not extract passbook details. Try a clearer image.';
      });
    } catch (e) {
      setState(() {
        _errorMessage = 'OCR failed: $e';
        _isProcessing = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0D0D1A),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        title: const Text('Passbook Scanner', style: TextStyle(fontWeight: FontWeight.w700)),
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: CustomActionButton(
                    icon: Icons.camera_alt_rounded,
                    label: 'Camera',
                    color: const Color(0xFF00C896),
                    onTap: () => _pickImage(ImageSource.camera),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: CustomActionButton(
                    icon: Icons.photo_library_rounded,
                    label: 'Gallery',
                    color: const Color(0xFF00A878),
                    onTap: () => _pickImage(ImageSource.gallery),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            if (_imageFile != null) ImagePreview(imageFile: _imageFile!, aspectRatio: 1.414),
            const SizedBox(height: 16),
            if (_isProcessing)
              const Center(
                child: Column(
                  children: [
                    CircularProgressIndicator(color: Color(0xFF00C896)),
                    SizedBox(height: 12),
                    Text('Extracting passbook data...', style: TextStyle(color: Colors.white70)),
                  ],
                ),
              ),
            if (_errorMessage != null && !_isProcessing)
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.red.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.red.withOpacity(0.3)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.error_outline, color: Colors.redAccent),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        _errorMessage!,
                        style: const TextStyle(color: Colors.redAccent),
                      ),
                    ),
                  ],
                ),
              ),
            if (_bankDetails != null && !_isProcessing) ...[
              const SizedBox(height: 8),
              ExtractedDataCard(
                title: 'Account Holder',
                value: _bankDetails!.accountHolderName ?? '—',
                icon: Icons.person_rounded,
                accentColor: const Color(0xFF00C896),
              ),
              const SizedBox(height: 12),
              ExtractedDataCard(
                title: 'Account Number',
                value: _bankDetails!.accountNumber ?? '—',
                icon: Icons.account_balance_rounded,
                accentColor: const Color(0xFF00C896),
              ),
              const SizedBox(height: 12),
              ExtractedDataCard(
                title: 'IFSC Code',
                value: _bankDetails!.ifscCode ?? '—',
                icon: Icons.code_rounded,
                accentColor: const Color(0xFF00C896),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
