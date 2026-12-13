import 'package:flutter/foundation.dart' show kDebugMode;

/// The hosts a `payUrl` may live on unless the app passes its own list.
///
/// A host is allowed when it equals an entry or is a subdomain of one, so
/// `pay.div-pay.com` and any other `div-pay.com` subdomain are allowed and
/// `evildiv-pay.com` is not.
const List<String> divPayDefaultAllowedPayHosts = <String>['div-pay.com'];

/// Hosts for which plain `http` is accepted, so a developer can point the app
/// at a checkout running on their own machine.
///
/// This only ever applies in a debug build ([kDebugMode]); a release build
/// requires `https` and a host from the allowlist.
const Set<String> divPayLoopbackHosts = {'localhost', '127.0.0.1', '::1'};

/// The query parameter the hosted page adds to the return and cancel
/// addresses to say how the checkout ended.
const String divPayStatusParameter = 'status';

/// What the WebView should do with a navigation it is about to start.
enum DivPayNavigationAction {
  /// Let the navigation happen.
  allow,

  /// Stop the navigation; the checkout stays open.
  block,

  /// Stop the navigation and end the checkout as paid (reported, not
  /// verified).
  finishPaid,

  /// Stop the navigation and end the checkout as cancelled.
  finishCancelled,
}

/// Lowercases [host], drops the brackets an IPv6 host is written with and
/// drops one trailing dot, so hosts can be compared.
///
/// Pure: no widgets, no I/O.
String divPayNormalizeHost(String host) {
  var value = host.trim().toLowerCase();
  if (value.endsWith('.')) {
    value = value.substring(0, value.length - 1);
  }
  if (value.startsWith('[') && value.endsWith(']')) {
    value = value.substring(1, value.length - 1);
  }
  return value;
}

/// Whether [host] is a loopback host, so plain `http` to it may be allowed in
/// a debug build.
///
/// Pure: no widgets, no I/O.
bool divPayIsLoopbackHost(String host) =>
    divPayLoopbackHosts.contains(divPayNormalizeHost(host));

/// Whether [host] equals an entry of [allowedHosts] or is a subdomain of one.
///
/// The comparison ignores case and requires a dot boundary, so
/// `pay.div-pay.com` matches `div-pay.com` while `evildiv-pay.com` does not.
///
/// Pure: no widgets, no I/O.
bool divPayHostIsAllowed(String host, List<String> allowedHosts) {
  final candidate = divPayNormalizeHost(host);
  if (candidate.isEmpty) return false;
  for (final allowed in allowedHosts) {
    var entry = divPayNormalizeHost(allowed);
    if (entry.startsWith('.')) entry = entry.substring(1);
    if (entry.isEmpty) continue;
    if (candidate == entry) return true;
    if (candidate.endsWith('.$entry')) return true;
  }
  return false;
}

/// Whether [uri] may be loaded in the checkout WebView as far as its scheme
/// goes: `https` to anywhere, or `http` to a loopback host in a debug build.
///
/// This says nothing about the `payUrl` allowlist — the page the checkout
/// starts on is checked with [divPayCheckPayUri]. Other https hosts have to
/// stay loadable, because the card fields and a bank's 3-D Secure page come
/// from somewhere else.
///
/// Pure: no widgets, no I/O. [allowLoopback] defaults to [kDebugMode] and is
/// a parameter so it can be tested both ways.
bool divPayIsAllowedCheckoutUrl(Uri uri, {bool allowLoopback = kDebugMode}) {
  final host = divPayNormalizeHost(uri.host);
  if (host.isEmpty) return false;
  final scheme = uri.scheme.toLowerCase();
  if (scheme == 'https') return true;
  return allowLoopback && scheme == 'http' && divPayIsLoopbackHost(host);
}

/// Whether [url] is `about:blank`, which a WebView navigates to by itself.
///
/// Pure: no widgets, no I/O.
bool divPayIsAboutBlank(String url) {
  final uri = Uri.tryParse(url.trim());
  if (uri == null) return false;
  if (uri.scheme.toLowerCase() != 'about') return false;
  final path = uri.path.toLowerCase();
  return path.isEmpty || path == 'blank';
}

