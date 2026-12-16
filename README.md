# divpay_flutter

Show the DivPay hosted checkout page in a Flutter app and learn how it ended.

This is a **UI wrapper only**. It holds no API key and never calls the DivPay
API. Your own server creates the payment link and gives the app the `pay_url`,
together with the `return_url` (and `cancel_url`) it put on that link.

> **The result is not proof of payment, and nothing in it is trusted.** The
> status and every id in a `DivPayCheckoutResult` — `linkId`, `paymentId`,
> `externalReference` — come from the hosted page or from the address the
> WebView was asked to open, which is the customer's device. A `paid` result
> is a signal to close the page and refresh the order from your own server.
> Your server learns that the link was paid from the signed DivPay webhook, or
> by asking DivPay for the link's status — never from the app. Do not show
> "paid", release goods, print a receipt or mark an order on this result
> alone.

## Install

```yaml
dependencies:
  divpay_flutter:
    git:
      url: https://github.com/Div-Pay/divpay-flutter.git
      ref: v0.3.0
```

## Use

```dart
import 'package:divpay_flutter/divpay_flutter.dart';

Future<void> payForOrder(BuildContext context, String orderId) async {
  // Your server creates the link and returns pay_url + the urls it put on it.
  final link = await myApi.createPaymentLink(orderId);

  final result = await DivPayCheckout.open(
    context,
    payUrl: link.payUrl,
    returnUrl: link.returnUrl,
    cancelUrl: link.cancelUrl, // optional
  );

  switch (result.status) {
    case DivPayCheckoutStatus.paid:
      // Reported paid, which is a signal, not proof. Your server decides.
      await myApi.refreshOrder(orderId);
    case DivPayCheckoutStatus.cancelled:
      // The link usually stays payable until it expires.
      break;
    case DivPayCheckoutStatus.dismissed:
      await myApi.refreshOrder(orderId); // outcome unknown
  }
}
```

`result.linkId`, `result.paymentId` and `result.externalReference` are there
when the page gave them, and are nullable. Pass them to your server if it helps
it look the order up; never treat them as a payment having happened.
`result.reportedPaid` is a convenience for `status == paid` — the name says
*reported* on purpose; there is no `isPaid`.

## Show it as a sheet

By default the checkout is a full-screen page with a title bar. It can slide up
over your own screen instead:

<img src="doc/sheet.png" width="280" alt="The checkout in a sheet over an app's screen: the app is dimmed above it, with a handle at the top of the sheet">

```dart
final result = await DivPayCheckout.open(
  context,
  payUrl: link.payUrl,
  returnUrl: link.returnUrl,
  cancelUrl: link.cancelUrl,
  presentation: DivPayPresentation.sheet,
);
```

| Option | Default | What it does |
|---|---|---|
| `presentation` | `DivPayPresentation.fullScreen` | `sheet` for the sheet. The options below, except `showTitleBar`, apply to the sheet only |
| `sheetHeightFactor` | `0.8` | Height of the sheet, as a fraction of the screen below the status bar. From 0.5 to 1.0; anything else throws `ArgumentError` |
| `enableDragToClose` | `true` | Dragging the handle down closes the sheet. When `false` there is no handle; Back and a tap on the dimmed app still close it |
| `sheetStyle` | white, 20 px corners | `DivPaySheetStyle(backgroundColor:, handleColor:, cornerRadius:)` |
| `showTitleBar` | shown on the full-screen page, not in the sheet | The bar with `title` and a close button |

The customer closes the sheet by dragging the handle down, tapping the dimmed
app or going back. Each of these gives `dismissed`. Only the handle can drag the
sheet, so scrolling the payment page never moves or closes it.

The result means the same in both presentations, and the same rules decide what
may be loaded.

With `showTitleBar: false` on a full-screen page there is no close button, and
on iOS no gesture either. Use it only when your own screen around
`DivPayCheckoutPage` gives the customer a way out.

## What ends the page

| Status | When |
|---|---|
| `paid` | The **main frame** starts navigating to `returnUrl` or `cancelUrl` with `status=paid` in the query, or the page posts `{"type":"payment_link_paid",…}` on the `PaymentChannel` JavaScript channel while it is still on `payUrl`'s own origin and for `payUrl`'s own link id |
| `cancelled` | The **main frame** starts navigating to `returnUrl` or `cancelUrl` with `status=cancelled` |
| `dismissed` | The customer pressed the close button or went back, or closed the sheet by dragging its handle down or tapping the dimmed app |

A matching navigation is **intercepted, not followed**: the return and cancel
addresses are never loaded in the WebView. Matching compares scheme, host, port
and path of the parsed URLs and ignores the query, because DivPay adds
`link_id`, `external_reference`, `status` and `payment_id` to it (your own
parameters stay).

