import 'package:flutter/material.dart';

import 'document_review_service.dart';

/// Aviso neutral en el perfil del conductor mientras un revisor mira sus documentos.
/// Solo aparece con la revisión encendida para su cuenta y un caso pendiente.
/// Además pide leer en segundo plano los documentos que hayan quedado pendientes.
class DocumentReviewBanner extends StatefulWidget {
  const DocumentReviewBanner({super.key, this.statusLoader, this.onKick});

  final Future<DocumentReviewStatus> Function()? statusLoader;
  final void Function()? onKick;

  @override
  State<DocumentReviewBanner> createState() => _DocumentReviewBannerState();
}

class _DocumentReviewBannerState extends State<DocumentReviewBanner> {
  DocumentReviewStatus _status = const DocumentReviewStatus();

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    final status = await (widget.statusLoader ?? loadDocumentReviewStatus)();
    if (!mounted) return;
    setState(() => _status = status);
    if (status.enabled) (widget.onKick ?? kickDocumentReview)();
  }

  @override
  Widget build(BuildContext context) {
    if (!_status.underReview) return const SizedBox.shrink();
    return Card(
      key: const Key('document-review-banner'),
      margin: const EdgeInsets.only(bottom: 14),
      child: const Padding(
        padding: EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.fact_check_outlined),
            SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    documentReviewPendingTitle,
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  SizedBox(height: 4),
                  Text(documentReviewPendingText),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
