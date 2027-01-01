part of 'express_account_pages.dart';

// Perfil del conductor (docs/maquetas/flujo-conductor, pantalla 8).

/// Lo que se muestra al lado de cada opción. Si algo no carga, la fila sale sin
/// etiqueta: nunca bloquea el Perfil.
class _DriverProfileExtras {
  final List<Map<String, dynamic>> notices;
  final Map<String, dynamic> level;
  final Map<String, dynamic> subscription;
  final DriverWorkModes workModes;
  const _DriverProfileExtras({
    this.workModes = DriverWorkModes.off,
    this.notices = const [],
    this.level = const {},
    this.subscription = const {},
  });

  static Future<_DriverProfileExtras> load(ExpressService service) async {
    const none = <String, dynamic>{};
    final (notices, level, subscription, workModes) = await (
      service
          .driverExpirationNotices()
          .catchError((_) => <Map<String, dynamic>>[]),
      service.myDriverLevel().catchError((_) => none),
      service.driverSubscriptionState().catchError((_) => none),
      loadDriverWorkModes(service),
    ).wait;
    return _DriverProfileExtras(
        notices: notices,
        level: level,
        subscription: subscription,
        workModes: workModes ?? DriverWorkModes.off);
  }
}

/// Etiqueta de «Vehículo y documentos».
(String, DriverTone)? driverDocumentsChip({
  required String? approval,
  required bool needsCorrection,
  required List<Map<String, dynamic>> notices,
}) {
  if (needsCorrection || approval == 'rejected') {
    return ('Corregir', DriverTone.bad);
  }
  if (notices.any((n) => n['expired'] == true)) {
    return ('Vencido', DriverTone.bad);
  }
  if (approval == 'pending') return ('En revisión', DriverTone.wait);
  if (notices.isNotEmpty) return ('Por vencer', DriverTone.wait);
  return null;
}

class _DriverProfileBody extends StatelessWidget {
  final ExpressService service;
  final _ProfileBundle data;
  final Future<_DriverProfileExtras> extras;
  final Future<PackageInfo> packageInfo;
  final String name;
  final String email;
  final int trips;
  final String rating;
  final String memberYear;
  final int refresh;
  final VoidCallback onRefresh;
  final VoidCallback onPhoto;
  final VoidCallback onEdit;
  final VoidCallback onSafety;
  final VoidCallback onSwitchMode;
  final VoidCallback onExit;
  const _DriverProfileBody({
    required this.service,
    required this.data,
    required this.extras,
    required this.packageInfo,
    required this.name,
    required this.email,
    required this.trips,
    required this.rating,
    required this.memberYear,
    required this.refresh,
    required this.onRefresh,
    required this.onPhoto,
    required this.onEdit,
    required this.onSafety,
    required this.onSwitchMode,
    required this.onExit,
  });

