import 'package:flutter/widgets.dart';

const bool vectorBasemapSupported = false;

class VectorBasemapController {
  void move(double latitude, double longitude, double flutterMapZoom,
      {double rotation = 0}) {}
}

class ExpressVectorBasemap extends StatelessWidget {
  const ExpressVectorBasemap({
    super.key,
    required this.controller,
    required this.token,
    required this.dark,
    this.night = false,
    required this.latitude,
    required this.longitude,
    required this.zoom,
    this.rotation = 0,
    this.onLoaded,
    this.onFailed,
  });

  final VectorBasemapController controller;
  final String token;
  final bool dark;
  final bool night;
  final double latitude;
  final double longitude;
  final double zoom;
  final double rotation;
  final void Function(int milliseconds)? onLoaded;
  final VoidCallback? onFailed;

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
