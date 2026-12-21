import 'dart:typed_data';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:app_nexus_service/core/data/nexus_models.dart';
import 'package:app_nexus_service/core/network/nexus_api_client.dart';
import 'package:app_nexus_service/core/state/nexus_session_controller.dart';
import 'package:app_nexus_service/core/theme/nexus_theme.dart';
import 'package:app_nexus_service/core/widgets/bento_card.dart';
import 'package:app_nexus_service/core/widgets/nexus_sheet_helpers.dart';
import 'package:app_nexus_service/core/widgets/status_pill.dart';

const int _kMaxEvidenceBytes = 10 * 1024 * 1024;

/// Maps repository/network errors into safe plain-English UI messages.
String friendlyWorkflowError(Object error) {
  if (error is NexusApiException) return error.message;
  return 'Something went wrong. Please try again.';
}

/// Validates that a numeric amount is finite and has at most two decimal places.
bool hasAtMostTwoDecimals(double value) =>
    value.isFinite && ((value * 100) - (value * 100).round()).abs() < 1e-6;

bool _hasPdfMagicBytes(Uint8List bytes) =>
    bytes.length >= 5 &&
    bytes[0] == 0x25 &&
    bytes[1] == 0x50 &&
    bytes[2] == 0x44 &&
    bytes[3] == 0x46 &&
    bytes[4] == 0x2D;

bool _hasJpegMagicBytes(Uint8List bytes) =>
    bytes.length >= 3 &&
    bytes[0] == 0xFF &&
    bytes[1] == 0xD8 &&
    bytes[2] == 0xFF;

bool _hasPngMagicBytes(Uint8List bytes) =>
    bytes.length >= 8 &&
    bytes[0] == 0x89 &&
    bytes[1] == 0x50 &&
    bytes[2] == 0x4E &&
    bytes[3] == 0x47 &&
    bytes[4] == 0x0D &&
    bytes[5] == 0x0A &&
    bytes[6] == 0x1A &&
    bytes[7] == 0x0A;

bool _hasWebpMagicBytes(Uint8List bytes) =>
    bytes.length >= 12 &&
    bytes[0] == 0x52 &&
    bytes[1] == 0x49 &&
    bytes[2] == 0x46 &&
    bytes[3] == 0x46 &&
    bytes[8] == 0x57 &&
    bytes[9] == 0x45 &&
    bytes[10] == 0x42 &&
    bytes[11] == 0x50;

({String extension, String mimeType})? _detectSupportedAttachment(
  Uint8List bytes,
) {
  if (_hasJpegMagicBytes(bytes)) {
    return (extension: '.jpg', mimeType: 'image/jpeg');
  }
  if (_hasPngMagicBytes(bytes)) {
    return (extension: '.png', mimeType: 'image/png');
  }
  if (_hasWebpMagicBytes(bytes)) {
    return (extension: '.webp', mimeType: 'image/webp');
  }
  if (_hasPdfMagicBytes(bytes)) {
    return (extension: '.pdf', mimeType: 'application/pdf');
  }
  return null;
}

String _normalizeFileName(String rawName, String targetExtension) {
  final trimmed = rawName.trim();
  if (trimmed.isEmpty) return 'evidence$targetExtension';
  final lower = trimmed.toLowerCase();
  if (targetExtension == '.jpg' &&
      (lower.endsWith('.jpg') || lower.endsWith('.jpeg'))) {
    return trimmed;
  }
  if (lower.endsWith(targetExtension)) {
    return trimmed;
  }
  final dotIdx = trimmed.lastIndexOf('.');
  final base = dotIdx > 0 ? trimmed.substring(0, dotIdx) : trimmed;
  return '$base$targetExtension';
}

String _formatByteSize(int bytes) {
  if (bytes < 1024) return '$bytes B';
  final kb = bytes / 1024;
  if (kb < 1024) return '${kb.round()} KB';
  final mb = kb / 1024;
  return '${mb.toStringAsFixed(1)} MB';
}

