import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../models/card_details.dart';
import '../parsers/card_parser.dart';
import '../utils/ocr_service.dart';
import '../widgets/action_button.dart';
import '../widgets/extracted_data_card.dart';
import '../widgets/image_preview.dart';

class CardScannerScreen extends StatefulWidget {
  const CardScannerScreen({super.key});

  @override
  State<CardScannerScreen> createState() => _CardScannerScreenState();
}

class _CardScannerScreenState extends State<CardScannerScreen> {
  final OcrService _ocrService = OcrService();
  final CardParser _parser = CardParser();
  final ImagePicker _picker = ImagePicker();

  File? _imageFile;
  CardDetails? _cardDetails;
  String? _rawText;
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
        _cardDetails = null;
        _rawText = null;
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
      final details = _parser.parseCard(rawText);

      setState(() {
        _rawText = rawText;
        _cardDetails = details;
        _isProcessing = false;
        _errorMessage = details.hasData ? null : 'Could not extract card details. Try a clearer image.';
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
        title: const Text(
          'Card Scanner',
          style: TextStyle(
            fontWeight: FontWeight.w700,
          ),
        ),
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Action buttons
            Row(
              children: [
                Expanded(
                  child: CustomActionButton(
                    icon: Icons.camera_alt_rounded,
                    label: 'Camera',
                    color: const Color(0xFF4F6EF7),
                    onTap: () => _pickImage(ImageSource.camera),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: CustomActionButton(
                    icon: Icons.photo_library_rounded,
                    label: 'Gallery',
                    color: const Color(0xFF7B5EF7),
                    onTap: () => _pickImage(ImageSource.gallery),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),

            // Image preview
            if (_imageFile != null) ImagePreview(imageFile: _imageFile!, aspectRatio: 1.586),

            const SizedBox(height: 16),

            // Loading
            if (_isProcessing)
              const Center(
                child: Column(
                  children: [
                    CircularProgressIndicator(color: Color(0xFF4F6EF7)),
                    SizedBox(height: 12),
                    Text('Extracting card data...', style: TextStyle(color: Colors.white70)),
                  ],
                ),
              ),

            // Error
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

            // Results
            if (_cardDetails != null && !_isProcessing) ...[
              const SizedBox(height: 8),

              // Validity badge
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                decoration: BoxDecoration(
                  color: (_cardDetails!.isValid ? Colors.green : Colors.orange).withOpacity(0.15),
                  borderRadius: BorderRadius.circular(30),
                  border: Border.all(
                    color: (_cardDetails!.isValid ? Colors.green : Colors.orange).withOpacity(0.4),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _cardDetails!.isValid ? Icons.verified_rounded : Icons.warning_rounded,
                      size: 16,
                      color: _cardDetails!.isValid ? Colors.green : Colors.orange,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      _cardDetails!.isValid ? 'Valid Card (Luhn ✓)' : 'Luhn Check Failed',
                      style: TextStyle(
                        color: _cardDetails!.isValid ? Colors.green : Colors.orange,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              ExtractedDataCard(
                title: 'Card Number',
                value: _cardDetails!.maskedCardNumber,
                icon: Icons.credit_card_rounded,
                accentColor: const Color(0xFF4F6EF7),
              ),
              const SizedBox(height: 12),
              ExtractedDataCard(
                title: 'Expiry Date',
                value: _cardDetails!.expiryDate ?? '—',
                icon: Icons.calendar_today_rounded,
                accentColor: const Color(0xFF4F6EF7),
              ),
              const SizedBox(height: 12),
              ExtractedDataCard(
                title: 'Card Holder',
                value: _cardDetails!.cardHolderName ?? '—',
                icon: Icons.person_rounded,
                accentColor: const Color(0xFF4F6EF7),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
