import 'dart:convert';
import 'dart:io';

import 'package:app_nexus_service/core/data/live_nexus_repository.dart';
import 'package:app_nexus_service/core/data/nexus_models.dart';
import 'package:app_nexus_service/core/network/nexus_api_client.dart';
import 'package:app_nexus_service/features/customer/paypal_checkout_sheet.dart';
import 'package:flutter_test/flutter_test.dart';

const order = PayPalOrderModel(
  payPalOrderId: 'PPORDER12345',
  approveUrl: 'https://www.sandbox.paypal.com/checkoutnow?token=PPORDER12345',
  accountId: 'B101000000000001',
  invoiceId: 12,
  invoiceNumber: 'INV-12',
  amount: 230,
  currency: 'USD',
);

void main() {
  test('PayPal requires the expected device, order, account and invoice', () {
    final origin = Uri.parse('http://127.0.0.1:41111');
    final url =
        '$origin/customer/billing?paypalAccount=${order.accountId}&paypalInvoice=12&token=${order.payPalOrderId}';
    PayPalCallbackStatus check(String link) =>
        parsePayPalCallbackUri(Uri.parse(link), origin: origin, order: order);
    expect(check('$url&PayerID=PAYER123'), PayPalCallbackStatus.approved);
    expect(
      check(
        '$origin/customer/billing?paypalCancelled=1&paypalAccount=${order.accountId}',
      ),
      PayPalCallbackStatus.cancelled,
    );
    for (final invalid in [
      url.replaceFirst('41111', '41112'),
      url.replaceFirst('127.0.0.1', 'example.org'),
      url.replaceFirst('/customer', '/another'),
      url.replaceFirst('Invoice=12', 'Invoice=11'),
      url.replaceFirst(order.accountId, 'other-account'),
      url.replaceFirst(order.payPalOrderId, 'PPORDER99999'),
      url.split('&token').first,
      '$url&token=${order.payPalOrderId}',
      order.approveUrl,
    ]) {
      expect(check(invalid), PayPalCallbackStatus.ignore, reason: invalid);
    }
  });

  test('PayPal validates checkout details before launching the browser', () {
    final bill = NexusJsonMappers.billingAccountFromJson({
      'accountId': order.accountId,
      'invoiceId': order.invoiceId,
      'dueAmount': order.amount,
      'status': 'Unpaid',
    });
    expect(validPayPalOrder(order, bill), isTrue);
    for (final field in [
      {'accountId': 'other-account'},
      {'invoiceId': 13},
      {'amount': 115},
      {'currency': 'EUR'},
      {'approveUrl': 'https://example.org/?token=PPORDER12345'},
      {
        'approveUrl':
            'https://www.sandbox.paypal.com/checkoutnow?token=OTHERORDER',
      },
    ]) {
      final mismatch = PayPalOrderModel.fromJson({
        'accountId': order.accountId,
        'invoiceId': order.invoiceId,
        'amount': order.amount,
        'currency': order.currency,
        'payPalOrderId': order.payPalOrderId,
        'approveUrl': order.approveUrl,
        ...field,
      });
      expect(validPayPalOrder(mismatch, bill), isFalse);
    }
  });

  test('Live repository sends device Origin and receives a browser return on loopback', () async {
    final api = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final browser = PayPalBrowserSession();
    final client = HttpClient();
    addTearDown(() async {
      client.close(force: true);
      await browser.close();
      await api.close(force: true);
    });
    await browser.bind();
    final expectedOrigin = 'http://127.0.0.1:${browser.port}';
    api.listen((request) async {
      final response = request.response;
      response.headers.contentType = ContentType.json;
      if (request.uri.path == '/api/session') {
        response.write(jsonEncode({'csrfToken': 'fixture'}));
      } else {
        expect(
          request.uri.path,
          '/api/customer/billing/${order.accountId}/paypal/orders',
        );
        expect(request.headers.value('origin'), expectedOrigin);
        expect(jsonDecode(await utf8.decoder.bind(request).join()), {
          'invoiceId': 12,
        });
        response.write(
          jsonEncode({
            'payPalOrderId': order.payPalOrderId,
            'approveUrl': order.approveUrl,
            'accountId': order.accountId,
            'invoiceId': 12,
            'invoiceNumber': 'INV-12',
            'amount': 230,
            'currency': 'USD',
          }),
        );
      }
      await response.close();
    });
    final repo = LiveNexusRepository(
      client: NexusApiClient(baseUrl: 'http://127.0.0.1:${api.port}'),
    );
    final created = await repo.createPayPalOrder(
      order.accountId,
      invoiceId: 12,
      returnPort: browser.port,
    );
    final result = await browser.open(
      created,
      launch: (url) async {
        expect(url.toString(), order.approveUrl);
        final request = await client.getUrl(
          Uri.parse(
            '$expectedOrigin/customer/billing?paypalAccount=${order.accountId}&paypalInvoice=12&token=${order.payPalOrderId}',
          ),
        );
        final response = await request.close();
        expect(response.statusCode, 200);
        expect(
          await utf8.decoder.bind(response).join(),
          contains('Return to Nexus'),
        );
        return true;
      },
    );
    expect(result, PayPalCallbackStatus.approved);
  });
}
