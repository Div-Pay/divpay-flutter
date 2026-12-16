import 'package:divpay_flutter/divpay_flutter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

import 'fake_webview.dart';

/// Android's controller, recording in which order it was called.
class _Android extends Fake
    with MockPlatformInterfaceMixin
    implements AndroidWebViewController {
  _Android({this.supported = true, this.broken = false});

  final bool supported;
  final bool broken;
  final List<String> calls = [];

  @override
  Future<bool> isWebViewFeatureSupported(WebViewFeatureType featureType) async {
    if (broken) throw StateError('no WebView');
    calls.add('asked');
    return supported;
  }

  @override
  Future<void> setPaymentRequestEnabled(bool enabled) async =>
      calls.add('payment request $enabled');

  @override
  Future<void> loadRequest(LoadRequestParams params) async =>
      calls.add('load ${params.uri}');

  @override
  Future<void> setJavaScriptMode(JavaScriptMode javaScriptMode) async {}

  @override
  Future<void> setBackgroundColor(Color color) async {}

  @override
  Future<void> addJavaScriptChannel(JavaScriptChannelParams params) async {}

  @override
  Future<void> setPlatformNavigationDelegate(
    PlatformNavigationDelegate handler,
  ) async {}
}

class _AndroidPlatform extends FakeWebViewPlatform {
  _AndroidPlatform(this.controller);

  final _Android controller;

  @override
  PlatformWebViewController createPlatformWebViewController(
    PlatformWebViewControllerCreationParams params,
  ) =>
      controller;
}

void main() {
  const payUrl = 'https://pay.div-pay.com/pay/link_1';

  Future<List<String>> callsFor(WidgetTester tester, _Android android) async {
    WebViewPlatform.instance = _AndroidPlatform(android);
    await tester.pumpWidget(
      MaterialApp(
        home: DivPayCheckoutPage(
          payUrl: Uri.parse(payUrl),
          returnUrl: Uri.parse('https://shop.example.com/return'),
        ),
      ),
    );
    await tester.pump();
    return android.calls;
  }

  testWidgets('Android: Payment Request is on before the page loads',
      (tester) async {
    expect(await callsFor(tester, _Android()), [
      'asked',
      'payment request true',
      'load $payUrl',
    ]);
  });

  testWidgets('Android, older WebView: the page loads without it',
      (tester) async {
    expect(await callsFor(tester, _Android(supported: false)), [
      'asked',
      'load $payUrl',
    ]);
  });

  testWidgets('Android: a failure to ask never costs the page', (tester) async {
    expect(await callsFor(tester, _Android(broken: true)), ['load $payUrl']);
  });
}
