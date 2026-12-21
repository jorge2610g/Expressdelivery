import 'package:flutter/widgets.dart';

const bool expressMapboxNativeSupported = false;

class ExpressMapboxNativeBasemap extends StatelessWidget {
  const ExpressMapboxNativeBasemap({
    super.key,
    required this.token,
    required this.dark,
    required this.latitude,
    required this.longitude,
    required this.zoom,
    this.rotation = 0,
    this.onLoaded,
  });

  final String token;
  final bool dark;
  final double latitude;
  final double longitude;
  final double zoom;
  final double rotation;
  final void Function(int milliseconds)? onLoaded;

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
