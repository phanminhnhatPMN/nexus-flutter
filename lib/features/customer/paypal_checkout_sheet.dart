import 'dart:async';
import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:app_nexus_service/core/data/nexus_models.dart';
import 'package:app_nexus_service/core/theme/nexus_theme.dart';
import 'package:app_nexus_service/core/widgets/bento_card.dart';
import 'package:app_nexus_service/core/widgets/nexus_sheet_helpers.dart';
import 'package:app_nexus_service/core/widgets/status_pill.dart';

enum PayPalCallbackStatus { ignore, approved, cancelled }

PayPalCallbackStatus parsePayPalCallbackUri(
  Uri uri, {
  required Uri origin,
  required PayPalOrderModel order,
}) {
  if (uri.scheme != 'http' ||
      uri.userInfo.isNotEmpty ||
      uri.host != '127.0.0.1' ||
      uri.origin != origin.origin ||
      uri.path != '/customer/billing' ||
      uri.hasFragment ||
      uri.queryParametersAll.values.any((v) => v.length != 1)) {
    return PayPalCallbackStatus.ignore;
  }
  final params = uri.queryParameters;
  if (params['paypalAccount'] != order.accountId ||
      (params.containsKey('token') && params['token'] != order.payPalOrderId) ||
      (params.containsKey('paypalInvoice') &&
          params['paypalInvoice'] != order.invoiceId.toString())) {
    return PayPalCallbackStatus.ignore;
  }
  if (params['paypalCancelled'] == '1') return PayPalCallbackStatus.cancelled;
  if (params.containsKey('paypalCancelled') ||
      params['token'] != order.payPalOrderId ||
      !params.containsKey('paypalInvoice')) {
    return PayPalCallbackStatus.ignore;
  }
  return PayPalCallbackStatus.approved;
}

bool validPayPalOrder(PayPalOrderModel order, BillingAccountModel bill) {
  final url = Uri.tryParse(order.approveUrl);
  return url != null &&
      url.scheme == 'https' &&
      url.port == 443 &&
      url.userInfo.isEmpty &&
      (url.host == 'sandbox.paypal.com' ||
          url.host.endsWith('.sandbox.paypal.com')) &&
      url.queryParametersAll['token']?.length == 1 &&
      url.queryParameters['token'] == order.payPalOrderId &&
      RegExp(r'^[A-Za-z0-9-]{9,57}$').hasMatch(order.payPalOrderId) &&
      order.accountId == bill.accountId &&
      order.invoiceId == bill.latestInvoiceId &&
      order.currency == 'USD' &&
      order.amount == roundUsd(bill.currentDue) &&
      order.amount > 0;
}

typedef PayPalCheckoutLauncher = Future<PayPalCallbackStatus> Function(
  BuildContext context,
  PayPalOrderModel order,
);

@visibleForTesting
PayPalCheckoutLauncher? debugPayPalCheckoutLauncherOverride;

/// The callback runs on the handset, not the development PC. The browser
/// never receives a Nexus cookie. Only the app can request capture.
class PayPalBrowserSession {
  HttpServer? _server;
  final _result = Completer<PayPalCallbackStatus>();
  int? get port => _server?.port;

  Future<void> bind() async {
    if (debugPayPalCheckoutLauncherOverride != null) return;
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  }

  void finish(PayPalCallbackStatus status) {
    if (!_result.isCompleted) _result.complete(status);
  }

  Future<PayPalCallbackStatus> launchCheckout(
    BuildContext context,
    PayPalOrderModel order,
  ) {
    final override = debugPayPalCheckoutLauncherOverride;
    return override == null ? open(order) : override(context, order);
  }

