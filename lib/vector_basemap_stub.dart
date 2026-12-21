import 'package:flutter/widgets.dart';

const bool vectorBasemapSupported = false;

class VectorBasemapController {
  void move(double latitude, double longitude, double flutterMapZoom) {}
}

class ExpressVectorBasemap extends StatelessWidget {
  const ExpressVectorBasemap({
    super.key,
    required this.controller,
    required this.token,
    required this.dark,
    required this.latitude,
    required this.longitude,
    required this.zoom,
    this.onLoaded,
  });

  final VectorBasemapController controller;
  final String token;
  final bool dark;
  final double latitude;
  final double longitude;
  final double zoom;
  final void Function(int milliseconds)? onLoaded;

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