  @override
  Widget build(BuildContext context) {
    final country =
        data.driverProfile?['country_code']?.toString().toUpperCase();
    final bolivia = country == 'BO';
    void open(Widget page, {bool refreshAfter = false}) =>
        Navigator.push(context, MaterialPageRoute(builder: (_) => page))
            .then((_) {
          if (refreshAfter) onRefresh();
        });
    Widget row(IconData icon, String title, VoidCallback onTap,
            {(String, DriverTone)? chip,
            bool danger = false,
            String? subtitle}) =>
        DriverRow(
          icon: icon,
          plain: true,
          title: title,
          subtitle: subtitle,
          chip: chip?.$1,
          chipTone: chip?.$2 ?? DriverTone.off,
          chevron: true,
          danger: danger,
          onTap: onTap,
        );
    final help = ExpressHelpPage(service: service, driver: true);

    return FutureBuilder<_DriverProfileExtras>(
      future: extras,
      builder: (context, snapshot) {
        final x = snapshot.data ?? const _DriverProfileExtras();
        final sub = x.subscription;
        final active = sub['usable'] == true;
        // Con las suscripciones apagadas en la ciudad no se nombran.
        final subscriptions = active ||
            (snapshot.hasData && sub['feature_enabled'] != false);
        final level = x.level['level'] != null && x.level['enabled'] != false
            ? (
                driverLevelLabel(x.level['level']?.toString()),
                DriverTone.blue
              )
            : null;
        return DriverPage(
          title: 'Perfil',
          actions: [
            DriverPageAction(
                Icons.help_outline_rounded, 'Ayuda', () => open(help)),
          ],
          onRefresh: () async => onRefresh(),
          children: [
            _DriverProfileHeader(
              photoPath: data.driverProfile?['profile_photo_path']?.toString(),
              avatarUrl: data.user?['avatar_url']?.toString(),
              name: name,
              email: email,
              onPhoto: onPhoto,
            ),
            DriverPhotoReuploadBanner(
              key: ValueKey('photo-requests-$refresh'),
              service: service,
            ),
            _ProfileChangeRequestsCard(
              key: ValueKey('profile-requests-$refresh'),
              service: service,
            ),
            Row(
              children: [
                for (final (value, label) in [
                  ('$trips', 'Viajes'),
                  (rating, 'Calificación'),
                  (memberYear, 'Miembro desde'),
                ])
                  Expanded(child: _ProfileStat(value: value, label: label)),
              ],
            ),
            const DriverHeading('Trabajo'),
            DriverSheetCard(children: [
              row(
                Icons.directions_car_rounded,
                'Vehículo y documentos',
                () => open(DriverVehicleDocumentsPage(service: service),
                    refreshAfter: true),
                chip: driverDocumentsChip(
                  approval: data.driverProfile?['approval_status']
                      ?.toString()
                      .trim()
                      .toLowerCase(),
                  needsCorrection: data.manualKyc['needs_correction'] == true,
                  notices: x.notices,
                ),
              ),
              row(
                Icons.fact_check_outlined,
                'Mis servicios autorizados',
                () =>
                    open(const DriverWorkPermissionsPage(), refreshAfter: true),
              ),
              row(Icons.military_tech_outlined, 'Mi nivel',
                  () => open(DriverLevelPage(service: service)),
                  chip: level),
              if (data.championshipAvailable)
                row(Icons.emoji_events_outlined, 'Campeonato Express',
                    () => open(const DriverChampionshipPage())),
              if (subscriptions)
                row(
                  Icons.workspace_premium_outlined,
                  bolivia ? 'Plan' : 'Suscripción',
                  () =>
                      open(const DriverSubscriptionPage(), refreshAfter: true),
                  chip: active
                      ? (bolivia ? 'Activo' : 'Activa', DriverTone.ok)
                      : null,
                ),
            ]),
            const DriverHeading('Dinero'),
            DriverSheetCard(children: [
              row(
                  Icons.payments_outlined,
                  'Métodos de cobro',
                  () => open(ExpressPaymentMethodsPage(
                      service: service, driver: true))),
              if (x.workModes.enabled)
                row(
                  Icons.swap_vert_rounded,
                  'Qué viajes recibo',
                  () => open(DriverWorkModesPage(service: service),
                      refreshAfter: true),
                  subtitle: x.workModes.label,
                ),
              row(Icons.account_balance_wallet_outlined, 'Mi billetera',
                  () => open(ExpressWalletPage(service: service, driver: true))),
              // El cobro con QR de pago solo existe en Bolivia.
              if (bolivia)
                row(Icons.qr_code_2_rounded, 'Mi QR de pago',
                    () => open(DriverPaymentQrPage(service: service))),
            ]),
            const DriverHeading('Cuenta'),
            DriverSheetCard(children: [
              row(Icons.person_outline_rounded, 'Editar perfil', onEdit),
              row(
                  Icons.history_rounded,
                  'Historial',
                  () =>
                      open(ExpressHistoryPage(service: service, driver: true))),
            ]),
            const DriverHeading('Soporte y seguridad'),
            DriverSheetCard(children: [
              row(Icons.help_outline_rounded, 'Ayuda', () => open(help)),
              row(Icons.shield_outlined, 'Contactos de confianza', onSafety),
              row(
                  Icons.privacy_tip_outlined,
                  'Privacidad y datos',
                  () => open(ExpressPrivacyDataPage(
                      service: service, driver: true))),
            ]),
            DriverSheetCard(children: [
              if (!kIsWeb || ExpressRuntimeChannel.webDriverModeAllowed)
                row(Icons.swap_horiz_rounded, 'Cambiar de modo', onSwitchMode),
              DriverRow(
                icon: Icons.logout_rounded,
                plain: true,
                title: 'Cerrar sesión',
                danger: true,
                onTap: () async {
                  final ok = await showDriverConfirm(
                    context,
                    icon: Icons.logout_rounded,
                    title: '¿Cerrar sesión?',
                    message: '',
                    okLabel: 'Cerrar sesión',
                    danger: true,
                  );
                  if (ok) onExit();
                },
              ),
            ]),
            FutureBuilder<PackageInfo>(
              future: packageInfo,
              builder: (context, snapshot) {
                final info = snapshot.data;
                // "Preview" solo en cuentas de prueba.
                final suffix =
                    ExpressRuntimeChannel.previewMode ? ' · Preview' : '';
                return DriverText(info == null
                    ? 'Versión…$suffix'
                    : 'Versión ${info.version} (${info.buildNumber})$suffix');
              },
            ),
          ],
        );
      },
    );
  }
}

