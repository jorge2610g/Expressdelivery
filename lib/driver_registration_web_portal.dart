import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'design/express_skeleton.dart';
import 'driver_notice_sheet.dart';
import 'driver_page_kit.dart';
import 'driver_photo_reupload_banner.dart';
import 'driver_registration_kit.dart';
import 'driver_setup.dart';
import 'phone_country_location.dart';
import 'phone_utils.dart';
import 'whatsapp_verification_gate.dart';
import 'services/express_service.dart';

/// Código telefónico por país de la zona. Null si el país no está soportado.
String? dialCodeForCountry(String? countryCode) {
  switch (countryCode?.trim().toUpperCase()) {
    case 'BO':
      return '+591';
    case 'CL':
      return '+56';
    case 'PA':
      return '+507';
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
  bool _closed = false;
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
      // Registro cerrado en su ciudad: a los conductores los registra el administrador.
      final closed = (nextStatus == 'not_started' || nextStatus == 'pending') &&
          !await ExpressService().canBecomeDriver();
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
        _closed = closed;
        _needsCorrection = needsCorrection;
        _error = null;
        if (_phone.text.trim().isEmpty) {
          if (phoneValue.startsWith('+591')) {
            _phone.text = phoneValue.substring(4);
          } else if (phoneValue.startsWith('+56')) {
            _phone.text = phoneValue.substring(3);
          } else if (phoneValue.startsWith('+507')) {
            _phone.text = phoneValue.substring(4);
          } else {
            _phone.text = phoneValue.replaceAll(RegExp(r'\D'), '');
          }
        }
        if (!_dialChosenByUser) {
          final savedDial = dialCodeForCountry(
              phoneValue.startsWith('+591') ? 'BO'
              : phoneValue.startsWith('+56') ? 'CL'
              : phoneValue.startsWith('+507') ? 'PA' : null);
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
      if (!closed &&
          (nextStatus == 'pending' || nextStatus == 'rejected') &&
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
    if (digits.length > dialDigits.length) {
      digits = expressStripDialDigits(dialDigits, digits);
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
    return DriverFormTheme(
      child: DriverPage(
        title: 'Registro de conductor',
        tabBar: false,
        actions: [
          DriverPageAction(Icons.logout_rounded, 'Cerrar sesión', _signOut),
        ],
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: _loading
                ? const ExpressSkeleton(ExpressSkeletonKind.form)
                : Builder(
                    builder: (context) => ListView(
                      padding: const EdgeInsets.fromLTRB(16, 20, 16, 36),
                      children: [
                        if (_approvalStatus != 'approved' && !_closed) ...[
                          const DriverStepTitle(
                            'Conduce con Express',
                            'Completa tus datos y sube los documentos que pide tu '
                                'ciudad. Te avisaremos por correo cuando se apruebe.',
                          ),
                          DriverSheetCard(children: [
                            DriverRow(
                              icon: Icons.account_circle_rounded,
                              title: 'Tu cuenta',
                              subtitle: email,
                            ),
                          ]),
                          const SizedBox(height: 16),
                        ],
                        if (_error != null)
                          _message(
                            icon: Icons.wifi_off_rounded,
                            tone: DriverTone.off,
                            title: 'No pudimos consultar tu registro',
                            text: _error!,
                            buttons: [
                              DriverSheetButton(
                                label: 'Reintentar',
                                icon: Icons.refresh_rounded,
                                onPressed: _refresh,
                              ),
                            ],
                          )
                        else
                          ..._status(context),
                      ],
                    ),
                  ),
          ),
        ),
      ),
    );
  }

  Widget _message({
    required IconData icon,
    required DriverTone tone,
    required String title,
    required String text,
    required List<Widget> buttons,
  }) =>
      DriverSheetCard(children: [
        Padding(
          padding: const EdgeInsets.all(20),
          child: Column(children: [
            DriverBadgeMessage(icon: icon, tone: tone, title: title, text: text),
            for (final button in buttons) ...[const SizedBox(height: 12), button],
          ]),
        ),
      ]);

  List<Widget> _status(BuildContext context) {
    if (_closed) {
      return [
        _message(
          icon: Icons.lock_outline_rounded,
          tone: DriverTone.off,
          title: 'El registro está cerrado en tu ciudad',
          text: 'Por ahora Express registra a los conductores directamente. '
              'Si ya te registraron, entra con ese mismo correo.',
          buttons: [
            DriverSheetButton(
              label: 'Entrar con otra cuenta',
              icon: Icons.logout_rounded,
              outlined: true,
              onPressed: _signOut,
            ),
          ],
        ),
      ];
    }
    final refresh = DriverSheetButton(
      label: 'Actualizar estado',
      icon: Icons.refresh_rounded,
      outlined: true,
      onPressed: _refresh,
    );
    const fixTitle = 'Falta corregir un documento o una foto';
    const fixText = 'Revisa el motivo y vuelve a subir solo lo que se te pide.';
    switch (_approvalStatus) {
      case 'approved':
        return [
          _message(
            icon: Icons.verified_rounded,
            tone: DriverTone.ok,
            title: '¡Bienvenido a Express!',
            text: 'Tus documentos fueron aprobados. Descarga la aplicación desde Play Store e inicia sesión con las credenciales que utilizaste para este registro.',
            buttons: [
              DriverSheetButton(
                label: 'Descargar app',
                icon: Icons.download_rounded,
                onPressed: _openOfficialApp,
              ),
              const DriverText(
                  'Si no recuerdas tu contraseña, puedes recuperarla desde el acceso de Express.'),
              DriverSheetButton(
                label: 'Recuperar contraseña',
                icon: Icons.lock_reset_rounded,
                outlined: true,
                onPressed: _signOut,
              ),
            ],
          ),
        ];
      case 'pending':
        return [
          _message(
            icon: _needsCorrection
                ? Icons.error_outline_rounded
                : Icons.hourglass_top_rounded,
            tone: _needsCorrection ? DriverTone.bad : DriverTone.blue,
            title: _needsCorrection ? fixTitle : 'Solicitud en revisión',
            text: _needsCorrection
                ? fixText
                : 'Te avisaremos por correo cuando el equipo termine la revisión.',
            buttons: [
              if (_needsCorrection)
                DriverSheetButton(
                  label: 'Corregir',
                  icon: Icons.edit_document,
                  onPressed: _openDocumentReview,
                ),
              DriverSheetButton(
                label: 'Ver estado de documentos',
                icon: Icons.description_outlined,
                outlined: _needsCorrection,
                onPressed: _openDocumentReview,
              ),
              refresh,
            ],
          ),
        ];
      case 'rejected':
        return [
          _message(
            icon: Icons.error_outline_rounded,
            tone: DriverTone.bad,
            title: fixTitle,
            text: fixText,
            buttons: [
              DriverSheetButton(
                // Con algo concreto rechazado se corrige solo eso; si no, se envía el registro otra vez.
                label: 'Corregir y reenviar',
                icon: Icons.edit_document,
                onPressed:
                    _needsCorrection ? _openDocumentReview : _openDriverSetup,
              ),
              refresh,
            ],
          ),
        ];
      default:
        final accent = Theme.of(context).colorScheme.primary;
        return [
          const DriverStepHeading('Tu teléfono',
              text: 'Lo necesitamos para contactarte durante el proceso.'),
          _dialFromSaved || _dialLocated
              ? InputDecorator(
                  decoration: driverFieldDecoration(context, 'Código')
                      .copyWith(prefixIcon: Icon(Icons.public_rounded, color: accent)),
                  child: Text(_dialCode),
                )
              : DropdownButtonFormField<String>(
                  initialValue: _dialCode,
                  decoration: driverFieldDecoration(context, 'País')
                      .copyWith(prefixIcon: Icon(Icons.public_rounded, color: accent)),
                  items: const [
                    DropdownMenuItem(value: '+56', child: Text('Chile (+56)')),
                    DropdownMenuItem(value: '+591', child: Text('Bolivia (+591)')),
                    DropdownMenuItem(value: '+507', child: Text('Panamá (+507)')),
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
          const SizedBox(height: 10),
          TextField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            decoration: driverFieldDecoration(context, 'Número de teléfono').copyWith(
              prefixText: '$_dialCode ',
              prefixIcon: Icon(Icons.phone_rounded, color: accent),
            ),
          ),
          const SizedBox(height: 18),
          DriverSheetButton(
            label: _savingPhone ? 'Guardando…' : 'Continuar al registro',
            onPressed: _savingPhone ? null : _savePhoneAndContinue,
          ),
        ];
    }
  }
}
