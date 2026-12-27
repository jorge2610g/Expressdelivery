import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'design/express_skeleton.dart';
import 'driver_photo_reupload_banner.dart';
import 'driver_setup.dart';
import 'phone_country_location.dart';
import 'whatsapp_verification_gate.dart';
import 'services/express_service.dart';

/// Código telefónico por país de la zona. Null si el país no está soportado.
String? dialCodeForCountry(String? countryCode) {
  switch (countryCode?.trim().toUpperCase()) {
    case 'BO':
      return '+591';
    case 'CL':
      return '+56';
    default:
      return null;
  }
}

const _officialAndroidAppUrl =
    'https://play.google.com/store/apps/details?id=com.express.usuario1';

class ExpressDriverRegistrationWebPortal extends StatefulWidget {
  const ExpressDriverRegistrationWebPortal({super.key});

  @override
  State<ExpressDriverRegistrationWebPortal> createState() =>
      _ExpressDriverRegistrationWebPortalState();
}

class _ExpressDriverRegistrationWebPortalState
    extends State<ExpressDriverRegistrationWebPortal> {
  final _phone = TextEditingController();
  Timer? _refreshTimer;
  bool _loading = true;
  bool _savingPhone = false;
  String? _error;
  String _approvalStatus = 'not_started';
  bool _needsCorrection = false;
  bool _reviewOpenedForSession = false;
  bool _openingDocumentReview = false;
  String _dialCode = '+56';
  // El código lo elige el usuario o sale de su país guardado. Nunca se reinicia
  // en cada actualización automática.
  bool _dialChosenByUser = false;
  bool _dialFromSaved = false;
  // País detectado por la ubicación: se muestra fijo, sin lista de países.
  bool _dialLocated = false;

  SupabaseClient get _supabase => Supabase.instance.client;

  @override
  void initState() {
    super.initState();
    _refresh();
    unawaited(_detectDialFromLocation());
    _refreshTimer = Timer.periodic(
      const Duration(seconds: 5),
      (_) => _refresh(),
    );
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _phone.dispose();
    super.dispose();
  }

  Map<String, dynamic> _map(dynamic value) =>
      value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};

  Future<void> _refresh() async {
    try {
      final state = _map(await _supabase.rpc('my_driver_onboarding_state'));
      final profile = _map(state['profile']);
      final nextStatus =
          profile['approval_status']?.toString().trim().toLowerCase() ??
              'not_started';
      final documents = state['documents'];
      // La foto de perfil o del vehículo pedida otra vez no está en los documentos.
      final photos = await fetchDriverPhotoRequests();
      final needsCorrection = photos.isNotEmpty ||
          (documents is List && documents.any((item) {
            if (item is! Map) return false;
            if (item['status']?.toString().toLowerCase() == 'rejected') {
              return true;
            }
            final parts = item['review_parts'];
            return parts is Map &&
                parts.values.any((part) =>
                    part is Map &&
                    part['status']?.toString().toLowerCase() == 'rejected');
          }));
      final currentUser = _supabase.auth.currentUser;
      final publicUser = await _supabase
          .from('users')
          .select('full_name,phone')
          .eq('id', currentUser!.id)
          .maybeSingle();
      final phoneValue = publicUser?['phone']?.toString().trim() ?? '';
      if (!mounted) return;
      setState(() {
        _approvalStatus = nextStatus;
        _needsCorrection = needsCorrection;
        _error = null;
        if (_phone.text.trim().isEmpty) {
          if (phoneValue.startsWith('+591')) {
            _phone.text = phoneValue.substring(4);
          } else if (phoneValue.startsWith('+56')) {
            _phone.text = phoneValue.substring(3);
          } else {
            _phone.text = phoneValue.replaceAll(RegExp(r'\D'), '');
          }
        }
        if (!_dialChosenByUser) {
          final savedDial = dialCodeForCountry(
              phoneValue.startsWith('+591') ? 'BO'
              : phoneValue.startsWith('+56') ? 'CL' : null);
          if (savedDial != null) {
            _dialCode = savedDial;
            _dialFromSaved = true;
          } else if (!_dialFromSaved) {
            final countryDial = dialCodeForCountry(
                profile['country_code']?.toString());
            if (countryDial != null) _dialCode = countryDial;
          }
        }
      });
      if ((nextStatus == 'pending' || nextStatus == 'rejected') &&
          !_reviewOpenedForSession) {
        _reviewOpenedForSession = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _openDocumentReview();
        });
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => _error =
          'No pudimos consultar el estado del registro. Revisa tu conexión e inténtalo de nuevo.');
      debugPrint('Driver web registration state failed: $error');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _detectDialFromLocation() async {
    try {
      // El servidor resuelve el país con las zonas; no se envían coordenadas a terceros.
      final code = await expressLocatedPhoneCountry(_supabase);
      if (!mounted || _dialChosenByUser || _dialFromSaved) return;
      final dial = dialCodeForCountry(code);
      if (dial != null) {
        setState(() {
          _dialCode = dial;
          _dialLocated = true;
        });
      }
    } catch (_) {
      // Sin ubicación se mantiene el país por defecto; el usuario lo puede elegir.
    }
  }

  Future<void> _savePhoneAndContinue() async {
    var digits = _phone.text.replaceAll(RegExp(r'\D'), '');
    final dialDigits = _dialCode.replaceAll(RegExp(r'\D'), '');
    if (digits.startsWith(dialDigits) && digits.length > dialDigits.length) {
      digits = digits.substring(dialDigits.length);
    }
    if (digits.length < 7 || digits.length > 15) {
      _showMessage('Ingresa un teléfono válido con código de país.');
      return;
    }
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return;
    setState(() => _savingPhone = true);
    try {
      // Si ya hay un número guardado y es otro, se verifica por WhatsApp antes
      // de cambiarlo (el servidor no permite el cambio directo).
      final saved = await _supabase
          .from('users')
          .select('phone')
          .eq('id', userId)
          .maybeSingle();
      final savedDigits =
          (saved?['phone']?.toString() ?? '').replaceAll(RegExp(r'\D'), '');
      final nextDigits = '$_dialCode$digits'.replaceAll(RegExp(r'\D'), '');
      if (savedDigits.isNotEmpty && savedDigits != nextDigits) {
        if (!mounted) return;
        final changed = await changePhoneWithWhatsApp(
          context,
          '$_dialCode$digits',
          currentPhone: saved?['phone']?.toString() ?? '',
        );
        if (!changed) return;
      }
      // El mismo número (o el que ya guardó la verificación) no se vuelve a escribir.
      if (savedDigits.isEmpty) {
        final row = await _supabase
            .from('users')
            .update({
              'phone': '$_dialCode$digits',
              'updated_at': DateTime.now().toUtc().toIso8601String(),
            })
            .eq('id', userId)
            .select('id')
            .maybeSingle();
        if (row == null) {
          throw StateError('No se pudo guardar el teléfono de la cuenta.');
        }
      }
      await _openDriverSetup();
    } catch (error) {
      _showMessage(
        'No se pudo guardar el teléfono. Revisa los datos e inténtalo de nuevo.',
      );
      debugPrint('Driver web registration phone save failed: $error');
    } finally {
      if (mounted) setState(() => _savingPhone = false);
    }
  }

  Future<void> _openDriverSetup() async {
    final result = await Navigator.of(context).push<dynamic>(
      MaterialPageRoute(
        builder: (_) => DriverSetupPage(
          service: ExpressService(),
          webRegistrationMode: true,
        ),
      ),
    );
    if (result != null) {
      // Al abrir la aplicación entra directo al modo conductor.
      try {
        await ExpressService().setActiveMode('driver');
      } catch (_) {
        // Se puede cambiar de modo después; la solicitud ya quedó enviada.
      }
    }
    await _refresh();
    if (!mounted ||
        result == null ||
        _approvalStatus == 'approved') {
      return;
    }
    await _openDocumentReview();
  }

  Future<void> _openDocumentReview() async {
    if (_openingDocumentReview) return;
    _reviewOpenedForSession = true;
    _openingDocumentReview = true;
    try {
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => DriverVehicleDocumentsPage(
            service: ExpressService(),
            webReviewMode: true,
          ),
        ),
      );
      await _refresh();
    } finally {
      _openingDocumentReview = false;
    }
  }

  Future<void> _openOfficialApp() async {
    final opened = await launchUrl(
      Uri.parse(_officialAndroidAppUrl),
      mode: LaunchMode.platformDefault,
    );
    if (!opened) _showMessage('No se pudo abrir la página de Express en Play.');
  }

  Future<void> _signOut() async {
    await _supabase.auth.signOut();
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final email = _supabase.auth.currentUser?.email ?? '';
    return Scaffold(
      appBar: AppBar(
        title: const Text('Registro de conductor'),
        actions: [
          IconButton(
            tooltip: 'Cerrar sesión',
            onPressed: _signOut,
            icon: const Icon(Icons.logout_rounded),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: _loading
              ? const ExpressSkeleton(ExpressSkeletonKind.form)
              : ListView(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 36),
                  children: [
                    if (_approvalStatus != 'approved') ...[
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(
                                Icons.local_taxi_rounded,
                                color: Color(0xFF0B57D0),
                                size: 38,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                'Conduce con Express',
                                style: Theme.of(context)
                                    .textTheme
                                    .headlineSmall
                                    ?.copyWith(fontWeight: FontWeight.w900),
                              ),
                              const SizedBox(height: 8),
                              Text('Cuenta: $email'),
                              const SizedBox(height: 12),
                              const Text(
                                'Completa tu información y carga los documentos solicitados para tu zona. El equipo revisará tu solicitud y recibirás un correo cuando se apruebe.',
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                    if (_error != null)
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(18),
                          child: Column(
                            children: [
                              Text(_error!, textAlign: TextAlign.center),
                              const SizedBox(height: 10),
                              OutlinedButton.icon(
                                onPressed: _refresh,
                                icon: const Icon(Icons.refresh_rounded),
                                label: const Text('Reintentar'),
                              ),
                            ],
                          ),
                        ),
                      )
                    else
                      _statusCard(context),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _statusCard(BuildContext context) {
    switch (_approvalStatus) {
      case 'approved':
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.verified_rounded,
                    color: Color(0xFF16803C), size: 38),
                const SizedBox(height: 10),
                Text(
                  '¡Bienvenido a Express!',
                  style: Theme.of(context)
                      .textTheme
                      .titleLarge
                      ?.copyWith(fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Tus documentos fueron aprobados. Descarga la aplicación desde Play Store e inicia sesión con las credenciales que utilizaste para este registro.',
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: _openOfficialApp,
                  icon: const Icon(Icons.download_rounded),
                  label: const Text('Descargar app'),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Si no recuerdas tu contraseña, puedes recuperarla desde el acceso de Express.',
                ),
                TextButton.icon(
                  onPressed: _signOut,
                  icon: const Icon(Icons.lock_reset_rounded),
                  label: const Text('Recuperar contraseña'),
                ),
              ],
            ),
          ),
        );
      case 'pending':
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.hourglass_top_rounded,
                    color: Color(0xFF0B57D0), size: 38),
                const SizedBox(height: 10),
                Text(
                  _needsCorrection
                      ? 'Falta corregir un documento o una foto'
                      : 'Solicitud en revisión',
                  style: Theme.of(context)
                      .textTheme
                      .titleLarge
                      ?.copyWith(fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 8),
                Text(
                  _needsCorrection
                      ? 'Revisa el motivo y vuelve a subir solo lo que se te pide.'
                      : 'Te avisaremos por correo cuando el equipo termine la revisión.',
                ),
                if (_needsCorrection) ...[
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: _openDocumentReview,
                    icon: const Icon(Icons.edit_document),
                    label: const Text('Corregir'),
                  ),
                ],
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _openDocumentReview,
                  icon: const Icon(Icons.description_outlined),
                  label: const Text('Ver estado de documentos'),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _refresh,
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Actualizar estado'),
                ),
              ],
            ),
          ),
        );
      case 'rejected':
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.error_outline_rounded,
                    color: Color(0xFFB3261E), size: 38),
                const SizedBox(height: 10),
                Text(
                  'Falta corregir un documento o una foto',
                  style: Theme.of(context)
                      .textTheme
                      .titleLarge
                      ?.copyWith(fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Revisa el motivo y vuelve a subir solo lo que se te pide.',
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  // Con algo concreto rechazado se corrige solo eso; si no, se envía el registro otra vez.
                  onPressed:
                      _needsCorrection ? _openDocumentReview : _openDriverSetup,
                  icon: const Icon(Icons.edit_document),
                  label: const Text('Corregir y reenviar'),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _refresh,
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Actualizar estado'),
                ),
              ],
            ),
          ),
        );
      default:
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Antes de continuar',
                  style: Theme.of(context)
                      .textTheme
                      .titleLarge
                      ?.copyWith(fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Necesitamos un número de teléfono para contactarte durante el proceso.',
                ),
                const SizedBox(height: 14),
                _dialFromSaved || _dialLocated
                    ? InputDecorator(
                        decoration: const InputDecoration(labelText: 'Código'),
                        child: Text(_dialCode),
                      )
                    : DropdownButtonFormField<String>(
                  initialValue: _dialCode,
                  decoration: const InputDecoration(labelText: 'País'),
                  items: const [
                    DropdownMenuItem(value: '+56', child: Text('Chile (+56)')),
                    DropdownMenuItem(
                        value: '+591', child: Text('Bolivia (+591)')),
                  ],
                  onChanged: _savingPhone
                      ? null
                      : (value) {
                          if (value != null) {
                            setState(() {
                              _dialCode = value;
                              _dialChosenByUser = true;
                            });
                          }
                        },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  decoration: InputDecoration(
                    labelText: 'Número de teléfono',
                    prefixText: '$_dialCode ',
                    prefixIcon: const Icon(Icons.phone_outlined),
                  ),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _savingPhone ? null : _savePhoneAndContinue,
                    child: _savingPhone
                        ? const SizedBox.square(
                            dimension: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Continuar al registro'),
                  ),
                ),
              ],
            ),
          ),
        );
    }
  }
}
