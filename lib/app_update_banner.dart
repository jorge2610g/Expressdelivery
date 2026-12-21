import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'platform_reload.dart';

import 'design/express_tokens.dart';
class AppUpdateBanner extends StatefulWidget {
  final String currentPackageVersion;
  final String currentDisplayVersion;

  /// Commit con el que se compiló esta copia de la web ('' si no se conoce).
  /// El número de versión (1.6.9+175) no cambia entre publicaciones de la web;
  /// el commit sí, y es lo que permite avisar de cada versión nueva.
  final String currentCommit;

  const AppUpdateBanner({
    super.key,
    required this.currentPackageVersion,
    required this.currentDisplayVersion,
    this.currentCommit = '',
  });

  @override
  State<AppUpdateBanner> createState() => _AppUpdateBannerState();
}

class _AppUpdateBannerState extends State<AppUpdateBanner> {
  Timer? _timer;
  String? _availableDisplayVersion;
  String? _availablePackageVersion;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    if (kIsWeb) {
      _checkForUpdate();
      // Solo comprobamos en segundo plano de forma ocasional.
      // La aplicación nunca se recarga sola: el usuario decide al pulsar
      // "Actualizar".
      _timer = Timer.periodic(
        const Duration(minutes: 2),
        (_) => _checkForUpdate(),
      );
    }
  }

  Future<void> _checkForUpdate() async {
    if (!kIsWeb || _checking) return;
    _checking = true;

    try {
      final uri = Uri.base
          .resolve('version.json')
          .replace(
            queryParameters: {
              't': DateTime.now().millisecondsSinceEpoch.toString(),
            },
          );

      final response = await http.get(
        uri,
        headers: const {
          'Cache-Control': 'no-cache, no-store, must-revalidate',
          'Pragma': 'no-cache',
        },
      );

      if (response.statusCode != 200) return;

      final decoded = jsonDecode(response.body);
      if (decoded is! Map) return;

      final remote = Map<String, dynamic>.from(decoded);
      final packageVersion = remote['package']?.toString();
      final displayVersion = remote['display']?.toString();
      final remoteCommit = remote['commit']?.toString() ?? '';

      if (!mounted) return;

      final newPackage = packageVersion != null &&
          packageVersion.isNotEmpty &&
          packageVersion != widget.currentPackageVersion;
      final newCommit = remoteCommit.isNotEmpty &&
          widget.currentCommit.isNotEmpty &&
          remoteCommit != widget.currentCommit;

      if (newPackage || newCommit) {
        final shortCommit =
            remoteCommit.length > 8 ? remoteCommit.substring(0, 8) : remoteCommit;
        setState(() {
          // Token que fuerza a bajar la copia nueva al pulsar «Actualizar».
          _availablePackageVersion =
              newPackage ? packageVersion : shortCommit;
          final base = displayVersion?.isNotEmpty == true
              ? displayVersion!
              : (packageVersion ?? shortCommit);
          _availableDisplayVersion =
              shortCommit.isEmpty ? base : '$base · $shortCommit';
        });
      } else if (_availableDisplayVersion != null ||
          _availablePackageVersion != null) {
        setState(() {
          _availablePackageVersion = null;
          _availableDisplayVersion = null;
        });
      }
    } catch (_) {
      // Si no hay conexión o version.json aún no existe, se vuelve a intentar
      // automáticamente en el siguiente ciclo.
    } finally {
      _checking = false;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final available = _availableDisplayVersion;
    if (available == null) return const SizedBox.shrink();

    return Material(
      color: Colors.transparent,
      child: SafeArea(
        bottom: false,
        child: Align(
          alignment: Alignment.topRight,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 430),
            child: Container(
              margin: const EdgeInsets.fromLTRB(12, 10, 12, 0),
              padding: const EdgeInsets.fromLTRB(11, 9, 9, 9),
              decoration: BoxDecoration(
                color: ExpressOverlay.blueAF2,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: ExpressOverlay.blackA22),
                boxShadow: const [
                  BoxShadow(
                    color: ExpressOverlay.blackA1F,
                    blurRadius: 14,
                    offset: Offset(0, 5),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: ExpressOverlay.whiteA22,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: const Icon(
                      Icons.system_update_alt_rounded,
                      color: Colors.white,
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text(
                          'Actualización disponible',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          available,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: ExpressColors.tile,
                            fontSize: 9,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _availablePackageVersion == null
                        ? null
                        : () => reloadExpressApp(
                              _availablePackageVersion!,
                            ),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 34),
                      padding: const EdgeInsets.symmetric(horizontal: 11),
                      backgroundColor: Colors.white,
                      foregroundColor: ExpressColors.blue,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(9),
                      ),
                      textStyle: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    child: const Text('Actualizar'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }}
