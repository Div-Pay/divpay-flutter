import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

/// A WebView that loads nothing: it records what it was asked to load and
/// lets a test play the part of the page.
class FakeWebViewPlatform extends WebViewPlatform {
  /// Puts a fresh fake behind `webview_flutter` and returns it.
  static FakeWebViewPlatform install() {
    final platform = FakeWebViewPlatform();
    WebViewPlatform.instance = platform;
    return platform;
  }

  final List<Uri> loaded = [];
  FakeNavigationDelegate? delegate;
  JavaScriptChannelParams? channel;

  /// How many drags the page itself received.
  int pageDrags = 0;

  /// The page starts going to [url]; completes with whether it may.
  Future<NavigationDecision> navigate(String url, {bool mainFrame = true}) =>
      Future.value(
        delegate!.onNavigationRequest!(
          NavigationRequest(url: url, isMainFrame: mainFrame),
        ),
      );

  @override
  PlatformWebViewController createPlatformWebViewController(
    PlatformWebViewControllerCreationParams params,
  ) =>
      _FakeController(params, this);

  @override
  PlatformNavigationDelegate createPlatformNavigationDelegate(
    PlatformNavigationDelegateCreationParams params,
  ) =>
      delegate = FakeNavigationDelegate(params);

  @override
  PlatformWebViewWidget createPlatformWebViewWidget(
    PlatformWebViewWidgetCreationParams params,
  ) =>
      _FakeWidget(params, this);
}

class _FakeController extends PlatformWebViewController {
  _FakeController(super.params, this.platform) : super.implementation();

  final FakeWebViewPlatform platform;

  @override
  Future<void> setJavaScriptMode(JavaScriptMode javaScriptMode) async {}

  @override
  Future<void> setBackgroundColor(Color color) async {}

  @override
  Future<void> addJavaScriptChannel(JavaScriptChannelParams params) async =>
      platform.channel = params;

  @override
  Future<void> setPlatformNavigationDelegate(
    PlatformNavigationDelegate handler,
  ) async {}

  @override
  Future<void> loadRequest(LoadRequestParams params) async =>
      platform.loaded.add(params.uri);

  @override
  Future<String?> currentUrl() async => platform.loaded.last.toString();
}

class FakeNavigationDelegate extends PlatformNavigationDelegate {
  FakeNavigationDelegate(super.params) : super.implementation();

  NavigationRequestCallback? onNavigationRequest;

  @override
  Future<void> setOnNavigationRequest(
    NavigationRequestCallback onNavigationRequest,
  ) async =>
      this.onNavigationRequest = onNavigationRequest;

  @override
  Future<void> setOnPageStarted(PageEventCallback onPageStarted) async {}

  @override
  Future<void> setOnPageFinished(PageEventCallback onPageFinished) async {}

  @override
  Future<void> setOnUrlChange(UrlChangeCallback onUrlChange) async {}

  @override
  Future<void> setOnWebResourceError(
    WebResourceErrorCallback onWebResourceError,
  ) async {}
}

/// Stands where the native view would. Like a native view without gesture
/// recognizers of its own, it gets a drag only when nothing above it in the
/// tree takes it, which is what an [EagerGestureRecognizer]-free
/// `AndroidView` does.
class _FakeWidget extends PlatformWebViewWidget {
  _FakeWidget(super.params, this.platform) : super.implementation();

  final FakeWebViewPlatform platform;

  @override
  Widget build(BuildContext context) => RawGestureDetector(
        behavior: HitTestBehavior.opaque,
        gestures: {
          _LastResortRecognizer:
              GestureRecognizerFactoryWithHandlers<_LastResortRecognizer>(
            () => _LastResortRecognizer(() => platform.pageDrags++),
            (_) {},
          ),
        },
        child: const SizedBox.expand(key: Key('fake-webview')),
      );
}

class _LastResortRecognizer extends OneSequenceGestureRecognizer {
  _LastResortRecognizer(this.onWon);

  final VoidCallback onWon;

  @override
  void acceptGesture(int pointer) => onWon();

  @override
  void didStopTrackingLastPointer(int pointer) {}

  @override
  void handleEvent(PointerEvent event) => stopTrackingIfPointerNoLongerDown(
        event,
      );

  @override
  String get debugDescription => 'fake webview';
}
