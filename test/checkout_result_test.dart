import 'dart:convert';

import 'package:divpay_flutter/divpay_flutter.dart';
import 'package:flutter_test/flutter_test.dart';

/// A live `pay_url` of the shape the hosted page uses.
final payUrl = Uri.parse(
  'https://pay.div-pay.com/pay/11111111-1111-1111-1111-111111111111',
);

/// Where the hosted page actually sits once it has redirected: same origin as
/// [payUrl], different path.
const onPayOrigin =
    'https://pay.div-pay.com/api/v1/hosted/payfields'
    '?linkId=11111111-1111-1111-1111-111111111111';

String paidMessage({
  String? linkId = '11111111-1111-1111-1111-111111111111',
  String type = 'payment_link_paid',
}) =>
    jsonEncode({
      'type': type,
      'status': 'paid',
      if (linkId != null) 'link_id': linkId,
      'payment_id': 'p_1',
      'return_url': 'https://shop.example.com/checkout/complete',
    });

void main() {
  group('divPayResultFromUri', () {
    test('reads the identifiers the page adds to the return address', () {
      final result = divPayResultFromUri(
        Uri.parse(
          'https://shop.example.com/checkout/complete'
          '?link_id=l_1&external_reference=ORDER-1&status=paid&payment_id=p_1',
        ),
        DivPayCheckoutStatus.paid,
      );
      expect(result.status, DivPayCheckoutStatus.paid);
      expect(result.reportedPaid, isTrue);
      expect(result.linkId, 'l_1');
      expect(result.paymentId, 'p_1');
      expect(result.externalReference, 'ORDER-1');
    });

    test('a cancel return has no payment id', () {
      final result = divPayResultFromUri(
        Uri.parse(
          'https://shop.example.com/cart'
          '?link_id=l_1&external_reference=ORDER-1&status=cancelled',
        ),
        DivPayCheckoutStatus.cancelled,
      );
      expect(result.status, DivPayCheckoutStatus.cancelled);
      expect(result.reportedPaid, isFalse);
      expect(result.linkId, 'l_1');
      expect(result.externalReference, 'ORDER-1');
      expect(result.paymentId, isNull);
    });

    test('missing and empty parameters come back null', () {
      final result = divPayResultFromUri(
        Uri.parse('https://shop.example.com/checkout/complete?link_id='),
        DivPayCheckoutStatus.paid,
      );
      expect(result.linkId, isNull);
      expect(result.paymentId, isNull);
      expect(result.externalReference, isNull);
    });
  });

  group('divPayResultFromChannelMessage', () {
    test('reads a payment_link_paid message sent from the checkout', () {
      final result = divPayResultFromChannelMessage(
        paidMessage(),
        payUrl: payUrl,
        currentUrl: onPayOrigin,
      );
      expect(result, isNotNull);
      expect(result!.status, DivPayCheckoutStatus.paid);
      expect(result.reportedPaid, isTrue);
      expect(result.linkId, '11111111-1111-1111-1111-111111111111');
      expect(result.paymentId, 'p_1');
      // The message does not carry the order reference.
      expect(result.externalReference, isNull);
    });

    test('reads an external_reference when the message carries one', () {
      final result = divPayResultFromChannelMessage(
        jsonEncode({
          'type': 'payment_link_paid',
          'external_reference': 'ORDER-1',
        }),
        payUrl: payUrl,
        currentUrl: payUrl.toString(),
      );
      expect(result!.externalReference, 'ORDER-1');
    });

    test('a null payment id comes back null, not the string "null"', () {
      final result = divPayResultFromChannelMessage(
        jsonEncode({'type': 'payment_link_paid', 'payment_id': null}),
        payUrl: payUrl,
        currentUrl: payUrl.toString(),
      );
      expect(result!.paymentId, isNull);
    });

    test('ignores a message while the page is on another origin', () {
      for (final url in <String>[
        'https://evil.example.com/pay/11111111-1111-1111-1111-111111111111',
        'https://evildiv-pay.com/pay/x',
        // Same registrable domain, different host: still another origin.
        'https://checkout.div-pay.com/pay/x',
        // Same host, other scheme and other port.
        'http://pay.div-pay.com/pay/x',
        'https://pay.div-pay.com:8443/pay/x',
        'about:blank',
        'data:text/html,<script>x</script>',
      ]) {
        expect(
          divPayResultFromChannelMessage(
            paidMessage(),
            payUrl: payUrl,
            currentUrl: url,
          ),
          isNull,
          reason: 'should ignore a message while on $url',
        );
      }
    });

    test('ignores a message when the current address is unknown', () {
      expect(
        divPayResultFromChannelMessage(
          paidMessage(),
          payUrl: payUrl,
          currentUrl: null,
        ),
        isNull,
      );
      expect(
        divPayResultFromChannelMessage(
          paidMessage(),
          payUrl: payUrl,
          currentUrl: '',
        ),
        isNull,
      );
    });

    test('ignores a message for another link id', () {
      expect(
        divPayResultFromChannelMessage(
          paidMessage(linkId: '22222222-2222-2222-2222-222222222222'),
          payUrl: payUrl,
          currentUrl: onPayOrigin,
        ),
        isNull,
      );
    });

    test('accepts the link id whatever its case', () {
      final result = divPayResultFromChannelMessage(
        paidMessage(linkId: '11111111-1111-1111-1111-11111111111A'),
        payUrl: Uri.parse(
          'https://pay.div-pay.com/pay/11111111-1111-1111-1111-11111111111a',
        ),
        currentUrl: onPayOrigin,
      );
      expect(result, isNotNull);
    });

    test('accepts a message with no link id', () {
      final result = divPayResultFromChannelMessage(
        paidMessage(linkId: null),
        payUrl: payUrl,
        currentUrl: onPayOrigin,
      );
      expect(result, isNotNull);
      expect(result!.linkId, isNull);
    });

    test('cannot compare ids when the pay URL is not of the /pay/<id> shape',
        () {
      final result = divPayResultFromChannelMessage(
        paidMessage(linkId: 'anything'),
        payUrl: Uri.parse('https://pay.div-pay.com/hosted/checkout/abc'),
        currentUrl: 'https://pay.div-pay.com/hosted/checkout/abc',
      );
      expect(result, isNotNull);
      expect(result!.linkId, 'anything');
    });

    test('ignores the other message types on the same channel', () {
      expect(
        divPayResultFromChannelMessage(
          jsonEncode({'type': 'page_ready', 'status': 'ready'}),
          payUrl: payUrl,
          currentUrl: onPayOrigin,
        ),
        isNull,
      );
      expect(
        divPayResultFromChannelMessage(
          paidMessage(type: 'payment_link_paid '),
          payUrl: payUrl,
          currentUrl: onPayOrigin,
        ),
        isNull,
      );
    });

    test('ignores broken JSON, a list, a bare string and no type', () {
      for (final message in <String>[
        'not json',
        '[1,2]',
        '"payment_link_paid"',
        '{}',
        '',
        '{"type": 1}',
      ]) {
        expect(
          divPayResultFromChannelMessage(
            message,
            payUrl: payUrl,
            currentUrl: onPayOrigin,
          ),
          isNull,
          reason: 'should ignore $message',
        );
      }
    });

    test('the message type is the one the hosted page posts', () {
      expect(divPayPaidMessageType, 'payment_link_paid');
    });
  });

  group('divPayLinkIdFromPayUrl', () {
    test('reads the id out of a /pay/<id> address', () {
      expect(
        divPayLinkIdFromPayUrl(payUrl),
        '11111111-1111-1111-1111-111111111111',
      );
      expect(
        divPayLinkIdFromPayUrl(Uri.parse('https://pay.div-pay.com/pay/abc/')),
        'abc',
      );
    });

    test('is null for any other shape', () {
      for (final url in <String>[
        'https://pay.div-pay.com/',
        'https://pay.div-pay.com/pay',
        'https://pay.div-pay.com/pay/abc/extra',
        'https://pay.div-pay.com/hosted/abc',
        'https://pay.div-pay.com/api/v1/hosted/payfields?linkId=abc',
      ]) {
        expect(
          divPayLinkIdFromPayUrl(Uri.parse(url)),
          isNull,
          reason: url,
        );
      }
    });
  });

  test('a dismissed result carries no identifiers', () {
    const result = DivPayCheckoutResult.dismissed();
    expect(result.status, DivPayCheckoutStatus.dismissed);
    expect(result.reportedPaid, isFalse);
    expect(result.linkId, isNull);
    expect(result.paymentId, isNull);
    expect(result.externalReference, isNull);
  });
}