class _DriverProfileHeader extends StatelessWidget {
  final String? photoPath;
  final String? avatarUrl;
  final String name;
  final String email;
  final VoidCallback onPhoto;
  const _DriverProfileHeader({
    required this.photoPath,
    required this.avatarUrl,
    required this.name,
    required this.email,
    required this.onPhoto,
  });

  @override
  Widget build(BuildContext context) => Column(
        children: [
          Semantics(
            button: true,
            label: 'Cambiar foto de perfil',
            child: GestureDetector(
              onTap: onPhoto,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  ExpressDriverPortrait(
                    approvedPath: photoPath,
                    fallbackUrl: avatarUrl,
                    radius: 48,
                  ),
                  Positioned(
                    right: -2,
                    bottom: -2,
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: PassengerPalette.blue,
                        shape: BoxShape.circle,
                        border: Border.all(
                          width: 3,
                          color: PassengerPalette.isDark(context)
                              ? const Color(0xFF0B0B0B)
                              : PassengerPalette.gray,
                        ),
                      ),
                      child: const Icon(Icons.photo_camera_rounded,
                          size: 18, color: Colors.white),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            name,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: PassengerPalette.text(context),
              fontSize: 22,
              fontWeight: FontWeight.w900,
            ),
          ),
          if (email.isNotEmpty)
            Text(
              email,
              textAlign: TextAlign.center,
              style: TextStyle(
                  color: PassengerPalette.muted(context), fontSize: 14),
            ),
          const WhatsAppStatusChip(passenger: true),
        ],
      );
}

/// Privacidad y datos del conductor. El borrado lo hace la misma página.
class _DriverPrivacyView extends StatelessWidget {
  final bool deleting;
  final VoidCallback onPolicy;
  final VoidCallback onDeletePage;
  final VoidCallback onDelete;
  const _DriverPrivacyView({
    required this.deleting,
    required this.onPolicy,
    required this.onDeletePage,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) => DriverPage(
        title: 'Privacidad y datos',
        tabBar: false,
        children: [
          const DriverHeading('Tus datos en Express'),
          const DriverText(
            'Express utiliza datos de cuenta, ubicación y servicio para '
            'operar viajes, seguridad, soporte, notificaciones y las '
            'funciones que solicitas.',
          ),
          DriverSheetButton(
              label: 'Ver política de privacidad',
              outlined: true,
              onPressed: onPolicy),
          const DriverHeading('Eliminación de cuenta'),
          const DriverText(
            'Puedes eliminar tu cuenta desde esta pantalla. También hay una '
            'página pública con las instrucciones.',
          ),
          DriverSheetButton(
              label: 'Ver página de eliminación',
              outlined: true,
              onPressed: onDeletePage),
          DriverSheetButton(
            label: deleting ? 'Eliminando…' : 'Eliminar mi cuenta',
            outlined: true,
            danger: true,
            onPressed: deleting ? null : onDelete,
          ),
          const DriverText(
              'Consultas de privacidad: soporte@expressviajes.online'),
        ],
      );
}

/// Pide escribir ELIMINAR. `true` solo si se confirmó.
class DriverDeleteAccountForm extends StatefulWidget {
  const DriverDeleteAccountForm({super.key});

  @override
  State<DriverDeleteAccountForm> createState() =>
      _DriverDeleteAccountFormState();
}

class _DriverDeleteAccountFormState extends State<DriverDeleteAccountForm> {
  final _word = TextEditingController();

