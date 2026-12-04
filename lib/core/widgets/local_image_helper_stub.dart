import 'package:flutter/widgets.dart';

ImageProvider? createLocalImageProvider(String path) => null;

Widget? buildLocalImageWidget(
  String path, {
  Key? key,
  required double width,
  required double height,
  required BoxFit fit,
  Widget Function(BuildContext, Object, StackTrace?)? errorBuilder,
}) =>
    null;

Future<void> evictLocalImageProvider(String path) async {}