The outcome is read from that `status` parameter, not from which address
matched, so `returnUrl` and `cancelUrl` may be the same address. A matching
address with no `status`, or an unknown one, ends nothing: the navigation just
continues.

Only main-frame navigations are considered. The card fields are iframes on the
payment processor's domain, and a sub-frame can never end the checkout or
produce a result.

### What may be loaded

- `payUrl` must be `https` and its host must equal one of `allowedPayHosts` —
  `['div-pay.com']` by default — or be a subdomain of one, with a dot
  boundary, so `pay.div-pay.com` passes while
  `evildiv-pay.com` does not. Pass `allowedPayHosts:` to `DivPayCheckout.open`
  for your own staging domain. The check happens before anything is loaded,
  because the WebView exposes a JavaScript channel to the page it shows.
- `returnUrl` and `cancelUrl` are your own addresses, so they are not held to
  that list, but they must be `https`.
- Inside the page, main-frame navigation to any other `https` host is allowed —
  the processor's pages and a bank's 3-D Secure page need it — and `about:blank`
  is allowed. Everything else in the main frame is blocked: `javascript:`,
  `data:`, `file:`, `intent:`, `blob:`, custom schemes and plain `http`.
- Plain `http` to `localhost`, `127.0.0.1` or `::1` is accepted **only in a
  debug build** (`kDebugMode`), for `payUrl`, for the return addresses and for
  navigation. A release build refuses it, and refuses a loopback `payUrl`
  altogether.

Anything rejected throws `ArgumentError` from `DivPayCheckout.open` before the
page is pushed.

If the page fails to load, the screen shows a short generic message with a
"Try again" button; the platform's error text (which can contain the whole
address) is kept out of the UI and only logged in a debug build.

## Apple Pay

Apple Pay may not appear inside a plain WebView. An app that wants it should
open `pay_url` in the system browser or an in-app browser tab
(`SFSafariViewController` on iOS, Custom Tabs on Android) and make `return_url`
an https app link (Universal Link on iOS, App Link on Android), so the customer
lands back in the app. Card payment works in the WebView either way.

## Platform setup (what `webview_flutter` needs)

**Android**

- `minSdkVersion` 21 or higher (the Flutter default is fine) and a recent
  `compileSdk`.
- `android/app/src/main/AndroidManifest.xml` needs internet access:
  `<uses-permission android:name="android.permission.INTERNET" />`
- Only if you point the app at `http://localhost` for development: cleartext
  traffic is blocked by default. Allow it in your **debug** manifest
  (`android/app/src/debug/AndroidManifest.xml`) with
  `android:usesCleartextTraffic="true"` on `<application>`, or a network
  security config. Do not ship that in release.

**iOS**

- Deployment target 12.0 or higher in `ios/Podfile` and the Xcode project.
- Nothing else for `https`. Only for `http://localhost` during development, add
  `NSAppTransportSecurity` with `NSAllowsLocalNetworking` to your development
  `Info.plist`. Do not ship that.

Both platforms need JavaScript enabled, which the page widget sets itself
(`JavaScriptMode.unrestricted`), along with the `PaymentChannel` channel.

## Testing

Every decision is a plain Dart function that takes values, with no widgets, so
it is unit tested without a WebView: `divPayParsePayUrl` / `divPayCheckPayUri`
(the host allowlist and the scheme), `divPayDecideNavigation` (allow, block,
finish paid, finish cancelled — per frame and per `status`),
`divPayUrlMatchesTarget`, `divPaySameOrigin`, `divPayLinkIdFromPayUrl`,
`divPayResultFromUri` and `divPayResultFromChannelMessage` (origin and link id
of a channel message). The debug-only loopback allowance is a parameter
(`allowLoopback`, defaulting to `kDebugMode`), so release behaviour is tested
too.

The two presentations, the defaults, the title bar and every way of closing the
sheet are widget tests, with a fake WebView in place of the platform's.

```
flutter pub get
flutter analyze
flutter test
```

Real WebView behaviour on a device (navigation interception, the JavaScript
channel, Apple Pay availability) is not covered by these tests.

One consequence of taking the frame into account: only a navigation the
platform offers to `NavigationDelegate.onNavigationRequest` — the one place
`webview_flutter` says whether the main frame is navigating — can end the
checkout. `onUrlChange` carries no frame flag, so it is no longer used as a
safety net; it only keeps track of where the main frame is, for the channel's
origin check. If a platform ever reached the return address without asking for
a decision, the shop's return page would load inside the WebView and the
customer would close the screen by hand (`dismissed`), instead of the result
being guessed.