  @override
  void dispose() {
    _word.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const DriverSheetTitle('Eliminar cuenta permanentemente'),
          const DriverBanner(
            tone: DriverTone.bad,
            icon: Icons.warning_amber_rounded,
            title: 'No se puede deshacer',
            text: 'Se elimina tu cuenta de Express y los datos asociados: '
                'perfil, direcciones guardadas, soporte, calificaciones y '
                'actividad.',
          ),
          const SizedBox(height: 12),
          DriverField(
            controller: _word,
            label: 'Escribe ELIMINAR para confirmar',
            capitalization: TextCapitalization.characters,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 14),
          DriverSheetButton(
            label: 'Eliminar definitivamente',
            danger: true,
            onPressed: _word.text.trim().toUpperCase() == 'ELIMINAR'
                ? () => Navigator.pop(context, true)
                : null,
          ),
          const SizedBox(height: 10),
          DriverSheetButton(
            label: 'Cancelar',
            outlined: true,
            onPressed: () => Navigator.pop(context, false),
          ),
        ],
      );
}

/// Ayuda del conductor: preguntas, soporte y textos legales.
class _DriverHelpView extends StatefulWidget {
  final List<Map<String, String>> questions;
  final VoidCallback onSupport;
  final List<(IconData, String, String)> legal;
  const _DriverHelpView({
    required this.questions,
    required this.onSupport,
    required this.legal,
  });

  @override
  State<_DriverHelpView> createState() => _DriverHelpViewState();
}

class _DriverHelpViewState extends State<_DriverHelpView> {
  int? _open;

