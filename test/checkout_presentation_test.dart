import 'package:divpay_flutter/divpay_flutter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

import 'fake_webview.dart';

const payUrl = 'https://pay.div-pay.com/pay/link_1';
const returnUrl = 'https://shop.example.com/return';
const cancelUrl = 'https://shop.example.com/cancel';

typedef Opener = Future<DivPayCheckoutResult> Function(BuildContext context);

Future<DivPayCheckoutResult> openSheet(BuildContext context) =>
    DivPayCheckout.open(
      context,
      payUrl: payUrl,
      returnUrl: returnUrl,
      cancelUrl: cancelUrl,
      presentation: DivPayPresentation.sheet,
    );

void main() {
  late FakeWebViewPlatform web;
  DivPayCheckoutResult? result;
  var results = 0;

  setUp(() {
    web = FakeWebViewPlatform.install();
    result = null;
    results = 0;
  });

  /// Shows an app page with a button, presses it, and waits for the checkout.
  Future<void> open(WidgetTester tester, Opener opener) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result = await opener(context);
                results++;
              },
              child: const Text('the app'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('the app'));
    await tester.pump();
    // Not pumpAndSettle: the loading bar never settles.
    await tester.pump(const Duration(milliseconds: 500));
  }

  Future<void> finish(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
  }

  final sheet = find.byType(DivPayCheckoutSheet);
  final page = find.byType(DivPayCheckoutPage);
  Offset handle(WidgetTester tester) =>
      tester.getTopLeft(sheet) + Offset(tester.getSize(sheet).width / 2, 12);

  group('defaults', () {
    testWidgets('full screen with the title bar, as before 0.3.0',
        (tester) async {
      await open(
        tester,
        (c) => DivPayCheckout.open(c, payUrl: payUrl, returnUrl: returnUrl),
      );
      expect(sheet, findsNothing);
      expect(find.byType(AppBar), findsOneWidget);
      expect(find.text('Payment'), findsOneWidget);
      expect(tester.getSize(page), const Size(800, 600));
      expect(web.loaded, [Uri.parse(payUrl)]);
      await tester.tap(find.byTooltip('Close'));
      await finish(tester);
      expect(result!.status, DivPayCheckoutStatus.dismissed);
    });

    testWidgets('the sheet: 80%, at the bottom, with a handle and no title bar',
        (tester) async {
      await open(tester, openSheet);
      expect(find.byType(AppBar), findsNothing);
      expect(tester.getSize(sheet).height, 600 * 0.8);
      expect(tester.getBottomLeft(sheet).dy, 600);
      final widget = tester.widget<DivPayCheckoutSheet>(sheet);
      expect(widget.enableDragToClose, isTrue);
      expect(widget.style, const DivPaySheetStyle());
      expect(widget.style.backgroundColor, Colors.white);
      expect(widget.style.handleColor, Colors.black26);
      expect(widget.style.cornerRadius, 20);
      final barrier = tester.widgetList<ModalBarrier>(
        find.byType(ModalBarrier),
      );
      expect(barrier.last.color, Colors.black54);
      expect(web.loaded, [Uri.parse(payUrl)]);
    });

    test('the page shows its title bar', () {
      final page = DivPayCheckoutPage(
        payUrl: Uri.parse(payUrl),
        returnUrl: Uri.parse(returnUrl),
      );
      expect(page.showTitleBar, isTrue);
    });
  });

  group('showTitleBar', () {
    testWidgets('false: no AppBar, and the page stays below the status bar',
        (tester) async {
      tester.view.padding = const FakeViewPadding(top: 90);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: DivPayCheckoutPage(
            payUrl: Uri.parse(payUrl),
            returnUrl: Uri.parse(returnUrl),
            showTitleBar: false,
          ),
        ),
      );
      expect(find.byType(AppBar), findsNothing);
      expect(find.byTooltip('Close'), findsNothing);
      expect(
        tester.getTopLeft(find.byKey(const Key('fake-webview'))).dy,
        90 / tester.view.devicePixelRatio,
      );
    });

    testWidgets('can be asked for in the sheet', (tester) async {
      await open(
        tester,
        (c) => DivPayCheckout.open(
          c,
          payUrl: payUrl,
          returnUrl: returnUrl,
          title: 'Pay the shop',
          presentation: DivPayPresentation.sheet,
          showTitleBar: true,
        ),
      );
      expect(find.text('Pay the shop'), findsOneWidget);
      await tester.tap(find.byTooltip('Close'));
      await finish(tester);
      expect(result!.status, DivPayCheckoutStatus.dismissed);
    });
  });

  group('closing the sheet by hand is dismissed', () {
    Future<void> expectDismissed(WidgetTester tester) async {
      await finish(tester);
      expect(sheet, findsNothing);
      expect(result!.status, DivPayCheckoutStatus.dismissed);
      expect(find.text('the app'), findsOneWidget);
    }

    testWidgets('dragging the handle past half way', (tester) async {
      await open(tester, openSheet);
      await tester.timedDragFrom(
        handle(tester),
        const Offset(0, 300),
        const Duration(seconds: 2),
      );
      await expectDismissed(tester);
    });

    testWidgets('flinging the handle down', (tester) async {
      await open(tester, openSheet);
      await tester.flingFrom(handle(tester), const Offset(0, 100), 1500);
      await expectDismissed(tester);
    });

    testWidgets('tapping the dimmed app', (tester) async {
      await open(tester, openSheet);
      await tester.tapAt(const Offset(400, 40));
      await expectDismissed(tester);
    });

    testWidgets('going back', (tester) async {
      await open(tester, openSheet);
      await tester.binding.handlePopRoute();
      await expectDismissed(tester);
    });

    testWidgets('the handle, with a screen reader', (tester) async {
      final semantics = tester.ensureSemantics();
      await open(tester, openSheet);
      final close = find.bySemanticsLabel('Close');
      expect(close, findsOneWidget);
      tester.semantics.tap(find.semantics.byLabel('Close'));
      await expectDismissed(tester);
      semantics.dispose();
    });
  });

  group('dragging', () {
    testWidgets('a short drag of the handle follows it, then springs back',
        (tester) async {
      await open(tester, openSheet);
      final top = tester.getTopLeft(page).dy;
      final gesture = await tester.startGesture(handle(tester));
      for (var i = 0; i < 10; i++) {
        await gesture.moveBy(const Offset(0, 10));
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(tester.getTopLeft(page).dy, greaterThan(top + 50));
      await tester.pump(const Duration(milliseconds: 500));
      await gesture.up();
      await finish(tester);
      expect(tester.getTopLeft(page).dy, top);
      expect(results, 0);
    });

    testWidgets('dragging on the page goes to the page, not the sheet',
        (tester) async {
      await open(tester, openSheet);
      final top = tester.getTopLeft(page).dy;
      await tester.flingFrom(
        tester.getTopLeft(page) + const Offset(400, 20),
        const Offset(0, 350),
        2000,
      );
      await finish(tester);
      expect(web.pageDrags, 1);
      expect(tester.getTopLeft(page).dy, top);
      expect(results, 0);
    });

    testWidgets('off: the handle does nothing, outside and Back still close',
        (tester) async {
      Future<DivPayCheckoutResult> opener(BuildContext c) =>
          DivPayCheckout.open(
            c,
            payUrl: payUrl,
            returnUrl: returnUrl,
            presentation: DivPayPresentation.sheet,
            enableDragToClose: false,
          );
      await open(tester, opener);
      await tester.flingFrom(handle(tester), const Offset(0, 300), 2000);
      await finish(tester);
      expect(results, 0);
      expect(sheet, findsOneWidget);
      await tester.tapAt(const Offset(400, 40));
      await finish(tester);
      expect(result!.status, DivPayCheckoutStatus.dismissed);

      await open(tester, opener);
      await tester.binding.handlePopRoute();
      await finish(tester);
      expect(results, 2);
      expect(result!.status, DivPayCheckoutStatus.dismissed);
    });
  });

  group('the page ends the sheet', () {
    testWidgets('paid, with the ids', (tester) async {
      await open(tester, openSheet);
      final decision = await web.navigate(
        '$returnUrl?status=paid&link_id=link_1&payment_id=pay_1',
      );
      await finish(tester);
      expect(decision, NavigationDecision.prevent);
      expect(sheet, findsNothing);
      expect(result!.status, DivPayCheckoutStatus.paid);
      expect(result!.paymentId, 'pay_1');
    });

    testWidgets('cancelled', (tester) async {
      await open(tester, openSheet);
      await web.navigate('$cancelUrl?status=cancelled');
      await finish(tester);
      expect(result!.status, DivPayCheckoutStatus.cancelled);
    });

    testWidgets('never from a sub-frame, and other schemes stay blocked',
        (tester) async {
      await open(tester, openSheet);
      await web.navigate('$returnUrl?status=paid', mainFrame: false);
      expect(
        await web.navigate('intent://pay'),
        NavigationDecision.prevent,
      );
      await finish(tester);
      expect(results, 0);
      expect(sheet, findsOneWidget);
    });

    testWidgets('a late outcome while it slides out leaves the app alone',
        (tester) async {
      await open(tester, openSheet);
      await tester.tapAt(const Offset(400, 40));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(sheet, findsOneWidget);
      await web.navigate('$returnUrl?status=paid');
      await finish(tester);
      expect(result!.status, DivPayCheckoutStatus.dismissed);
      expect(find.text('the app'), findsOneWidget);
    });
  });

  group('options', () {
    testWidgets('height and style are used', (tester) async {
      const style = DivPaySheetStyle(
        backgroundColor: Color(0xFF102030),
        handleColor: Color(0xFFAABBCC),
        cornerRadius: 8,
      );
      await open(
        tester,
        (c) => DivPayCheckout.open(
          c,
          payUrl: payUrl,
          returnUrl: returnUrl,
          presentation: DivPayPresentation.sheet,
          sheetHeightFactor: 0.6,
          sheetStyle: style,
        ),
      );
      expect(tester.getSize(sheet).height, closeTo(600 * 0.6, 0.01));
      final surface = tester.widget<Material>(
        find.descendant(of: sheet, matching: find.byType(Material)).first,
      );
      expect(surface.color, style.backgroundColor);
      expect(
        surface.borderRadius,
        const BorderRadius.vertical(top: Radius.circular(8)),
      );
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is Container &&
              w.decoration is BoxDecoration &&
              (w.decoration! as BoxDecoration).color == style.handleColor,
        ),
        findsOneWidget,
      );
    });

    testWidgets('full height stops below the status bar', (tester) async {
      tester.view.padding = const FakeViewPadding(top: 90);
      addTearDown(tester.view.reset);
      await open(
        tester,
        (c) => DivPayCheckout.open(
          c,
          payUrl: payUrl,
          returnUrl: returnUrl,
          presentation: DivPayPresentation.sheet,
          sheetHeightFactor: 1,
        ),
      );
      expect(tester.getTopLeft(sheet).dy, 90 / tester.view.devicePixelRatio);
    });

    test('a height from 0.5 to 1.0 is accepted and nothing else', () {
      for (final ok in [0.5, 0.8, 1.0]) {
        expect(divPayCheckSheetHeightFactor(ok), ok);
      }
      for (final bad in [0.49, 1.01, 0.0, -1.0, double.nan, double.infinity]) {
        expect(
          () => divPayCheckSheetHeightFactor(bad),
          throwsArgumentError,
          reason: '$bad',
        );
      }
    });

    testWidgets('a bad height or pay address opens nothing', (tester) async {
      late BuildContext context;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (c) {
              context = c;
              return const SizedBox();
            },
          ),
        ),
      );
      for (final (url, factor) in [
        (payUrl, 0.3),
        ('https://evil.example.com/pay/link_1', 0.8),
        ('http://pay.div-pay.com/pay/link_1', 0.8),
      ]) {
        expect(
          () => DivPayCheckout.open(
            context,
            payUrl: url,
            returnUrl: returnUrl,
            presentation: DivPayPresentation.sheet,
            sheetHeightFactor: factor,
          ),
          throwsArgumentError,
        );
      }
      await tester.pump();
      expect(sheet, findsNothing);
      expect(web.loaded, isEmpty);
    });
  });
}
