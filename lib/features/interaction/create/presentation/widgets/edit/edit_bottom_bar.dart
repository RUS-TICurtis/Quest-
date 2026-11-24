import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

class EditBottomBar extends StatelessWidget {
  final VoidCallback onSave;
  final VoidCallback onNext;

  const EditBottomBar({
    super.key,
    required this.onSave,
    required this.onNext,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            // Quick Save / Download
            Container(
              width: 44,
              height: 44,
              decoration: const BoxDecoration(
                color: Colors.black45,
                shape: BoxShape.circle,
              ),
              child: IconButton(
                icon: const Icon(
                  Icons.file_download_outlined,
                  color: Colors.white,
                  size: 22,
                ),
                tooltip: 'Save to device',
                onPressed: () {
                  HapticFeedback.lightImpact();
                  onSave();
                },
              ),
            ),

            // Snapchat-Style "Send To" / "Next" Floating Pill
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: colors.questBlue,
                foregroundColor: Colors.white,
                shape: const StadiumBorder(),
                elevation: 6,
                padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
                shadowColor: colors.questBlue.withValues(alpha: 0.5),
              ),
              onPressed: () {
                HapticFeedback.mediumImpact();
                onNext();
              },
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Send To',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.3,
                    ),
                  ),
                  SizedBox(width: 8),
                  Icon(Icons.arrow_forward_rounded, size: 20),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