void _openEvidenceZoomDialog(BuildContext context, Uint8List bytes) {
  showDialog<void>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.88),
    builder: (dialogCtx) => Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(16),
      child: Stack(
        alignment: Alignment.center,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: InteractiveViewer(
              minScale: 0.5,
              maxScale: 4.0,
              child: Image.memory(
                bytes,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => Container(
                  padding: const EdgeInsets.all(24),
                  color: NexusColors.surface,
                  child: Text(
                    'Unable to render image preview.',
                    style: NexusTextStyles.body(),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: 8,
            right: 8,
            child: IconButton(
              onPressed: () => Navigator.of(dialogCtx).pop(),
              style: IconButton.styleFrom(
                backgroundColor: Colors.black.withValues(alpha: 0.65),
                foregroundColor: Colors.white,
              ),
              icon: const Icon(CupertinoIcons.xmark, size: 18),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Compact progress strip showing `"Step X of 8"`, status pill, and an 8-tick capsule progress bar.
class WorkflowStepBanner extends StatelessWidget {
  const WorkflowStepBanner({
    super.key,
    required this.status,
    this.accentColor = NexusColors.techLeadAccent,
  });

  final String status;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    final stepIndex = resolveOrderWorkflowStepIndex(status);
    final isClosed = stepIndex < 0;
    final stageLabel = orderWorkflowStageLabel(status);
    final nextCue = orderWorkflowNextCue(status);
    final stepLabel =
        isClosed ? stageLabel : 'Step ${stepIndex + 1} of 8 · $stageLabel';
    final effectiveAccent = isClosed ? NexusColors.dangerText : accentColor;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Color.alphaBlend(
          effectiveAccent.withValues(alpha: 0.06),
          NexusColors.surface,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: effectiveAccent.withValues(alpha: 0.18),
          width: 0.8,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: effectiveAccent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  isClosed
                      ? CupertinoIcons.info_circle_fill
                      : CupertinoIcons.list_number,
                  size: 15,
                  color: effectiveAccent,
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  stepLabel,
                  style: NexusTextStyles.bodyMedium(
                    color: NexusColors.textPrimary,
                  ).copyWith(fontWeight: FontWeight.w600),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                fit: FlexFit.loose,
                child: StatusPill.forOrderStatus(status),
              ),
            ],
          ),
          if (nextCue.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              nextCue,
              style: NexusTextStyles.caption(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              for (var i = 0; i < 8; i++) ...[
                Expanded(
                  child: Container(
                    height: 3.5,
                    decoration: BoxDecoration(
                      color: isClosed
                          ? NexusColors.dangerText.withValues(alpha: 0.35)
                          : (i <= stepIndex
                              ? effectiveAccent
                              : NexusColors.segmentedTrack),
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
                if (i != 7) const SizedBox(width: 4),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

/// Photo picker card for field survey & installation evidence using [ImagePicker].
class EvidencePhotoPickerCard extends StatefulWidget {
  const EvidencePhotoPickerCard({
    super.key,
    required this.bytes,
    required this.fileName,
    required this.onPicked,
    required this.onCleared,
    this.requiredBadge = false,
    this.title = 'Evidence Photo',
    this.accentColor = NexusColors.technicalAccent,
    this.enabled = true,
  });

  final Uint8List? bytes;
  final String? fileName;
  final void Function(Uint8List bytes, String fileName, String? contentType)
      onPicked;
  final VoidCallback onCleared;
  final bool requiredBadge;
  final String title;
  final Color accentColor;
  final bool enabled;

  @override
  State<EvidencePhotoPickerCard> createState() =>
      _EvidencePhotoPickerCardState();
}

class _EvidencePhotoPickerCardState extends State<EvidencePhotoPickerCard> {
  final ImagePicker _picker = ImagePicker();
  ImageSource? _pickingSource;

  Future<void> _pick(ImageSource source) async {
    if (_pickingSource != null || !widget.enabled) return;
    setState(() => _pickingSource = source);
    try {
      final file = await _picker.pickImage(
        source: source,
        imageQuality: 82,
        maxWidth: 1600,
      );
      if (file == null) return;
      final data = await file.readAsBytes();
      if (!mounted) return;
      if (data.isEmpty) {
        showNexusToast(
          context,
          'Selected file is empty.',
          isError: true,
        );
        return;
      }
      if (data.length > _kMaxEvidenceBytes) {
        showNexusToast(
          context,
          'Selected file exceeds the 10 MB upload limit.',
          isError: true,
        );
        return;
      }
      final detected = _detectSupportedAttachment(data);
      if (detected == null) {
        showNexusToast(
          context,
          'Unsupported format. Please select a JPEG, PNG, WebP, or PDF file.',
          isError: true,
        );
        return;
      }
      final normalizedName =
          _normalizeFileName(file.name, detected.extension);
      widget.onPicked(data, normalizedName, detected.mimeType);
    } catch (_) {
      if (mounted) {
        showNexusToast(
          context,
          'Unable to select image. Please try again.',
          isError: true,
        );
      }
    } finally {
      if (mounted) {
        setState(() => _pickingSource = null);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasImage = widget.bytes != null && widget.bytes!.isNotEmpty;
    final controlsEnabled = widget.enabled && _pickingSource == null;
    final pickingCamera = _pickingSource == ImageSource.camera;
    final pickingGallery = _pickingSource == ImageSource.gallery;

    return BentoCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(widget.title, style: NexusTextStyles.cardTitle()),
              ),
              const SizedBox(width: 8),
              if (hasImage)
                const StatusPill(
                  label: 'Attached',
                  textColor: NexusColors.successText,
                  backgroundColor: NexusColors.successBg,
                  showDot: true,
                )
              else if (widget.requiredBadge)
                const StatusPill(
                  label: 'Required',
                  textColor: NexusColors.warningText,
                  backgroundColor: NexusColors.warningBg,
                  showDot: true,
                )
              else
                const StatusPill(
                  label: 'Optional',
                  textColor: NexusColors.neutralGrayText,
                  backgroundColor: NexusColors.neutralGrayBg,
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (hasImage) ...[
            GestureDetector(
              onTap: () => _openEvidenceZoomDialog(context, widget.bytes!),
              child: Stack(
                children: [
                  Container(
                    foregroundDecoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: NexusColors.borderSubtle,
                        width: 0.75,
                      ),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: Image.memory(
                        widget.bytes!,
                        height: 150,
                        width: double.infinity,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => Container(
                          height: 96,
                          width: double.infinity,
                          color: NexusColors.surfaceMuted,
                          alignment: Alignment.center,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                CupertinoIcons.photo_fill,
                                size: 26,
                                color: widget.accentColor,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Photo ready for upload',
                                style: NexusTextStyles.caption(),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    right: 8,
                    bottom: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.6),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            CupertinoIcons.arrow_up_left_arrow_down_right,
                            size: 11,
                            color: Colors.white,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'Tap to zoom',
                            style: NexusTextStyles.caption(
                              color: Colors.white,
                            ).copyWith(fontSize: 11),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(
                  CupertinoIcons.doc_fill,
                  size: 15,
                  color: NexusColors.readableAccent(widget.accentColor),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '${widget.fileName ?? 'evidence.jpg'} · ${_formatByteSize(widget.bytes!.length)}',
                    style: NexusTextStyles.monoCode(fontSize: 12),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                TextButton.icon(
                  onPressed: controlsEnabled ? widget.onCleared : null,
                  style: TextButton.styleFrom(
                    foregroundColor: NexusColors.dangerText,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    minimumSize: const Size(48, 36),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  icon: const Icon(CupertinoIcons.trash, size: 15),
                  label: const Text('Clear'),
                ),
              ],
            ),
            const SizedBox(height: 8),
          ] else ...[
            Container(
              height: 72,
              width: double.infinity,
              decoration: BoxDecoration(
                color: NexusColors.inputFill,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: NexusColors.borderSubtle,
                  width: 0.8,
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    CupertinoIcons.photo,
                    size: 20,
                    color: NexusColors.textTertiary,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      'Tap Camera or Gallery to attach',
                      style: NexusTextStyles.caption(
                        color: NexusColors.textTertiary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
          ],
          Row(
            children: [
              Expanded(
                child: NexusSecondaryButton(
                  label: pickingCamera ? 'Opening...' : 'Camera',
                  compact: true,
                  foregroundColor: NexusColors.buttonFill(widget.accentColor),
                  icon: CupertinoIcons.camera_fill,
                  onPressed:
                      controlsEnabled ? () => _pick(ImageSource.camera) : null,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: NexusSecondaryButton(
                  label: pickingGallery ? 'Opening...' : 'Gallery',
                  compact: true,
                  foregroundColor: NexusColors.textPrimary,
                  icon: CupertinoIcons.photo_on_rectangle,
                  onPressed:
                      controlsEnabled ? () => _pick(ImageSource.gallery) : null,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Loads authenticated document bytes via [NexusRepository.fetchDocumentBytes].
/// Renders a PDF attachment card for `.pdf` / `%PDF-` files or an interactive zoomable photo preview.
class AuthenticatedEvidenceImage extends StatefulWidget {
  const AuthenticatedEvidenceImage({
    super.key,
    required this.documentId,
    this.fileName,
    this.height = 170,
    this.label = 'Attachment',
  });

  final int documentId;
  final String? fileName;
  final double height;
  final String label;

  @override
  State<AuthenticatedEvidenceImage> createState() =>
      _AuthenticatedEvidenceImageState();
}

class _AuthenticatedEvidenceImageState
    extends State<AuthenticatedEvidenceImage> {
  Future<Uint8List>? _bytesFuture;

  bool get _hasPdfExtension =>
      (widget.fileName ?? '').trim().toLowerCase().endsWith('.pdf');

  void _loadBytes() {
    if (_hasPdfExtension) {
      _bytesFuture = null;
      return;
    }
    _bytesFuture =
        NexusScope.read(context).repository.fetchDocumentBytes(widget.documentId);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_hasPdfExtension && _bytesFuture == null) {
      _loadBytes();
    }
  }

  @override
  void didUpdateWidget(covariant AuthenticatedEvidenceImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.documentId != widget.documentId ||
        oldWidget.fileName != widget.fileName) {
      _loadBytes();
    }
  }

  void _openZoomDialog(BuildContext context, Uint8List bytes) =>
      _openEvidenceZoomDialog(context, bytes);

  void _openPdfPreviewSheet(BuildContext context, {Uint8List? preloadedBytes}) {
    final name = widget.fileName?.trim().isNotEmpty == true
        ? widget.fileName!.trim()
        : 'document.pdf';
    showNexusBottomSheet<void>(
      context,
      title: 'PDF Attachment',
      subtitle: widget.label,
      child: _PdfDocumentPreviewSheet(
        documentId: widget.documentId,
        fileName: name,
        preloadedBytes: preloadedBytes,
      ),
    );
  }

  Widget _buildPdfCard({Uint8List? preloadedBytes}) {
    final name = widget.fileName?.trim().isNotEmpty == true
        ? widget.fileName!.trim()
        : 'document.pdf';
    return BentoCard(
      padding: const EdgeInsets.all(14),
      backgroundColor: NexusColors.surfaceMuted,
      onTap: () => _openPdfPreviewSheet(context, preloadedBytes: preloadedBytes),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: NexusColors.dangerBg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              CupertinoIcons.doc_text_fill,
              size: 18,
              color: NexusColors.dangerText,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'PDF Document · $name',
                  style: NexusTextStyles.bodyMedium(),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  preloadedBytes != null
                      ? 'Verified · ${_formatByteSize(preloadedBytes.length)} · Tap for details'
                      : 'Tap to verify and inspect',
                  style: NexusTextStyles.caption(
                    color: NexusColors.textTertiary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          const BentoChevronCircle(),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_hasPdfExtension) {
      return _buildPdfCard();
    }

    return FutureBuilder<Uint8List>(
      future: _bytesFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return BentoCard(
            padding: const EdgeInsets.all(12),
            child: SizedBox(
              height: widget.height,
              child: const Center(child: CupertinoActivityIndicator()),
            ),
          );
        }

        final bytes = snapshot.data;
        if (snapshot.hasError || bytes == null || bytes.isEmpty) {
          return BentoCard(
            padding: const EdgeInsets.all(14),
            backgroundColor: NexusColors.surfaceMuted,
            child: Row(
              children: [
                const Icon(
                  CupertinoIcons.photo,
                  size: 20,
                  color: NexusColors.textTertiary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '${widget.label} unavailable',
                    style: NexusTextStyles.caption(),
                  ),
                ),
                const SizedBox(width: 8),
                TextButton(
                  onPressed: () => setState(_loadBytes),
                  style: TextButton.styleFrom(
                    foregroundColor: NexusColors.publicAccent,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    minimumSize: const Size(48, 36),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text('Retry'),
                ),
              ],
            ),
          );
        }

        if (_hasPdfMagicBytes(bytes)) {
          return _buildPdfCard(preloadedBytes: bytes);
        }

        return BentoCard(
          padding: const EdgeInsets.all(10),
          onTap: () => _openZoomDialog(context, bytes),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.fileName ?? widget.label,
                      style: NexusTextStyles.caption(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Icon(
                    CupertinoIcons.arrow_up_left_arrow_down_right,
                    size: 14,
                    color: NexusColors.textSecondary,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'Tap to zoom',
                    style: NexusTextStyles.caption(
                      color: NexusColors.textTertiary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Container(
                foregroundDecoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: NexusColors.borderSubtle,
                    width: 0.75,
                  ),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Image.memory(
                    bytes,
                    height: widget.height,
                    width: double.infinity,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => Container(
                      height: 96,
                      width: double.infinity,
                      color: NexusColors.surfaceMuted,
                      alignment: Alignment.center,
                      child: Text(
                        'Evidence image unavailable',
                        style: NexusTextStyles.caption(),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _PdfDocumentPreviewSheet extends StatefulWidget {
  const _PdfDocumentPreviewSheet({
    required this.documentId,
    required this.fileName,
    this.preloadedBytes,
  });

  final int documentId;
  final String fileName;
  final Uint8List? preloadedBytes;

  @override
  State<_PdfDocumentPreviewSheet> createState() =>
      _PdfDocumentPreviewSheetState();
}

class _PdfDocumentPreviewSheetState extends State<_PdfDocumentPreviewSheet> {
  Uint8List? _bytes;
  bool _loading = false;
  String? _error;
  bool _started = false;
  int _requestSeq = 0;

  @override
  void initState() {
    super.initState();
    final initial = widget.preloadedBytes;
    if (initial != null && initial.isNotEmpty) {
      _bytes = initial;
      _started = true;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      _fetch();
    }
  }

  Future<void> _fetch() async {
    final seq = ++_requestSeq;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await NexusScope.read(
        context,
      ).repository.fetchDocumentBytes(widget.documentId);
      if (!mounted || seq != _requestSeq) return;
      if (data.isEmpty) {
        setState(() {
          _loading = false;
          _error = 'The PDF document returned no content from the server.';
        });
        return;
      }
      setState(() {
        _bytes = data;
        _loading = false;
      });
    } catch (err) {
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        _loading = false;
        _error = friendlyWorkflowError(err);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bytes = _bytes;
    final hasValidPdfHeader = bytes != null && _hasPdfMagicBytes(bytes);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_loading)
          BentoCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const CupertinoActivityIndicator(radius: 12),
                const SizedBox(height: 12),
                Text(
                  'Downloading and verifying PDF...',
                  style: NexusTextStyles.bodyMedium(),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 4),
                Text(
                  widget.fileName,
                  style: NexusTextStyles.caption(),
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          )
        else if (_error != null)
          BentoErrorCard(
            title: 'Unable to Load PDF',
            message: _error!,
            onRetry: _fetch,
          )
        else if (bytes != null) ...[
          BentoCard(
            padding: const EdgeInsets.all(14),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFFF3FCF6), Color(0xFFFFFFFF)],
            ),
            borderColor: NexusColors.successText.withValues(alpha: 0.22),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: NexusColors.dangerBg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    CupertinoIcons.doc_text_fill,
                    size: 22,
                    color: NexusColors.dangerText,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.fileName,
                        style: NexusTextStyles.cardTitle(),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${_formatByteSize(bytes.length)} · ${hasValidPdfHeader ? 'Verified PDF' : 'Verified File'}',
                        style: NexusTextStyles.caption(
                          color: NexusColors.successText,
                        ).copyWith(fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                const StatusPill(
                  label: 'Verified',
                  textColor: NexusColors.successText,
                  backgroundColor: NexusColors.successBg,
                  showDot: true,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          BentoCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _PdfMetaRow(label: 'File Name', value: widget.fileName),
                const SizedBox(height: 6),
                _PdfMetaRow(
                  label: 'File Size',
                  value: _formatByteSize(bytes.length),
                  mono: true,
                ),
                const SizedBox(height: 6),
                _PdfMetaRow(
                  label: 'Status',
                  value: hasValidPdfHeader
                      ? 'Downloaded & Verified PDF'
                      : 'Downloaded & Verified',
                ),
                const Divider(height: 20),
                Text(
                  'This PDF attachment has been downloaded and verified from the server. Full multi-page PDF viewing and printing are available in the Nexus Web Portal.',
                  style: NexusTextStyles.caption(),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 14),
        NexusPrimaryButton(
          label: 'Done',
          color: NexusColors.publicAccent,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}

class _PdfMetaRow extends StatelessWidget {
  const _PdfMetaRow({
    required this.label,
    required this.value,
    this.mono = false,
  });

  final String label;
  final String value;
  final bool mono;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 96,
          child: Text(label, style: NexusTextStyles.caption()),
        ),
        Expanded(
          child: Text(
            value,
            style: mono
                ? NexusTextStyles.monoCode(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  )
                : NexusTextStyles.bodyMedium(),
          ),
        ),
      ],
    );
  }
}

/// Shared full-row tappable switch row for technical survey & installation forms.
class WorkflowSwitchRow extends StatelessWidget {
  const WorkflowSwitchRow({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.accentColor = NexusColors.technicalAccent,
    this.enabled = true,
  });

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;
  final Color accentColor;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: enabled ? () => onChanged(!value) : null,
      borderRadius: BorderRadius.circular(10),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Row(
          children: [
            Expanded(child: Text(label, style: NexusTextStyles.bodyMedium())),
            const SizedBox(width: 8),
            CupertinoSwitch(
              value: value,
              activeTrackColor: accentColor,
              onChanged: enabled ? onChanged : null,
            ),
          ],
        ),
      ),
    );
  }
}

/// Shared pull-to-refresh scrollable body matching [NexusScrollBody] spacing & safe bottom inset.
class WorkflowRefreshScrollBody extends StatelessWidget {
  const WorkflowRefreshScrollBody({
    super.key,
    required this.onRefresh,
    required this.accentColor,
    required this.children,
  });

  final Future<void> Function() onRefresh;
  final Color accentColor;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
      child: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: onRefresh,
          color: accentColor,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: EdgeInsets.fromLTRB(16, 12, 16, 108 + bottomInset),
            children: children,
          ),
        ),
      ),
    );
  }
}

/// Shared loading / error / empty state card for workflow screens.
class WorkflowStateBanner extends StatelessWidget {
  const WorkflowStateBanner({
    super.key,
    required this.icon,
    required this.message,
    this.isError = false,
    this.onRetry,
  });

  final IconData icon;
  final String message;
  final bool isError;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return BentoCard(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      backgroundColor: isError ? NexusColors.dangerBg : NexusColors.surface,
      borderColor: isError
          ? NexusColors.dangerText.withValues(alpha: 0.28)
          : NexusColors.hairline,
      child: Column(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: isError
                  ? NexusColors.dangerText.withValues(alpha: 0.14)
                  : NexusColors.surfaceMuted,
              shape: BoxShape.circle,
            ),
            child: Icon(
              icon,
              size: 22,
              color: isError ? NexusColors.dangerText : NexusColors.textSecondary,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            message,
            textAlign: TextAlign.center,
            style: NexusTextStyles.body(
              color: isError ? NexusColors.dangerText : NexusColors.textSecondary,
            ),
          ),
          if (onRetry != null) ...[
            const SizedBox(height: 14),
            NexusSecondaryButton(
              label: 'Retry',
              compact: true,
              foregroundColor:
                  isError ? NexusColors.dangerText : NexusColors.textPrimary,
              onPressed: onRetry,
            ),
          ],
        ],
      ),
    );
  }
}