/// Checks an already parsed `payUrl` and returns it.
///
/// The host must equal an entry of [allowedPayHosts] or be a subdomain of
/// one, and the scheme must be `https`. A loopback host ([divPayLoopbackHosts])
/// is accepted without being in the list, over `http` or `https`, but only
/// while [allowLoopback] is true — it defaults to [kDebugMode], so a release
/// build never accepts one.
///
/// Throws [ArgumentError] for anything else. Nothing is loaded before this
/// passes: the checkout WebView exposes a JavaScript channel, so an address
/// an attacker influenced must never reach it.
///
/// Pure: no widgets, no I/O.
Uri divPayCheckPayUri(
  Uri payUrl, {
  String name = 'payUrl',
  List<String> allowedPayHosts = divPayDefaultAllowedPayHosts,
  bool allowLoopback = kDebugMode,
}) {
  final host = divPayNormalizeHost(payUrl.host);
  if (host.isEmpty) {
    throw ArgumentError.value(
      payUrl.toString(),
      name,
      'must be an absolute URL with a scheme and a host',
    );
  }
  final loopback = allowLoopback && divPayIsLoopbackHost(host);
  if (!loopback && !divPayHostIsAllowed(host, allowedPayHosts)) {
    throw ArgumentError.value(
      payUrl.toString(),
      name,
      'host must be one of ${allowedPayHosts.join(', ')} or a subdomain of '
          'one (pass allowedPayHosts to change that)',
    );
  }
  final scheme = payUrl.scheme.toLowerCase();
  if (scheme != 'https' && !(loopback && scheme == 'http')) {
    throw ArgumentError.value(
      payUrl.toString(),
      name,
      'must be an https URL (http is allowed only for '
          '${divPayLoopbackHosts.join(', ')} in a debug build)',
    );
  }
  return payUrl;
}

/// Parses and checks a `payUrl`, with the rules of [divPayCheckPayUri].
///
/// Pure: no widgets, no I/O.
Uri divPayParsePayUrl(
  String payUrl, {
  String name = 'payUrl',
  List<String> allowedPayHosts = divPayDefaultAllowedPayHosts,
  bool allowLoopback = kDebugMode,
}) =>
    divPayCheckPayUri(
      _parseAbsolute(payUrl, name),
      name: name,
      allowedPayHosts: allowedPayHosts,
      allowLoopback: allowLoopback,
    );

/// Checks a `returnUrl` or `cancelUrl` and returns it parsed.
///
/// These are the shop's own addresses, so they are not held to the `payUrl`
/// allowlist, but they must be `https` — or `http` on a loopback host while
/// [allowLoopback] is true, which it is only in a debug build. Throws
/// [ArgumentError] otherwise.
///
/// Pure: no widgets, no I/O.
Uri divPayParseTargetUrl(
  String url,
  String name, {
  bool allowLoopback = kDebugMode,
}) {
  final uri = _parseAbsolute(url, name);
  if (!divPayIsAllowedCheckoutUrl(uri, allowLoopback: allowLoopback)) {
    throw ArgumentError.value(
      url,
      name,
      'must be an https URL (http is allowed only for '
          '${divPayLoopbackHosts.join(', ')} in a debug build)',
    );
  }
  return uri;
}

/// Whether [a] and [b] have the same origin: scheme, host and effective port.
///
/// Pure: no widgets, no I/O.
bool divPaySameOrigin(Uri a, Uri b) {
  if (a.scheme.toLowerCase() != b.scheme.toLowerCase()) return false;
  if (divPayNormalizeHost(a.host) != divPayNormalizeHost(b.host)) return false;
  return a.port == b.port;
}

/// The payment link's id from a `payUrl` of the `/pay/<id>` shape, or null
/// when the address does not have that shape.
///
/// Pure: no widgets, no I/O.
String? divPayLinkIdFromPayUrl(Uri payUrl) {
  final segments =
      payUrl.pathSegments.where((segment) => segment.isNotEmpty).toList();
  if (segments.length != 2) return null;
  if (segments.first.toLowerCase() != 'pay') return null;
  final id = segments[1].trim();
  return id.isEmpty ? null : id;
}

