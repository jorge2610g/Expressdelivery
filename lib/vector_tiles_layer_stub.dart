import 'package:flutter/widgets.dart';

const bool expressNativeVectorSupported = false;

class ExpressNativeVectorTileLayer extends StatelessWidget {
  const ExpressNativeVectorTileLayer({
    super.key,
    required this.token,
    required this.dark,
    this.night = false,
    required this.fallback,
    this.onTileRequest,
    this.onTileSuccess,
    this.onTileFailure,
  });

  final String token;
  final bool dark;
  final bool night;
  final Widget fallback;
  final VoidCallback? onTileRequest;
  final VoidCallback? onTileSuccess;
  final VoidCallback? onTileFailure;

  @override
  Widget build(BuildContext context) => fallback;
}
