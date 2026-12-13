import 'dart:convert';

import 'checkout_urls.dart';

/// How the checkout page said it ended.
///
/// Every value is a *report* from the hosted page or its address bar. None of
/// them is proof of anything: only your own server knows, from the signed
/// webhook or a status call.
enum DivPayCheckoutStatus {
  /// The page reported that the link was paid: either the main frame started
  /// navigating to the `returnUrl` with `status=paid`, or the page posted a
  /// `payment_link_paid` message from the `payUrl`'s own origin.
  ///
  /// This is a signal to close the page and refresh the order from your own
  /// server. It is **not** proof of payment.
  paid,

  /// The main frame started navigating to the `returnUrl` or `cancelUrl` with
  /// `status=cancelled`. The link usually stays payable until it expires, so
  /// the customer can come back and pay.
  cancelled,

  /// The customer closed the page (close button or back) before either signal
  /// arrived. The outcome is unknown; ask your own server.
  dismissed,
}

/// What [DivPayCheckoutStatus] the checkout page reported, plus whatever
/// identifiers it handed over.
///
/// **Everything in here is untrusted.** The status and every id come from the
/// hosted page or from the address the WebView was asked to open, which is
/// the customer's device, not your server. The package checks what it can —
/// the page's origin, the link id, the `status` parameter, the frame — and
/// still cannot turn any of it into proof.
///
/// So: treat a [DivPayCheckoutStatus.paid] result as "close the screen and
/// ask my own server". Your server learns that the link was paid from the
/// signed DivPay webhook or from a status check. Never show "paid", release
/// goods, print a receipt or mark an order on this result alone, and never
/// pass [paymentId] or [linkId] to your backend as something that has been
/// verified.
class DivPayCheckoutResult {
  /// Creates a result. Apps normally receive one from `DivPayCheckout.open`
  /// rather than building it.
  const DivPayCheckoutResult({
    required this.status,
    this.linkId,
    this.paymentId,
    this.externalReference,
  });

  /// A result with no identifiers, used when the customer closed the page.
  const DivPayCheckoutResult.dismissed()
      : status = DivPayCheckoutStatus.dismissed,
        linkId = null,
        paymentId = null,
        externalReference = null;

  /// How the page reported the checkout ended. Untrusted, see the class doc.
  final DivPayCheckoutStatus status;

  /// The payment link's id as the page or the address gave it (`link_id`).
  /// Untrusted.
  final String? linkId;

  /// The payment's id as the page or the address gave it (`payment_id`).
  /// Untrusted, and present only on a reported-paid result.
  final String? paymentId;

  /// Your own order reference as the address gave it
  /// (`external_reference`). The `payment_link_paid` message does not carry
  /// it, so it is null when the result came from that message. Untrusted.
  final String? externalReference;

  /// True when the page *reported* [DivPayCheckoutStatus.paid].
  ///
  /// The name says reported on purpose: this is not proof of payment. Ask
  /// your own server before you show "paid" or release anything.
  bool get reportedPaid => status == DivPayCheckoutStatus.paid;

  @override
  String toString() => 'DivPayCheckoutResult(${status.name}, '
      'linkId: $linkId, paymentId: $paymentId, '
      'externalReference: $externalReference)';
}

/// The `type` of the message the hosted page posts when a link with a return
/// address is paid. The page posts other types too (for example `page_ready`),
/// which [divPayResultFromChannelMessage] ignores.
const String divPayPaidMessageType = 'payment_link_paid';

/// Reads the identifiers the hosted page adds to a return or cancel address
/// (`link_id`, `external_reference`, `payment_id`) and pairs them with
/// [status].
///
/// The values are whatever was in the address bar, so they are untrusted; see
/// [DivPayCheckoutResult].
///
/// Pure: no widgets, no I/O. Unknown or missing parameters come back null.
DivPayCheckoutResult divPayResultFromUri(Uri uri, DivPayCheckoutStatus status) {
  String? param(String name) {
    final value = uri.queryParameters[name];
    if (value == null || value.isEmpty) return null;
    return value;
  }

  return DivPayCheckoutResult(
    status: status,
    linkId: param('link_id'),
    paymentId: param('payment_id'),
    externalReference: param('external_reference'),
  );
}

/// Reads a message from the `PaymentChannel` JavaScript channel.
///
/// Returns a [DivPayCheckoutStatus.paid] result only when all of this holds:
///
/// * [message] is a JSON object whose `type` is [divPayPaidMessageType];
/// * [currentUrl] — the WebView's current main-frame address — has the same
///   origin (scheme, host, port) as [payUrl], so a page the checkout
///   navigated on to cannot claim a payment;
/// * if the message carries a `link_id` and [payUrl] has the `/pay/<id>`
///   shape, the two ids are equal, so a message cannot claim a different
///   link.
///
/// Anything else — another message type, a non-object, broken JSON, another
/// origin, another link — returns null and the caller keeps the page open,
/// silently.
///
/// A non-null result is still only a report; see [DivPayCheckoutResult].
///
/// Pure: no widgets, no I/O.
DivPayCheckoutResult? divPayResultFromChannelMessage(
  String message, {
  required Uri payUrl,
  required String? currentUrl,
}) {
  if (currentUrl == null) return null;
  final current = Uri.tryParse(currentUrl.trim());
  if (current == null || current.host.isEmpty) return null;
  if (!divPaySameOrigin(current, payUrl)) return null;

  Object? decoded;
  try {
    decoded = jsonDecode(message);
  } on FormatException {
    return null;
  }
  if (decoded is! Map<String, dynamic>) return null;
  final Map<String, dynamic> body = decoded;
  if (body['type'] != divPayPaidMessageType) return null;

  String? field(String name) {
    final raw = body[name];
    if (raw is! String || raw.isEmpty) return null;
    return raw;
  }

  final linkId = field('link_id');
  final expectedLinkId = divPayLinkIdFromPayUrl(payUrl);
  if (linkId != null &&
      expectedLinkId != null &&
      linkId.toLowerCase() != expectedLinkId.toLowerCase()) {
    return null;
  }

  return DivPayCheckoutResult(
    status: DivPayCheckoutStatus.paid,
    linkId: linkId,
    paymentId: field('payment_id'),
    externalReference: field('external_reference'),
  );
}
