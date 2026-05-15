import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class ExtractedDataCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;
  final Color accentColor;

  const ExtractedDataCard({
    super.key,
    required this.title,
    required this.value,
    required this.icon,
    required this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onLongPress: value != '—'
          ? () {
              copyData(context);
            }
          : null,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.04),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: value != '—' ? accentColor.withOpacity(0.3) : Colors.white.withOpacity(0.06),
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: accentColor.withOpacity(0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: accentColor, size: 20),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.5),
                      fontSize: 11,
                      letterSpacing: 0.8,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    value,
                    style: TextStyle(
                      color: value != '—' ? Colors.white : Colors.white30,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      letterSpacing: value.contains(' ') ? 1.5 : 0,
                    ),
                  ),
                ],
              ),
            ),
            if (value != '—')
              // Icon(Icons.copy_rounded, size: 14, color: Colors.white.withOpacity(0.2)),
              IconButton(
                onPressed: () {
                  copyData(context);
                },
                icon: Icon(
                  Icons.copy_rounded,
                  size: 14,
                  color: Colors.white.withOpacity(0.2),
                ),
              )
          ],
        ),
      ),
    );
  }

  void copyData(BuildContext context) {
    Clipboard.setData(ClipboardData(text: value));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$title copied to clipboard'),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }
}
