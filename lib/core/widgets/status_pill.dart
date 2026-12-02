import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:app_nexus_service/core/theme/nexus_theme.dart';
import 'package:app_nexus_service/core/widgets/nexus_sheet_helpers.dart';
import 'package:app_nexus_service/mock/nexus_mock_data.dart';

/// Capsule semantic status pill.
class StatusPill extends StatelessWidget {
  const StatusPill({
    super.key,
    required this.label,
    required this.textColor,
    required this.backgroundColor,
    this.showDot = false,
  });

  final String label;
  final Color textColor;
  final Color backgroundColor;
  final bool showDot;

  factory StatusPill.forStatus(String status) {
    final normalized = status.trim();
    return switch (normalized) {
      'Connected' ||
      'Active' ||
      'ACTIVE' ||
      'Paid' ||
      'Approved' ||
      'Collected' ||
      'Held' =>
        StatusPill(
          label: normalized,
          textColor: NexusColors.successText,
          backgroundColor: NexusColors.successBg,
          showDot: true,
        ),
      'Pending' ||
      'Unpaid' ||
      'Uncollected' ||
      'Low Stock' =>
        StatusPill(
          label: normalized,
          textColor: NexusColors.warningText,
          backgroundColor: NexusColors.warningBg,
          showDot: true,
        ),
      'Feasible' ||
      'PartiallyPaid' ||
      'PartiallyCollected' ||
      'RefundPending' =>
        StatusPill(
          label: normalized == 'PartiallyPaid'
              ? 'Partially Paid'
              : normalized == 'PartiallyCollected'
                  ? 'Partially Collected'
                  : normalized == 'RefundPending'
                      ? 'Refund Pending'
                      : normalized,
          textColor: NexusColors.infoText,
          backgroundColor: NexusColors.infoBg,
          showDot: true,
        ),
      'NotFeasible' ||
      'SUSPENDED' ||
      'Suspended' ||
      'Deactivated' ||
      'PermanentlyInactive' ||
      'Cancelled' ||
      'Rejected' =>
        StatusPill(
          label: normalized == 'NotFeasible'
              ? 'Not Feasible'
              : normalized == 'PermanentlyInactive'
                  ? 'Perm. Inactive'
                  : normalized,
          textColor: NexusColors.dangerText,
          backgroundColor: NexusColors.dangerBg,
          showDot: true,
        ),
      'TemporarilyInactive' ||
      'RolledOver' ||
      'Waived' ||
      'Refunded' ||
      'Closed' =>
        StatusPill(
          label: normalized == 'TemporarilyInactive'
              ? 'Temp. Inactive'
              : normalized == 'RolledOver'
                  ? 'Rolled Over'
                  : normalized,
          textColor: NexusColors.neutralPurpleText,
          backgroundColor: NexusColors.neutralPurpleBg,
        ),
      _ => StatusPill(
          label: normalized,
          textColor: NexusColors.neutralGrayText,
          backgroundColor: NexusColors.neutralGrayBg,
        ),
    };
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showDot) ...[
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: textColor,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: NexusTextStyles.caption(color: textColor).copyWith(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Service category badge for Broadband (B), Dial-Up (D), and Landline (T).
class ServiceTypeBadge extends StatelessWidget {
  const ServiceTypeBadge({super.key, required this.type});

  final ServiceType type;

  @override
  Widget build(BuildContext context) {
    final (fg, bg) = switch (type) {
      ServiceType.broadband => (NexusColors.broadbandText, NexusColors.broadbandBg),
      ServiceType.dialUp => (NexusColors.dialUpText, NexusColors.dialUpBg),
      ServiceType.landline => (NexusColors.landlineText, NexusColors.landlineBg),
    };
    return StatusPill(
      label: '${type.label} (${type.code})',
      textColor: fg,
      backgroundColor: bg,
    );
  }
}

/// Monospace copyable ID chip for Order IDs, formatted Account IDs, and Customer Codes.
class CopyableCodeBadge extends StatelessWidget {
  const CopyableCodeBadge({
    super.key,
    required this.rawCode,
    this.displayCode,
    this.label,
  });

  final String rawCode;
  final String? displayCode;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final shown = displayCode ?? rawCode;
    return InkWell(
      onTap: () {
        Clipboard.setData(ClipboardData(text: rawCode));
        showNexusToast(context, 'Copied $rawCode');
      },
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: NexusColors.surfaceMuted,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: NexusColors.hairline),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (label != null) ...[
              Text(
                '$label ',
                style: NexusTextStyles.caption(color: NexusColors.textTertiary),
              ),
            ],
            Flexible(
              child: Text(
                shown,
                overflow: TextOverflow.ellipsis,
                style: NexusTextStyles.monoCode(fontSize: 12.5),
              ),
            ),
            const SizedBox(width: 6),
            const Icon(
              CupertinoIcons.doc_on_doc,
              size: 13,
              color: NexusColors.textSecondary,
            ),
          ],
        ),
      ),
    );
  }
}
