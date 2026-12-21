import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:app_nexus_service/core/theme/nexus_theme.dart';
import 'package:app_nexus_service/core/widgets/bento_card.dart';
import 'package:app_nexus_service/core/widgets/nexus_sheet_helpers.dart';

/// One-time customer login credentials issued on creation or password reset.
class IssuedPortalCredentials {
  const IssuedPortalCredentials({
    required this.customerCode,
    this.customerName,
    required this.username,
    required this.temporaryPassword,
    this.isReset = false,
  });

  final String customerCode;
  final String? customerName;
  final String username;
  final String temporaryPassword;
  final bool isReset;
}

/// Presents a one-time bottom sheet displaying newly issued or reset customer login credentials.
Future<void> showPortalCredentialsSheet(
  BuildContext context, {
  required IssuedPortalCredentials credentials,
  Color accentColor = NexusColors.retailAccent,
}) {
  final trimmedName = credentials.customerName?.trim();
  final subtitle = (trimmedName != null && trimmedName.isNotEmpty)
      ? '$trimmedName · ${credentials.customerCode}'
      : credentials.customerCode;

  return showNexusBottomSheet<void>(
    context,
    title: credentials.isReset
        ? 'Temporary Password Reset'
        : 'Customer Login Created',
    subtitle: subtitle,
    child: _PortalCredentialsBody(
      credentials: credentials,
      accentColor: accentColor,
    ),
    footer: _PortalCredentialsFooter(
      credentials: credentials,
      accentColor: accentColor,
    ),
  );
}

class _PortalCredentialsBody extends StatelessWidget {
  const _PortalCredentialsBody({
    required this.credentials,
    required this.accentColor,
  });

  final IssuedPortalCredentials credentials;
  final Color accentColor;

  Future<void> _copySingle(
    BuildContext context, {
    required String value,
    required String toastMessage,
  }) async {
    await Clipboard.setData(ClipboardData(text: value));
    HapticFeedback.selectionClick();
    if (!context.mounted) return;
    showNexusToast(context, toastMessage);
  }

  @override
  Widget build(BuildContext context) {
    final noticeText = credentials.isReset
        ? 'Share this temporary password with the customer now. It is shown only once and replaces any previous password immediately.'
        : 'Share these sign-in details with the customer now. This temporary password is shown only once and cannot be viewed again.';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        BentoCard(
          backgroundColor: NexusColors.warningBg,
          borderColor: NexusColors.warningText.withValues(alpha: 0.24),
          padding: const EdgeInsets.all(14),
          radius: 18,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 1),
                child: Icon(
                  CupertinoIcons.lock_shield_fill,
                  size: 18,
                  color: NexusColors.warningText,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  noticeText,
                  style: NexusTextStyles.caption(
                    color: NexusColors.warningText,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        BentoCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              _CredentialCopyRow(
                label: 'Username',
                value: credentials.username,
                tooltip: 'Copy username',
                accentColor: accentColor,
                onCopy: () => _copySingle(
                  context,
                  value: credentials.username,
                  toastMessage: 'Username copied.',
                ),
              ),
              const Divider(height: 1),
              _CredentialCopyRow(
                label: 'Temporary Password',
                value: credentials.temporaryPassword,
                tooltip: 'Copy temporary password',
                accentColor: accentColor,
                onCopy: () => _copySingle(
                  context,
                  value: credentials.temporaryPassword,
                  toastMessage: 'Temporary password copied.',
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(
            'The customer can sign in right away and set their own password from Account settings.',
            style: NexusTextStyles.caption(),
          ),
        ),
      ],
    );
  }
}

class _CredentialCopyRow extends StatelessWidget {
  const _CredentialCopyRow({
    required this.label,
    required this.value,
    required this.tooltip,
    required this.accentColor,
    required this.onCopy,
  });

  final String label;
  final String value;
  final String tooltip;
  final Color accentColor;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    final readableAccent = NexusColors.readableAccent(accentColor);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 13, 10, 13),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: NexusTextStyles.caption()),
                const SizedBox(height: 4),
                SelectableText(
                  value,
                  style: NexusTextStyles.monoCode(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: NexusColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Tooltip(
            message: tooltip,
            child: IconButton(
              onPressed: onCopy,
              icon: Icon(
                CupertinoIcons.doc_on_doc,
                size: 18,
                color: readableAccent,
              ),
              style: IconButton.styleFrom(
                backgroundColor: readableAccent.withValues(alpha: 0.10),
                minimumSize: const Size(40, 40),
                shape: const CircleBorder(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PortalCredentialsFooter extends StatelessWidget {
  const _PortalCredentialsFooter({
    required this.credentials,
    required this.accentColor,
  });

  final IssuedPortalCredentials credentials;
  final Color accentColor;

  Future<void> _copyAll(BuildContext context) async {
    final trimmedName = credentials.customerName?.trim();
    final customerLine = (trimmedName != null && trimmedName.isNotEmpty)
        ? 'Customer: $trimmedName (${credentials.customerCode})'
        : 'Customer: ${credentials.customerCode}';
    final combined = '$customerLine\n'
        'Username: ${credentials.username}\n'
        'Temporary Password: ${credentials.temporaryPassword}';
    await Clipboard.setData(ClipboardData(text: combined));
    HapticFeedback.lightImpact();
    if (!context.mounted) return;
    showNexusToast(context, 'Credentials copied.');
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        NexusSecondaryButton(
          label: 'Copy Credentials',
          icon: CupertinoIcons.doc_on_clipboard,
          foregroundColor: accentColor,
          onPressed: () => _copyAll(context),
        ),
        const SizedBox(height: 8),
        NexusPrimaryButton(
          label: 'Done',
          color: accentColor,
          onPressed: () => Navigator.of(context).maybePop(),
        ),
      ],
    );
  }
}
