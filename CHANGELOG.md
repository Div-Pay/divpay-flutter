# Changelog

## 0.4.0

Apple Pay and Google Pay in the checkout, in both presentations.

- Android: the WebView's Payment Request API is switched on where it exists
  (Android System WebView 136 or newer), so the page can offer Google Pay. Your
  app must declare three intents in its manifest; see "Apple Pay and Google
  Pay" in the README. Without them, or on an older WebView, the button does not
  appear and cards work as before.
- iOS: nothing changes in the code. The README said Apple Pay may not appear in
  a WebView; from iOS 16 it can.
- A payment by wallet reports the same results as one by card.
- Needs Flutter 3.27 or newer (was 3.22), because `webview_flutter_android`
  4.10 does.

## 0.3.0

Checkout can slide up as a sheet. Existing calls look and behave as before.

- `DivPayCheckout.open` gains `presentation`: `DivPayPresentation.fullScreen`
  (the default) or `DivPayPresentation.sheet`, a sheet with rounded top corners
  and a handle over the dimmed app.
- For the sheet: `sheetHeightFactor` (0.5 to 1.0, default 0.8),
  `enableDragToClose` (default true) and `sheetStyle` (background colour,
  handle colour, corner radius).
- Dragging the handle down, tapping the dimmed app and going back all report
  `dismissed`. Only the handle drags the sheet; the payment page keeps its own
  scrolling.
- `DivPayCheckoutPage.showTitleBar` (default true) hides the title bar;
  `DivPayCheckout.open` takes it too, and leaves it out of the sheet by default.
- Fixed: an outcome the page reported while the checkout was already closing
  could pop the app's own page underneath it.
- The rules for what may be loaded and what ends the checkout are unchanged.

## 0.2.0

Hardening after a security review. These are breaking changes from 0.1.0,
which was never published.

- `payUrl` is now held to a host allowlist: `DivPayCheckout.open` gains
  `allowedPayHosts` (default `['div-pay.com']`), the host must equal an entry
  or be a subdomain of one, and anything else throws `ArgumentError` before
  the WebView — which exposes the `PaymentChannel` JavaScript channel — is
  created.
- Plain `http` to a loopback host is accepted only in a debug build
  (`kDebugMode`); a release build also refuses a loopback `payUrl` over
  `https`.
- A `payment_link_paid` channel message is accepted only while the main frame
  is on `payUrl`'s own origin, and only when its `link_id` matches the id in a
  `/pay/<id>` `payUrl`. Other messages are ignored silently.
- Only main-frame navigations can end the checkout, and the outcome comes from
  the `status` parameter the hosted page adds (`paid`, `cancelled`), not from
  which address matched — so `returnUrl` and `cancelUrl` may be the same
  address, a matching address without `status` ends nothing, and a sub-frame
  never produces a result. `onUrlChange` is no longer an outcome source,
  because it carries no frame flag.
- Main-frame navigation is restricted to `https` (any host, for the card
  fields and 3-D Secure) plus `about:blank`; `javascript:`, `data:`, `file:`,
  `intent:`, `blob:`, custom schemes and non-loopback `http` are blocked.
- The load-failure screen shows a short generic message. The platform's error
  description, which can contain the whole address, is only logged in a debug
  build.
- `DivPayCheckoutResult.isPaid` is renamed `reportedPaid`, and the doc
  comments, the README and `DivPayCheckout.open` now say that the status and
  every id in the result are untrusted: ask your own server before showing
  "paid" or releasing anything.
- New plain-Dart decision functions, all unit tested without a WebView:
  `divPayDecideNavigation`, `divPayCheckPayUri`, `divPayHostIsAllowed`,
  `divPaySameOrigin`, `divPayLinkIdFromPayUrl`, `divPayIsAboutBlank`,
  `divPayIsLoopbackHost`, `divPayNormalizeHost`. `divPayResultFromChannelMessage`
  now takes `payUrl` and `currentUrl`.

## 0.1.0

- First version. `DivPayCheckout.open` shows the DivPay hosted checkout page in
  a WebView and completes with `paid`, `cancelled` or `dismissed`.
- Pure Dart URL matching and result parsing, unit tested without a WebView.
