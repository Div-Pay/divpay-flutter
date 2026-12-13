import 'package:divpay_flutter/divpay_flutter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('divPayParsePayUrl', () {
    test('accepts the DivPay hosted pages', () {
      expect(
        divPayParsePayUrl('https://pay.div-pay.com/pay/abc').host,
        'pay.div-pay.com',
      );
      expect(
        divPayParsePayUrl('https://checkout.div-pay.com/pay/abc').path,
        '/pay/abc',
      );
      // The bare allowed host itself, and any case.
      expect(divPayParsePayUrl('https://div-pay.com/pay/abc').host,
          'div-pay.com');
      expect(
        divPayParsePayUrl('HTTPS://PAY.DIV-PAY.COM/pay/abc').host.toLowerCase(),
        'pay.div-pay.com',
      );
    });

    test('rejects an https host outside the allowlist', () {
      expect(
        () => divPayParsePayUrl('https://pay.example.com/pay/abc'),
        throwsArgumentError,
      );
      expect(
        () => divPayParsePayUrl('https://evil.example.com/pay/abc'),
        throwsArgumentError,
      );
    });

    test('rejects a host that only ends with the allowed name', () {
      for (final url in <String>[
        'https://evildiv-pay.com/pay/abc',
        'https://div-pay.com.evil.example/pay/abc',
        'https://notdiv-pay.com/pay/abc',
      ]) {
        expect(
          () => divPayParsePayUrl(url),
          throwsArgumentError,
          reason: url,
        );
      }
    });

    test('takes the caller\'s own allowlist', () {
      expect(
        divPayParsePayUrl(
          'https://pay.example.com/pay/abc',
          allowedPayHosts: const ['example.com'],
        ).host,
        'pay.example.com',
      );
      expect(
        () => divPayParsePayUrl(
          'https://pay.div-pay.com/pay/abc',
          allowedPayHosts: const ['example.com'],
        ),
        throwsArgumentError,
      );
    });

    test('accepts http on a loopback host in a debug build', () {
      expect(
        divPayParsePayUrl(
          'http://localhost:3000/pay/abc',
          allowLoopback: true,
        ).port,
        3000,
      );
      expect(
        divPayParsePayUrl(
          'http://127.0.0.1:3000/pay/abc',
          allowLoopback: true,
        ).host,
        '127.0.0.1',
      );
      expect(
        divPayParsePayUrl('http://[::1]:3000/pay/abc', allowLoopback: true)
            .port,
        3000,
      );
    });

    test('rejects a loopback host in a release build', () {
      expect(
        () => divPayParsePayUrl(
          'http://localhost:3000/pay/abc',
          allowLoopback: false,
        ),
        throwsArgumentError,
      );
      expect(
        () => divPayParsePayUrl(
          'https://localhost:3000/pay/abc',
          allowLoopback: false,
        ),
        throwsArgumentError,
      );
      expect(
        () => divPayParsePayUrl(
          'http://127.0.0.1/pay/abc',
          allowLoopback: false,
        ),
        throwsArgumentError,
      );
    });

    test('rejects plain http on an allowed host', () {
      expect(
        () => divPayParsePayUrl('http://pay.div-pay.com/pay/abc'),
        throwsArgumentError,
      );
    });

    test('rejects other schemes, relative and empty addresses', () {
      for (final url in <String>[
        'myapp://pay/abc',
        '/pay/abc',
        '   ',
        'https://',
        'javascript:alert(1)',
        'file:///etc/passwd',
        'data:text/html,<b>x</b>',
        'intent://pay#Intent;scheme=https;end',
      ]) {
        expect(() => divPayParsePayUrl(url), throwsArgumentError, reason: url);
      }
    });

    test('names the argument it was given', () {
      expect(
        () => divPayParseTargetUrl('http://shop.example.com/done', 'returnUrl'),
        throwsA(
          isA<ArgumentError>().having((e) => e.name, 'name', 'returnUrl'),
        ),
      );
      expect(
        () => divPayParsePayUrl('https://evildiv-pay.com/pay/a'),
        throwsA(isA<ArgumentError>().having((e) => e.name, 'name', 'payUrl')),
      );
    });
  });

  group('divPayCheckPayUri', () {
    test('checks an already parsed address', () {
      final uri = Uri.parse('https://pay.div-pay.com/pay/abc');
      expect(divPayCheckPayUri(uri), same(uri));
      expect(
        () => divPayCheckPayUri(Uri.parse('https://pay.example.com/pay/abc')),
        throwsArgumentError,
      );
    });
  });

  group('divPayParseTargetUrl', () {
    test('takes any https address, because it is the shop\'s own', () {
      expect(
        divPayParseTargetUrl(
          'https://shop.example.com/checkout/complete',
          'returnUrl',
        ).host,
        'shop.example.com',
      );
    });

    test('takes http on loopback only in a debug build', () {
      expect(
        divPayParseTargetUrl(
          'http://localhost:3000/done',
          'returnUrl',
          allowLoopback: true,
        ).port,
        3000,
      );
      expect(
        () => divPayParseTargetUrl(
          'http://localhost:3000/done',
          'returnUrl',
          allowLoopback: false,
        ),
        throwsArgumentError,
      );
    });
  });

  group('divPayHostIsAllowed', () {
    test('matches the host itself and its subdomains', () {
      expect(divPayHostIsAllowed('div-pay.com', const ['div-pay.com']), isTrue);
      expect(
        divPayHostIsAllowed('pay.div-pay.com', const ['div-pay.com']),
        isTrue,
      );
      expect(
        divPayHostIsAllowed('a.b.div-pay.com', const ['div-pay.com']),
        isTrue,
      );
      expect(
        divPayHostIsAllowed('PAY.DIV-PAY.COM.', const ['div-pay.com']),
        isTrue,
      );
      expect(
        divPayHostIsAllowed('pay.div-pay.com', const ['.div-pay.com']),
        isTrue,
      );
    });

    test('requires a dot boundary', () {
      expect(
        divPayHostIsAllowed('evildiv-pay.com', const ['div-pay.com']),
        isFalse,
      );
      expect(
        divPayHostIsAllowed('xdiv-pay.com', const ['div-pay.com']),
        isFalse,
      );
      expect(
        divPayHostIsAllowed('div-pay.com.evil.example', const ['div-pay.com']),
        isFalse,
      );
    });

    test('an empty host or an empty list matches nothing', () {
      expect(divPayHostIsAllowed('', const ['div-pay.com']), isFalse);
      expect(divPayHostIsAllowed('pay.div-pay.com', const []), isFalse);
      expect(divPayHostIsAllowed('pay.div-pay.com', const ['', '.']), isFalse);
    });

    test('the default list is the DivPay domain', () {
      expect(divPayDefaultAllowedPayHosts, const ['div-pay.com']);
    });
  });

  group('divPayIsAllowedCheckoutUrl', () {
    test('allows https anywhere, for the card fields and 3-D Secure', () {
      expect(
        divPayIsAllowedCheckoutUrl(Uri.parse('https://processor.example/x')),
        isTrue,
      );
      expect(
        divPayIsAllowedCheckoutUrl(Uri.parse('HTTPS://BANK.EXAMPLE/3ds')),
        isTrue,
      );
    });

    test('allows http on loopback only in a debug build', () {
      expect(
        divPayIsAllowedCheckoutUrl(
          Uri.parse('http://[::1]:8080/x'),
          allowLoopback: true,
        ),
        isTrue,
      );
      expect(
        divPayIsAllowedCheckoutUrl(
          Uri.parse('http://localhost:8080/x'),
          allowLoopback: false,
        ),
        isFalse,
      );
    });

    test('refuses plain http elsewhere and every other scheme', () {
      for (final url in <String>[
        'http://example.com/x',
        'file:///tmp/x',
        'javascript:alert(1)',
        'data:text/html,<b>x</b>',
        'intent://x#Intent;end',
        'about:blank',
      ]) {
        expect(
          divPayIsAllowedCheckoutUrl(Uri.parse(url), allowLoopback: true),
          isFalse,
          reason: url,
        );
      }
    });
  });

  group('divPayIsAboutBlank', () {
    test('knows the blank page the WebView loads by itself', () {
      expect(divPayIsAboutBlank('about:blank'), isTrue);
      expect(divPayIsAboutBlank('ABOUT:BLANK'), isTrue);
      expect(divPayIsAboutBlank('about:'), isTrue);
      expect(divPayIsAboutBlank('about:srcdoc'), isFalse);
      expect(divPayIsAboutBlank('https://example.com/about:blank'), isFalse);
    });
  });

  group('divPaySameOrigin', () {
    test('compares scheme, host and effective port', () {
      final origin = Uri.parse('https://pay.div-pay.com/pay/a');
      expect(
        divPaySameOrigin(
          Uri.parse('https://PAY.div-pay.com:443/api/v1/hosted/payfields'),
          origin,
        ),
        isTrue,
      );
      expect(
        divPaySameOrigin(Uri.parse('http://pay.div-pay.com/pay/a'), origin),
        isFalse,
      );
      expect(
        divPaySameOrigin(
          Uri.parse('https://pay.div-pay.com:8443/pay/a'),
          origin,
        ),
        isFalse,
      );
      expect(
        divPaySameOrigin(Uri.parse('https://checkout.div-pay.com/pay/a'), origin),
        isFalse,
      );
    });
  });

  group('divPayUriMatchesTarget', () {
    final target = Uri.parse('https://shop.example.com/checkout/complete');

    test('matches the same address with the added query parameters', () {
      expect(
        divPayUrlMatchesTarget(
          'https://shop.example.com/checkout/complete'
              '?link_id=l_1&external_reference=ORDER-1&status=paid&payment_id=p_1',
          target,
        ),
        isTrue,
      );
    });

    test('keeps the merchant query parameters out of the comparison', () {
      expect(
        divPayUrlMatchesTarget(
          'https://shop.example.com/checkout/complete?cart=9',
          Uri.parse('https://shop.example.com/checkout/complete?cart=1'),
        ),
        isTrue,
      );
    });

    test('ignores case in scheme and host and one trailing slash', () {
      expect(
        divPayUrlMatchesTarget(
          'HTTPS://Shop.Example.com/checkout/complete/',
          target,
        ),
        isTrue,
      );
    });

    test('treats the default port as the written port', () {
      expect(
        divPayUrlMatchesTarget(
          'https://shop.example.com:443/checkout/complete',
          target,
        ),
        isTrue,
      );
    });

    test('rejects a different host, port, path or scheme', () {
      for (final url in <String>[
        'https://evil.example.com/checkout/complete',
        'https://shop.example.com:8443/checkout/complete',
        'https://shop.example.com/checkout/completed',
        'http://shop.example.com/checkout/complete',
        'https://shop.example.com/checkout/complete/extra',
      ]) {
        expect(divPayUrlMatchesTarget(url, target), isFalse, reason: url);
      }
    });

    test('never matches a non-absolute or unparsable address', () {
      expect(divPayUrlMatchesTarget('/checkout/complete', target), isFalse);
      expect(divPayUrlMatchesTarget('about:blank', target), isFalse);
      expect(divPayUrlMatchesTarget('', target), isFalse);
    });

    test('matches a bare host against a root path', () {
      final root = Uri.parse('https://shop.example.com');
      expect(divPayUrlMatchesTarget('https://shop.example.com/', root), isTrue);
    });
  });

  group('divPayDecideNavigation', () {
    final returnUrl = Uri.parse('https://shop.example.com/checkout/complete');
    final cancelUrl = Uri.parse('https://shop.example.com/cart');

    DivPayNavigationAction decide(
      String url, {
      bool isMainFrame = true,
      Uri? cancel,
      bool allowLoopback = true,
    }) =>
        divPayDecideNavigation(
          url: url,
          isMainFrame: isMainFrame,
          returnUrl: returnUrl,
          cancelUrl: cancel ?? cancelUrl,
          allowLoopback: allowLoopback,
        );

    test('the return address with status=paid finishes as paid', () {
      expect(
        decide(
          'https://shop.example.com/checkout/complete'
          '?cart=9&link_id=l_1&external_reference=ORDER-1&status=paid'
          '&payment_id=p_1',
        ),
        DivPayNavigationAction.finishPaid,
      );
    });

    test('the cancel address with status=cancelled finishes as cancelled', () {
      expect(
        decide(
          'https://shop.example.com/cart'
          '?link_id=l_1&external_reference=ORDER-1&status=cancelled',
        ),
        DivPayNavigationAction.finishCancelled,
      );
    });

    test('status=cancelled on the return address is not paid', () {
      expect(
        decide(
          'https://shop.example.com/checkout/complete'
          '?link_id=l_1&status=cancelled',
        ),
        DivPayNavigationAction.finishCancelled,
      );
    });

    test('the same address for return and cancel still tells them apart', () {
      final both = Uri.parse('https://shop.example.com/checkout/complete');
      expect(
        divPayDecideNavigation(
          url: 'https://shop.example.com/checkout/complete?status=paid',
          isMainFrame: true,
          returnUrl: both,
          cancelUrl: both,
        ),
        DivPayNavigationAction.finishPaid,
      );
      expect(
        divPayDecideNavigation(
          url: 'https://shop.example.com/checkout/complete?status=cancelled',
          isMainFrame: true,
          returnUrl: both,
          cancelUrl: both,
        ),
        DivPayNavigationAction.finishCancelled,
      );
    });

    test('the return address without a status finishes nothing', () {
      expect(
        decide('https://shop.example.com/checkout/complete?link_id=l_1'),
        DivPayNavigationAction.allow,
      );
      expect(
        decide('https://shop.example.com/checkout/complete'),
        DivPayNavigationAction.allow,
      );
    });

    test('an unknown status on the return address finishes nothing', () {
      for (final status in <String>['pending', 'failed', '', 'paid-ish']) {
        expect(
          decide(
            'https://shop.example.com/checkout/complete?status=$status',
          ),
          DivPayNavigationAction.allow,
          reason: 'status=$status',
        );
      }
    });

    test('a sub-frame never finishes the checkout', () {
      for (final url in <String>[
        'https://shop.example.com/checkout/complete?status=paid',
        'https://shop.example.com/cart?status=cancelled',
      ]) {
        expect(
          decide(url, isMainFrame: false),
          DivPayNavigationAction.allow,
          reason: url,
        );
      }
    });

    test('a sub-frame is left to the platform, whatever its scheme', () {
      expect(
        decide('javascript:alert(1)', isMainFrame: false),
        DivPayNavigationAction.allow,
      );
      expect(
        decide('http://plain.example.com/x', isMainFrame: false),
        DivPayNavigationAction.allow,
      );
    });

    test('status=paid elsewhere finishes nothing', () {
      expect(
        decide('https://shop.example.com/other?status=paid'),
        DivPayNavigationAction.allow,
      );
      expect(
        decide('https://evil.example.com/checkout/complete?status=paid'),
        DivPayNavigationAction.allow,
      );
    });

    test('other https hosts stay loadable, and about:blank', () {
      expect(
        decide('https://processor.example/iframe/card-fields'),
        DivPayNavigationAction.allow,
      );
      expect(
        decide('https://bank.example/3ds/challenge'),
        DivPayNavigationAction.allow,
      );
      expect(decide('about:blank'), DivPayNavigationAction.allow);
    });

    test('blocks a main-frame navigation that is not https', () {
      for (final url in <String>[
        'javascript:alert(document.cookie)',
        'file:///data/data/com.example/shared_prefs/x.xml',
        'data:text/html,<script>PaymentChannel.postMessage(1)</script>',
        'intent://evil#Intent;scheme=https;package=com.evil;end',
        'http://plain.example.com/x',
        'myapp://callback',
        'blob:https://shop.example.com/abc',
        'https://',
      ]) {
        expect(decide(url), DivPayNavigationAction.block, reason: url);
      }
    });

    test('blocks http to a loopback host in a release build', () {
      expect(
        decide('http://localhost:3000/pay/abc', allowLoopback: true),
        DivPayNavigationAction.allow,
      );
      expect(
        decide('http://localhost:3000/pay/abc', allowLoopback: false),
        DivPayNavigationAction.block,
      );
    });

    test('works without a cancel address', () {
      expect(
        divPayDecideNavigation(
          url: 'https://shop.example.com/checkout/complete?status=cancelled',
          isMainFrame: true,
          returnUrl: returnUrl,
        ),
        DivPayNavigationAction.finishCancelled,
      );
      expect(
        divPayDecideNavigation(
          url: 'https://shop.example.com/cart?status=cancelled',
          isMainFrame: true,
          returnUrl: returnUrl,
        ),
        DivPayNavigationAction.allow,
      );
    });
  });
}
