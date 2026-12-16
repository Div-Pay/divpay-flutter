import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'checkout_result.dart';
import 'checkout_sheet.dart';
import 'checkout_urls.dart';
import 'wallets.dart';

/// Opens the DivPay hosted checkout page and reports how it ended.
///
/// This package is a UI wrapper only. It holds no API key and calls no DivPay
/// API. Your own server creates the payment link and hands the app the
/// `pay_url`, together with the `return_url` (and `cancel_url`) it put on the
/// link.
///
/// **The result is not proof of payment.** A [DivPayCheckoutStatus.paid]
/// result means the page said it is done, so close it and refresh the order
/// from your own server. Your server learns that the link was paid from the
/// signed DivPay webhook or from a status check.
abstract final class DivPayCheckout {
  /// Shows the checkout page at [payUrl], and completes when the page reports
  /// an outcome or the customer closes it.
  ///
  /// [presentation] is a full-screen page by default.
  /// [DivPayPresentation.sheet] slides it up over your app instead, in a
  /// sheet with a handle. These apply to the sheet only:
  ///
  /// * [sheetHeightFactor], from 0.5 to 1.0, is its height as a fraction of
  ///   the screen below the status bar.
  /// * [enableDragToClose] lets the customer close it by dragging the handle
  ///   down. Only the handle listens, so scrolling the page never moves the
  ///   sheet. When false there is no handle; Back and a tap on the dimmed app
  ///   still close it.
  /// * [sheetStyle] sets its colours and corner radius.
  ///
  /// [showTitleBar] shows the bar with [title] and a close button. Left out,
  /// it is shown on the full-screen page and not in the sheet. Without it a
  /// full-screen page on iOS has no way to be closed by hand.
  ///
  /// [payUrl] must be an `https` address whose host equals an entry of
  /// [allowedPayHosts] or is a subdomain of one; the default list is
  /// [divPayDefaultAllowedPayHosts]. A loopback host (`localhost`,
  /// `127.0.0.1`, `::1`) is accepted without being in the list, over `http`
  /// or `https`, but only in a debug build — a release build never accepts
  /// one. Nothing is loaded before that check passes, because the checkout
  /// WebView exposes a JavaScript channel to the page it shows.
  ///
  /// [returnUrl] is the same `return_url` your server put on the link, and
  /// [cancelUrl] the same `cancel_url` if it set one; they may be the same
  /// address. When the WebView's **main frame** starts navigating to either,
  /// the navigation is blocked — the address is never loaded — and the page
  /// closes with the outcome in the address's own `status` parameter:
  /// `status=paid` gives [DivPayCheckoutStatus.paid], `status=cancelled`
  /// gives [DivPayCheckoutStatus.cancelled], and anything else closes
  /// nothing. `link_id`, `payment_id` and `external_reference` are read from
  /// the same query.
  ///
  /// A `payment_link_paid` message on the `PaymentChannel` JavaScript channel
  /// does the same, but only while the main frame is still on [payUrl]'s own
  /// origin and only for [payUrl]'s own link id.
  ///
  /// Main-frame navigation to anything that is not `https` (or `about:blank`,
  /// or `http` to a loopback host in a debug build) is blocked. Other https
  /// hosts stay allowed: the card fields are iframes on the processor's
  /// domain and a bank's 3-D Secure page loads in the main frame.
  ///
  /// Closing it by hand completes with [DivPayCheckoutStatus.dismissed]: the
  /// close button, the back button or gesture and, for the sheet, dragging
  /// the handle down or tapping the dimmed app.
  ///
  /// Throws [ArgumentError] before anything is loaded when [payUrl] is not an
  /// allowed address, or when [returnUrl] or [cancelUrl] is not an `https`
  /// URL (plain `http` to a loopback host is accepted in a debug build only),
  /// or when [sheetHeightFactor] is out of range.
  ///
  /// **The result is untrusted.** Its status and every id in it come from the
  /// hosted page or from the address bar on the customer's device. Ask your
  /// own server — which hears from the signed webhook or a status call —
  /// before you show "paid", release goods or mark the order. Whatever comes
  /// back, this result only tells you to stop showing the page and refresh
  /// it.
  static Future<DivPayCheckoutResult> open(
    BuildContext context, {
    required String payUrl,
    required String returnUrl,
    String? cancelUrl,
    String title = 'Payment',
    List<String> allowedPayHosts = divPayDefaultAllowedPayHosts,
    DivPayPresentation presentation = DivPayPresentation.fullScreen,
    double sheetHeightFactor = divPayDefaultSheetHeightFactor,
    bool enableDragToClose = true,
    DivPaySheetStyle sheetStyle = const DivPaySheetStyle(),
    bool? showTitleBar,
  }) {
    final pay = divPayParsePayUrl(payUrl, allowedPayHosts: allowedPayHosts);
    final returnTarget = divPayParseTargetUrl(returnUrl, 'returnUrl');
    final cancelTarget =
        cancelUrl == null ? null : divPayParseTargetUrl(cancelUrl, 'cancelUrl');

    divPayCheckSheetHeightFactor(sheetHeightFactor);

    final page = DivPayCheckoutPage(
      payUrl: pay,
      returnUrl: returnTarget,
      cancelUrl: cancelTarget,
      title: title,
      allowedPayHosts: allowedPayHosts,
      showTitleBar:
          showTitleBar ?? presentation == DivPayPresentation.fullScreen,
    );
    final closed = switch (presentation) {
      DivPayPresentation.fullScreen =>
        Navigator.of(context).push<DivPayCheckoutResult>(
          MaterialPageRoute<DivPayCheckoutResult>(
            fullscreenDialog: true,
            builder: (_) => page,
          ),
        ),
      DivPayPresentation.sheet => divPayShowCheckoutSheet<DivPayCheckoutResult>(
          context,
          heightFactor: sheetHeightFactor,
          enableDragToClose: enableDragToClose,
          style: sheetStyle,
          child: page,
        ),
    };
    // Every way of closing it by hand pops without a result.
    return closed
        .then((result) => result ?? const DivPayCheckoutResult.dismissed());
  }
}

