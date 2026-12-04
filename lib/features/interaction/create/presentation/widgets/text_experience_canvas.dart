import 'package:flutter/material.dart';

class TextExperienceCanvas extends StatelessWidget {
  final List<Color> gradientColors;
  final TextEditingController textController;

  const TextExperienceCanvas({
    super.key,
    required this.gradientColors,
    required this.textController,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: gradientColors,
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 28),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            TextField(
              textCapitalization: TextCapitalization.sentences,
              controller: textController,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 26,
                fontWeight: FontWeight.bold,
                height: 1.4,
              ),
              maxLines: null,
              cursorColor: Colors.white,
              decoration: const InputDecoration(
                hintText: 'Share a story or quest update...',
                hintStyle: TextStyle(
                  color: Colors.white60,
                  fontSize: 24,
                  fontWeight: FontWeight.w500,
                ),
                border: InputBorder.none,
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'Tap the color circle below to switch backgrounds',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.65),
                fontSize: 13,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