  @override
  Widget build(BuildContext context) {
    final muted = PassengerPalette.muted(context);
    return DriverPage(
      title: 'Ayuda',
      tabBar: false,
      children: [
        const DriverHeading('Preguntas frecuentes'),
        DriverSheetCard(children: [
          for (var i = 0; i < widget.questions.length; i++)
            Semantics(
              button: true,
              expanded: _open == i,
              child: InkWell(
                onTap: () => setState(() => _open = _open == i ? null : i),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 60),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.questions[i]['q']!,
                              style: TextStyle(
                                color: PassengerPalette.text(context),
                                fontSize: 16,
                                height: 1.25,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            if (_open == i) ...[
                              const SizedBox(height: 6),
                              Text(widget.questions[i]['a']!,
                                  style: TextStyle(
                                      color: muted,
                                      fontSize: 14,
                                      height: 1.4)),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Icon(
                        _open == i
                            ? Icons.expand_less_rounded
                            : Icons.expand_more_rounded,
                        color: muted,
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ]),
        const DriverHeading('¿Necesitas más ayuda?'),
        DriverSheetButton(
            label: 'Contactar soporte', onPressed: widget.onSupport),
        const DriverHeading('Legal'),
        DriverSheetCard(children: [
          for (final (icon, title, body) in widget.legal)
            DriverRow(
              icon: icon,
              plain: true,
              title: title,
              chevron: true,
              onTap: () => showDriverSheet<void>(
                context,
                builder: (context) => [
                  DriverSheetTitle(title),
                  DriverText(body),
                  const SizedBox(height: 16),
                  DriverSheetButton(
                    label: 'Cerrar',
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
        ]),
      ],
    );
  }
}

/// Contactos de confianza del conductor.
class DriverTrustedContactsPage extends StatefulWidget {
  final ExpressService service;
  const DriverTrustedContactsPage({super.key, required this.service});

  @override
  State<DriverTrustedContactsPage> createState() =>
      _DriverTrustedContactsPageState();
}

class _DriverTrustedContactsPageState extends State<DriverTrustedContactsPage> {
  late Future<List<Map<String, dynamic>>> _contacts =
      widget.service.trustedContacts();

  void _reload() =>
      setState(() {
        _contacts = widget.service.trustedContacts();
      });

  Future<void> _add() async {
    // El contacto suele estar en el mismo país que el conductor.
    Map<String, dynamic>? me;
    try {
      me = await widget.service.myUser();
    } catch (_) {}
    final dial = await expressUserDialCode(
        Supabase.instance.client, me, const <Map<String, dynamic>>[]);
    if (!mounted) return;
    final saved = await showDriverSheet<bool>(
      context,
      builder: (_) => [
        DriverContactForm(
          dial: dial,
          onSave: (name, phone) =>
              widget.service.addTrustedContact(name: name, phone: phone),
        ),
      ],
    );
    if (saved == true && mounted) _reload();
  }

  @override
  Widget build(BuildContext context) =>
      FutureBuilder<List<Map<String, dynamic>>>(
        future: _contacts,
        builder: (context, snapshot) {
          final rows = snapshot.data;
          final failed = snapshot.hasError &&
              snapshot.connectionState == ConnectionState.done;
          return DriverPage(
            title: 'Contactos de confianza',
            tabBar: false,
            body: rows == null && !failed
                ? const ExpressSkeleton(ExpressSkeletonKind.list)
                : null,
            children: [
              if (failed)
                DriverBanner(
                  tone: DriverTone.bad,
                  icon: Icons.cloud_off_rounded,
                  title: 'No se pudieron cargar tus contactos',
                  text: 'Revisa tu conexión e inténtalo de nuevo.',
                  action: 'Reintentar',
                  onAction: _reload,
                )
              else if (rows != null) ...[
                if (rows.isEmpty)
                  const DriverBadgeMessage(
                    icon: Icons.shield_rounded,
                    title: 'Sin contactos todavía',
                    text: 'Todavía no tienes contactos guardados.',
                  )
                else
                  DriverSheetCard(children: [
                    for (final row in rows)
                      DriverRow(
                        icon: Icons.person_rounded,
                        title: row['name']?.toString() ?? '',
                        subtitle: row['phone']?.toString(),
                      ),
                  ]),
                DriverSheetButton(label: 'Agregar contacto', onPressed: _add),
              ],
            ],
          );
        },
      );
}

class DriverContactForm extends StatefulWidget {
  final String dial;
  final Future<void> Function(String name, String phone) onSave;
  const DriverContactForm({
    super.key,
    required this.dial,
    required this.onSave,
  });

  @override
  State<DriverContactForm> createState() => _DriverContactFormState();
}

class _DriverContactFormState extends State<DriverContactForm> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  bool _saving = false;
  bool _failed = false;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _failed = false;
    });
    try {
      await widget.onSave(_name.text.trim(),
          expressNormalizeWithDial(widget.dial, _phone.text));
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _failed = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ready =
        _name.text.trim().isNotEmpty && _phone.text.trim().isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const DriverSheetTitle('Contacto de confianza'),
        DriverField(
          key: const ValueKey('driver-contact-name'),
          controller: _name,
          label: 'Nombre',
          capitalization: TextCapitalization.words,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 12),
        DriverField(
          key: const ValueKey('driver-contact-phone'),
          controller: _phone,
          label: 'Teléfono (${widget.dial})',
          keyboardType: TextInputType.phone,
          onChanged: (_) => setState(() {}),
        ),
        if (_failed) ...[
          const SizedBox(height: 12),
          const DriverBanner(
            tone: DriverTone.bad,
            icon: Icons.error_outline_rounded,
            title: 'No se pudo guardar el contacto. Inténtalo de nuevo.',
          ),
        ],
        const SizedBox(height: 14),
        DriverSheetButton(
          label: _saving ? 'Guardando…' : 'Guardar',
          onPressed: _saving || !ready ? null : _save,
        ),
        const SizedBox(height: 10),
        DriverSheetButton(
          label: 'Cancelar',
          outlined: true,
          onPressed: _saving ? null : () => Navigator.pop(context, false),
        ),
      ],
    );
  }
}

/// Explica la foto antes de abrir la cámara. `true` = abrirla.
/// [problem]: por qué no sirvió la foto anterior.
List<Widget> _driverPhotoIntro(BuildContext context, [String? problem]) => [
      const DriverSheetTitle('Cambiar foto de perfil'),
      DriverBadgeMessage(
        icon: Icons.photo_camera_rounded,
        title: problem == null ? 'Toma tu foto ahora' : 'Necesitamos otra foto',
        text: problem ??
            'La revisamos y te avisamos. Mientras tanto se mantiene la '
                'actual.',
      ),
      const SizedBox(height: 6),
      const DriverSheetCard(children: [
        DriverRow(
            icon: Icons.checkroom_outlined,
            plain: true,
            title: 'Con polera o camisa'),
        DriverRow(
            icon: Icons.wb_sunny_outlined,
            plain: true,
            title: 'Busca buena luz'),
        DriverRow(
          icon: Icons.face_rounded,
          plain: true,
          title: 'Cara descubierta y de frente',
          subtitle: 'Sin audífonos, lentes, gorra, mascarilla ni objetos',
        ),
        DriverRow(
            icon: Icons.person_outline_rounded,
            plain: true,
            title: 'Solo tú en la foto'),
      ]),
      const SizedBox(height: 14),
      DriverSheetButton(
        label: 'Abrir cámara',
        onPressed: () => Navigator.pop(context, true),
      ),
      const SizedBox(height: 10),
      DriverSheetButton(
        label: 'Cancelar',
        outlined: true,
        onPressed: () => Navigator.pop(context, false),
      ),
    ];