/// The page `DivPayCheckout.open` shows: a WebView on the hosted checkout
/// page, under a title bar with a close button unless [showTitleBar] is false.
///
/// Use `DivPayCheckout.open` instead of pushing this yourself unless you need
/// your own route. It pops with a [DivPayCheckoutResult], or with null when
/// the customer closed it.
///
/// Whatever it pops is a report from the page, not proof of payment; see
/// [DivPayCheckoutResult].
class DivPayCheckoutPage extends StatefulWidget {
  /// Creates the page. [payUrl] is checked against [allowedPayHosts] again
  /// before it is loaded, so pushing this route yourself is as safe as going
  /// through `DivPayCheckout.open`; an address that fails throws
  /// [ArgumentError].
  const DivPayCheckoutPage({
    required this.payUrl,
    required this.returnUrl,
    this.cancelUrl,
    this.title = 'Payment',
    this.allowedPayHosts = divPayDefaultAllowedPayHosts,
    this.showTitleBar = true,
    super.key,
  });

  /// The hosted checkout address from your server.
  final Uri payUrl;

  /// The `return_url` on the link. A main-frame navigation to it ends the
  /// page with the outcome in its `status` parameter.
  final Uri returnUrl;

  /// The `cancel_url` on the link, if any. Treated exactly like
  /// [returnUrl] — the `status` parameter decides — so the two may be the
  /// same address.
  final Uri? cancelUrl;

  /// The app bar title.
  final String title;

  /// The hosts [payUrl] may live on, as `DivPayCheckout.open` describes.
  final List<String> allowedPayHosts;

  /// Whether to show the bar with [title] and a close button. Without it,
  /// give the customer another way to close the page.
  final bool showTitleBar;

  @override
  State<DivPayCheckoutPage> createState() => _DivPayCheckoutPageState();
}

class _DivPayCheckoutPageState extends State<DivPayCheckoutPage> {
  late final WebViewController _controller;
  late final Uri _payUrl;
  bool _finished = false;
  bool _loading = true;
  bool _loadFailed = false;

  /// The last address the main frame is known to have gone to. Used only as a
  /// fallback for the channel origin check, when the platform cannot say what
  /// the current address is.
  String? _lastMainFrameUrl;

