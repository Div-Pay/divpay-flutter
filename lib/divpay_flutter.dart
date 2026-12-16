/// Show the DivPay hosted checkout page in a Flutter app and learn how it
/// ended.
///
/// This package is a thin UI wrapper. It holds no API key and never calls the
/// DivPay API: your own server creates the payment link and gives the app the
/// `pay_url`, along with the `return_url` (and `cancel_url`) it put on the
/// link.
///
/// ```dart
/// final result = await DivPayCheckout.open(
///   context,
///   payUrl: payUrl,
///   returnUrl: returnUrl,
///   cancelUrl: cancelUrl,
/// );
/// if (result.reportedPaid) {
///   await orders.refresh(orderId); // your server decides
/// }
/// ```
///
/// **The result is not proof of payment, and nothing in it is trusted.** The
/// status and every id come from the hosted page or from the address bar on
/// the customer's device. The result is a signal to close the page and
/// refresh the order from your own server, which learns that the link was
/// paid from the signed DivPay webhook or from a status check.
///
/// `payUrl` is held to an allowlist of hosts (`div-pay.com` and its
/// subdomains by default, see `DivPayCheckout.open`), because the checkout
/// WebView exposes a JavaScript channel to the page it shows.
library;

export 'src/checkout_page.dart' show DivPayCheckout, DivPayCheckoutPage;
export 'src/checkout_result.dart'
    show
        DivPayCheckoutResult,
        DivPayCheckoutStatus,
        divPayPaidMessageType,
        divPayResultFromChannelMessage,
        divPayResultFromUri;
export 'src/checkout_sheet.dart'
    show
        DivPayCheckoutSheet,
        DivPayPresentation,
        DivPaySheetStyle,
        divPayCheckSheetHeightFactor,
        divPayDefaultSheetHeightFactor,
        divPayMaxSheetHeightFactor,
        divPayMinSheetHeightFactor;
export 'src/checkout_urls.dart'
    show
        DivPayNavigationAction,
        divPayCheckPayUri,
        divPayDecideNavigation,
        divPayDefaultAllowedPayHosts,
        divPayHostIsAllowed,
        divPayIsAboutBlank,
        divPayIsAllowedCheckoutUrl,
        divPayIsLoopbackHost,
        divPayLinkIdFromPayUrl,
        divPayLoopbackHosts,
        divPayNormalizeHost,
        divPayParsePayUrl,
        divPayParseTargetUrl,
        divPaySameOrigin,
        divPayStatusParameter,
        divPayUriMatchesTarget,
        divPayUrlMatchesTarget;
