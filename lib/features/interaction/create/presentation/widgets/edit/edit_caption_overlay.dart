import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quest/core/theme/app_colors.dart';

class EditCaptionOverlay extends StatefulWidget {
  final String caption;
  final Color backgroundColor;
  final ValueChanged<String> onCaptionChanged;
  final ValueChanged<Color> onColorChanged;
  final VoidCallback onDismiss;

  const EditCaptionOverlay({
    super.key,
    required this.caption,
    required this.backgroundColor,
    required this.onCaptionChanged,
    required this.onColorChanged,
    required this.onDismiss,
  });

  @override
  State<EditCaptionOverlay> createState() => _EditCaptionOverlayState();
}

class _EditCaptionOverlayState extends State<EditCaptionOverlay> {
  late TextEditingController _controller;
  final FocusNode _focusNode = FocusNode();

  static const List<Color> _palette = [
    Colors.black87,
    AppColors.questBlue,
    AppColors.emerald,
    AppColors.crimson,
    Color(0xFF8B5CF6), // Purple
    AppColors.gold,
  ];

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.caption);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.black54,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Text Input Banner
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: widget.backgroundColor,
                borderRadius: BorderRadius.circular(14),
                boxShadow: const [
                  BoxShadow(
                    color: Colors.black38,
                    blurRadius: 10,
                    offset: Offset(0, 4),
                  ),
                ],
              ),
              child: TextField(
                textCapitalization: TextCapitalization.sentences,
                controller: _controller,
                focusNode: _focusNode,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
                maxLines: 3,
                minLines: 1,
                cursorColor: Colors.white,
                onChanged: widget.onCaptionChanged,
                onSubmitted: (_) => widget.onDismiss(),
                decoration: const InputDecoration(
                  hintText: 'Type a caption…',
                  hintStyle: TextStyle(color: Colors.white70, fontSize: 18),
                  border: InputBorder.none,
                ),
              ),
            ),
            const SizedBox(height: 20),

            // Color Swatches
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: _palette.map((color) {
                final isSelected = widget.backgroundColor == color;
                return GestureDetector(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    widget.onColorChanged(color);
                  },
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 6),
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: isSelected ? Colors.white : Colors.white24,
                        width: isSelected ? 2.5 : 1,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 24),

            // Done Button
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: Colors.black,
                shape: const StadiumBorder(),
                padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 12),
              ),
              onPressed: widget.onDismiss,
              child: const Text(
                'Done',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