  @override
  void initState() {
    super.initState();
    // Checked again here: the page can be pushed without `open`.
    _payUrl = divPayCheckPayUri(
      widget.payUrl,
      allowedPayHosts: widget.allowedPayHosts,
    );
    _lastMainFrameUrl = _payUrl.toString();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.white)
      ..addJavaScriptChannel(
        'PaymentChannel',
        onMessageReceived: _onChannelMessage,
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: _onNavigationRequest,
          onUrlChange: (change) {
            // UrlChange carries no frame flag, so this only keeps track of
            // where the main frame is; it never ends the checkout.
            final url = change.url;
            if (url != null && url.isNotEmpty) _lastMainFrameUrl = url;
          },
          onPageStarted: (url) {
            if (url.isNotEmpty) _lastMainFrameUrl = url;
            if (mounted) setState(() => _loading = true);
          },
          onPageFinished: (url) {
            if (url.isNotEmpty) _lastMainFrameUrl = url;
            if (mounted) setState(() => _loading = false);
          },
          onWebResourceError: (error) {
            // Only a failure of the page itself matters; the card fields and
            // wallet scripts load from other hosts and may fail on their own.
            if (error.isForMainFrame == false) return;
            // The description can contain the whole address, so it is kept
            // out of the UI; in a debug build it goes to the log instead.
            if (kDebugMode) {
              debugPrint(
                'divpay_flutter: checkout page failed to load '
                '(${error.errorType}, code ${error.errorCode}): '
                '${error.description}',
              );
            }
            if (mounted) {
              setState(() {
                _loading = false;
                _loadFailed = true;
              });
            }
          },
        ),
      );
    _load();
  }

  /// Loads the page once the WebView is ready to offer wallets on it.
  Future<void> _load() async {
    await divPayAllowWallets(_controller);
    if (mounted && !_finished) await _controller.loadRequest(_payUrl);
  }

  /// A message from the page on `PaymentChannel`. Only a
  /// `payment_link_paid` message, from the checkout's own origin and for its
  /// own link, ends the page; everything else is ignored silently.
  ///
  /// The channel API says nothing about which frame posted, so the main
  /// frame's current address is what is checked.
  Future<void> _onChannelMessage(JavaScriptMessage message) async {
    if (_finished) return;
    final currentUrl = await _currentMainFrameUrl();
    if (!mounted || _finished) return;
    final result = divPayResultFromChannelMessage(
      message.message,
      payUrl: _payUrl,
      currentUrl: currentUrl,
    );
    if (result != null) _finish(result);
  }

  Future<String?> _currentMainFrameUrl() async {
    try {
      final url = await _controller.currentUrl();
      if (url != null && url.isNotEmpty) return url;
    } catch (_) {
      // Some platforms may not implement it; fall back on what was seen.
    }
    return _lastMainFrameUrl;
  }

  /// The WebView is about to navigate. Sub-frame navigations are left to the
  /// platform; in the main frame, only the shop's own return and cancel
  /// addresses end the page, and only `https` (plus `about:blank`) is let
  /// through.
  NavigationDecision _onNavigationRequest(NavigationRequest request) {
    final action = divPayDecideNavigation(
      url: request.url,
      isMainFrame: request.isMainFrame,
      returnUrl: widget.returnUrl,
      cancelUrl: widget.cancelUrl,
    );
    switch (action) {
      case DivPayNavigationAction.allow:
        return NavigationDecision.navigate;
      case DivPayNavigationAction.block:
        return NavigationDecision.prevent;
      case DivPayNavigationAction.finishPaid:
        _finish(
          divPayResultFromUri(
            Uri.parse(request.url),
            DivPayCheckoutStatus.paid,
          ),
        );
        return NavigationDecision.prevent;
      case DivPayNavigationAction.finishCancelled:
        _finish(
          divPayResultFromUri(
            Uri.parse(request.url),
            DivPayCheckoutStatus.cancelled,
          ),
        );
        return NavigationDecision.prevent;
    }
  }

  void _finish(DivPayCheckoutResult result) {
    if (_finished || !mounted) return;
    // Closed by hand and still sliding out: popping now would close the
    // app's own page underneath.
    if (ModalRoute.of(context)?.isActive == false) return;
    _finished = true;
    Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    final body = Stack(
      children: [
        if (!_loadFailed)
          WebViewWidget(controller: _controller)
        else
          _ErrorBody(
            onRetry: () {
              setState(() {
                _loadFailed = false;
                _loading = true;
              });
              _controller.loadRequest(_payUrl);
            },
          ),
        if (_loading && !_loadFailed)
          const LinearProgressIndicator(minHeight: 2),
      ],
    );
    if (!widget.showTitleBar) {
      // The title bar is what keeps the page clear of the status bar. In the
      // sheet there is no status bar to clear and this adds nothing.
      return Scaffold(body: SafeArea(bottom: false, child: body));
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        leading: IconButton(
          icon: const Icon(Icons.close),
          tooltip: 'Close',
          onPressed: () => Navigator.of(context).maybePop(),
        ),
      ),
      body: body,
    );
  }
}

class _ErrorBody extends StatelessWidget {
  const _ErrorBody({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text(
              'The payment page could not be loaded. '
              'Check your connection and try again.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: onRetry, child: const Text('Try again')),
          ],
        ),
      ),
    );
  }
}