  Future<PayPalCallbackStatus> open(
    PayPalOrderModel order, {
    Future<bool> Function(Uri)? launch,
  }) async {
    final server = _server!;
    final origin = Uri.parse('http://127.0.0.1:${server.port}');
    server.listen((request) async {
      final response = request.response;
      try {
        final decision = request.method == 'GET' && !_result.isCompleted
            ? parsePayPalCallbackUri(
                request.requestedUri,
                origin: origin,
                order: order,
              )
            : PayPalCallbackStatus.ignore;
        if (decision == PayPalCallbackStatus.ignore) {
          response.statusCode = HttpStatus.notFound;
          await response.close();
          return;
        }
        response.headers
          ..contentType = ContentType.html
          ..set('Cache-Control', 'no-store')
          ..set('Referrer-Policy', 'no-referrer');
        response.write('''<!doctype html><html lang="en"><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Nexus</title><body style="font:18px system-ui;margin:12% 8%">
<h1>Nexus</h1><p>${decision == PayPalCallbackStatus.cancelled ? 'Checkout cancelled.' : 'Return to Nexus to check your payment.'}</p>
<p><a href="com.nexus.service://paypal/return" style="display:inline-block;padding:14px 24px;background:#111;color:white;border-radius:12px;text-decoration:none">Return to Nexus</a></p>
<p>You can also switch back to the app manually.</p></body></html>''');
        await response.close();
        finish(decision);
      } catch (_) {
        // The browser may close the tab mid-response. Manual verification
        // still uses the original order ID and the server checks its status.
      }
    }, onError: (Object _) => finish(PayPalCallbackStatus.ignore));
    final url = Uri.parse(order.approveUrl);
    final opened =
        await (launch?.call(url) ??
            launchUrl(url, mode: LaunchMode.externalApplication));
    if (!opened) throw StateError('Unable to open browser');
    return _result.future.timeout(
      const Duration(minutes: 10),
      onTimeout: () => PayPalCallbackStatus.ignore,
    );
  }

  Future<void> close() async {
    finish(PayPalCallbackStatus.ignore);
    final server = _server;
    _server = null;
    await server?.close(force: true);
  }
}

/// Receipt sheet shown immediately after a successful PayPal Sandbox capture.
Future<void> showPayPalReceiptSheet(
  BuildContext context, {
  required PayPalCaptureModel capture,
  required String accountId,
  required String planName,
  String? receiptCode,
  String? invoiceNumber,
}) {
  final effectiveInvoiceNumber =
      (invoiceNumber != null && invoiceNumber.trim().isNotEmpty)
          ? invoiceNumber.trim()
          : capture.billing.latestInvoiceNumber?.trim();
  final trimmedAccountId = accountId.trim();
  return showNexusBottomSheet<void>(
    context,
    title: 'Payment Completed',
    subtitle: '$planName · ${formatAccountId(accountId)}',
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BentoCard(
          padding: const EdgeInsets.all(16),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFF3FCF6), Color(0xFFFFFFFF)],
          ),
          borderColor: NexusColors.successText.withValues(alpha: 0.2),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: NexusColors.successBg,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  CupertinoIcons.checkmark_seal_fill,
                  size: 24,
                  color: NexusColors.successText,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Paid via PayPal', style: NexusTextStyles.caption()),
                    const SizedBox(height: 2),
                    Text(
                      formatUsd(capture.amountPaid),
                      style: NexusTextStyles.metricHero(
                        fontSize: 22,
                        color: NexusColors.successText,
                      ),
                    ),
                  ],
                ),
              ),
              const StatusPill(
                label: 'Paid',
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
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (effectiveInvoiceNumber != null &&
                      effectiveInvoiceNumber.isNotEmpty)
                    CopyableCodeBadge(
                      rawCode: effectiveInvoiceNumber,
                      label: 'Invoice #',
                    ),
                  if (trimmedAccountId.isNotEmpty)
                    CopyableCodeBadge(
                      rawCode: trimmedAccountId,
                      displayCode: formatAccountId(trimmedAccountId),
                      label: 'Account',
                    ),
                  if (receiptCode != null && receiptCode.isNotEmpty)
                    CopyableCodeBadge(rawCode: receiptCode, label: 'Receipt'),
                  if (capture.captureId.isNotEmpty)
                    CopyableCodeBadge(
                      rawCode: capture.captureId,
                      label: 'PayPal ID',
                    ),
                ],
              ),
              const Divider(height: 20),
              _ReceiptMetaRow(
                'PayPal Order',
                capture.payPalOrderId,
                mono: true,
              ),
              if (capture.payerEmail != null &&
                  capture.payerEmail!.trim().isNotEmpty) ...[
                const SizedBox(height: 8),
                _ReceiptMetaRow('PayPal Account', capture.payerEmail!.trim()),
              ],
              const SizedBox(height: 8),
              _ReceiptMetaRow(
                'Currency',
                capture.currency.isNotEmpty ? capture.currency : 'USD',
                mono: true,
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        NexusPrimaryButton(
          label: 'Done',
          color: NexusColors.customerAccent,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    ),
  );
}

class _ReceiptMetaRow extends StatelessWidget {
  const _ReceiptMetaRow(this.label, this.value, {this.mono = false});

  final String label;
  final String value;
  final bool mono;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: Text(label, style: NexusTextStyles.caption())),
        const SizedBox(width: 10),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.right,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: mono
                ? NexusTextStyles.monoCode(fontSize: 12.5)
                : NexusTextStyles.bodyMedium(),
          ),
        ),
      ],
    );
  }
}