/// Whether a navigation to [candidate] is the shop's own [target] address —
/// the `return_url` or `cancel_url` the server put on the link.
///
/// Scheme, host, port and path must match; the query is ignored, because the
/// hosted page adds `link_id`, `external_reference`, `status` and
/// `payment_id` to it and the shop's own parameters stay. Scheme and host are
/// compared without case, the port is the effective one (so `https://x` and
/// `https://x:443` match), and one trailing slash on the path is ignored (so
/// `/done` and `/done/` match).
///
/// Matching the address is not by itself an outcome: the `status` parameter
/// decides, see [divPayDecideNavigation].
///
/// Pure: no widgets, no I/O.
bool divPayUriMatchesTarget(Uri candidate, Uri target) {
  if (!divPaySameOrigin(candidate, target)) return false;
  return _normalizedPath(candidate) == _normalizedPath(target);
}

/// [divPayUriMatchesTarget] for a URL string. A string that is not an
/// absolute URL never matches.
bool divPayUrlMatchesTarget(String candidate, Uri target) {
  final uri = Uri.tryParse(candidate.trim());
  if (uri == null || !uri.hasScheme || uri.host.isEmpty) return false;
  return divPayUriMatchesTarget(uri, target);
}

/// Decides what to do with a navigation the WebView is about to start.
///
/// [isMainFrame] must be the navigation request's own flag. A sub-frame
/// navigation is always [DivPayNavigationAction.allow]: the card fields are
/// iframes on the processor's domain, and a sub-frame must never end the
/// checkout.
///
/// For the main frame:
///
/// * `about:blank` is allowed.
/// * An address matching `returnUrl` or `cancelUrl` (scheme, host, port,
///   path) is decided by its `status` parameter: `paid` gives
///   [DivPayNavigationAction.finishPaid], `cancelled` gives
///   [DivPayNavigationAction.finishCancelled]. Any other value, or none,
///   finishes nothing and is treated like any other address — so `returnUrl`
///   and `cancelUrl` may be the same address.
/// * Anything else is allowed when [divPayIsAllowedCheckoutUrl] accepts it
///   (`https` anywhere, for the processor's pages and 3-D Secure), and
///   [DivPayNavigationAction.block]ed otherwise — `javascript:`, `data:`,
///   `file:`, `intent:` and plain `http` included.
///
/// A finished checkout is a *reported* outcome read off the address bar, not
/// proof of payment.
///
/// Pure: no widgets, no I/O.
DivPayNavigationAction divPayDecideNavigation({
  required String url,
  required bool isMainFrame,
  required Uri returnUrl,
  Uri? cancelUrl,
  bool allowLoopback = kDebugMode,
}) {
  if (!isMainFrame) return DivPayNavigationAction.allow;
  final trimmed = url.trim();
  if (divPayIsAboutBlank(trimmed)) return DivPayNavigationAction.allow;
  final uri = Uri.tryParse(trimmed);
  if (uri == null) return DivPayNavigationAction.block;

  final isTarget = divPayUriMatchesTarget(uri, returnUrl) ||
      (cancelUrl != null && divPayUriMatchesTarget(uri, cancelUrl));
  if (isTarget) {
    switch (uri.queryParameters[divPayStatusParameter]?.trim().toLowerCase()) {
      case 'paid':
        return DivPayNavigationAction.finishPaid;
      case 'cancelled':
        return DivPayNavigationAction.finishCancelled;
    }
  }

  return divPayIsAllowedCheckoutUrl(uri, allowLoopback: allowLoopback)
      ? DivPayNavigationAction.allow
      : DivPayNavigationAction.block;
}

Uri _parseAbsolute(String value, String name) {
  if (value.trim().isEmpty) {
    throw ArgumentError.value(value, name, 'must not be empty');
  }
  final uri = Uri.tryParse(value.trim());
  if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
    throw ArgumentError.value(
      value,
      name,
      'must be an absolute URL with a scheme and a host',
    );
  }
  return uri;
}

String _normalizedPath(Uri uri) {
  final path = uri.path.isEmpty ? '/' : uri.path;
  if (path.length > 1 && path.endsWith('/')) {
    return path.substring(0, path.length - 1);
  }
  return path;
}
