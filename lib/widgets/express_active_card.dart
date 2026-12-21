import 'package:flutter/material.dart';

import '../design/express_tokens.dart';

/// Tarjeta de servicio activo compartida (taxi, envíos y pedidos de restaurante).
class ExpressActiveCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final String? detail;
  final String? rating;
  final VoidCallback? onMap;

  /// Contenido opcional debajo de los datos (p. ej. etapas del pedido).
  final Widget? footer;
  final VoidCallback? onChat;
  final VoidCallback? onCall;
  final String? primaryLabel;
  final VoidCallback? onPrimary;
  final String? dangerLabel;
  final VoidCallback? onDanger;

  /// Oculta Chat/Llamar cuando no tienen acción (p. ej. seguimiento de pedido).
  final bool hideUnavailableActions;

  const ExpressActiveCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.onMap,
    this.footer,
    this.detail,
    this.rating,
    this.onChat,
    this.onCall,
    this.primaryLabel,
    this.onPrimary,
    this.dangerLabel,
    this.onDanger,
    this.hideUnavailableActions = false,
  });

  @override
  Widget build(BuildContext context) {
    final extra = <String>[
      if (rating != null && rating!.trim().isNotEmpty) '★ ' + rating!,
      if (detail != null && detail!.trim().isNotEmpty) detail!,
    ];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: ExpressColors.blue,
        borderRadius: BorderRadius.circular(ExpressRadii.tile),
      ),
      child: Column(
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 26,
                backgroundColor: Colors.white,
                child: Icon(icon, color: ExpressColors.blue),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: ExpressType.family,
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontFamily: ExpressType.family,
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    if (extra.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        extra.join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: ExpressType.family,
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                color: Colors.white,
                size: 28,
              ),
            ],
          ),
          if (footer != null) ...[const SizedBox(height: 14), footer!],
          if (!hideUnavailableActions ||
              onMap != null ||
              onChat != null ||
              onCall != null) ...[
            const SizedBox(height: 13),
            Row(
              children: [
                if (!hideUnavailableActions || onMap != null)
                  Expanded(
                    child: _ExpressActiveAction(
                      icon: Icons.navigation_rounded,
                      label: 'Waze',
                      onTap: onMap,
                    ),
                  ),
                if (!hideUnavailableActions || onChat != null) ...[
                  if (!hideUnavailableActions || onMap != null)
                    const SizedBox(width: 8),
                  Expanded(
                    child: _ExpressActiveAction(
                      icon: Icons.chat_bubble_outline_rounded,
                      label: 'Chat',
                      onTap: onChat,
                    ),
                  ),
                ],
                if (!hideUnavailableActions || onCall != null) ...[
                  if (!hideUnavailableActions ||
                      onMap != null ||
                      onChat != null)
                    const SizedBox(width: 8),
                  Expanded(
                    child: _ExpressActiveAction(
                      icon: Icons.phone_outlined,
                      label: 'Llamar',
                      onTap: onCall,
                    ),
                  ),
                ],
              ],
            ),
          ],
          if (primaryLabel != null || dangerLabel != null) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                if (primaryLabel != null)
                  Expanded(
                    child: FilledButton(
                      onPressed: onPrimary,
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: ExpressColors.blue,
                      ),
                      child: Text(primaryLabel!),
                    ),
                  ),
                if (primaryLabel != null && dangerLabel != null)
                  const SizedBox(width: 8),
                if (dangerLabel != null)
                  Expanded(
                    child: OutlinedButton(
                      onPressed: onDanger,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Colors.white),
                      ),
                      child: Text(dangerLabel!),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _ExpressActiveAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  const _ExpressActiveAction({
    required this.icon,
    required this.label,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        foregroundColor: Colors.white,
        side: const BorderSide(color: Colors.white),
        padding: const EdgeInsets.symmetric(vertical: 11),
      ),
      icon: Icon(icon, size: 18),
      label: Text(label),
    );
  }
}
