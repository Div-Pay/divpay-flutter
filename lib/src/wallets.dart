import 'package:flutter/foundation.dart' show kDebugMode, debugPrint;
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

/// Lets the checkout page offer Google Pay inside Android's WebView.
///
/// Google Pay opens from a WebView through the Payment Request API, which is
/// off until the app asks for it and exists from Android System WebView 136
/// (Google names 137 for Google Pay). The page shows its Google Pay button
/// only when the API is there and Google says the customer can pay with it,
/// so on an older WebView this does nothing and the customer pays by card.
///
/// Nothing is needed on iOS: the page shows Apple Pay by itself where the
/// system allows it, which in a WebView is iOS 16 and later.
///
/// Must complete before the page is loaded. Never throws: a wallet is an
/// extra, and its absence must not cost the customer the card form.
Future<void> divPayAllowWallets(WebViewController controller) async {
  final platform = controller.platform;
  if (platform is! AndroidWebViewController) return;
  try {
    if (await platform.isWebViewFeatureSupported(
      WebViewFeatureType.paymentRequest,
    )) {
      await platform.setPaymentRequestEnabled(true);
    }
  } catch (error) {
    if (kDebugMode) {
      debugPrint('divpay_flutter: Google Pay is not available here ($error)');
    }
  }
}
