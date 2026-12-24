import 'package:barq_customer/pay.dart';
import 'package:barq_customer/payment_sheet.dart';
import 'package:barq_shared/barq_shared.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

/// The addresses the sheet asked the web view to open, and the delegate's way of telling it a page is being left.
final opened = <Uri>[];
NavigationRequestCallback? navigate;

class _Platform extends WebViewPlatform {
  @override
  PlatformWebViewController createPlatformWebViewController(PlatformWebViewControllerCreationParams params) =>
      _Controller(params);

  @override
  PlatformNavigationDelegate createPlatformNavigationDelegate(PlatformNavigationDelegateCreationParams params) =>
      _Delegate(params);

  @override
  PlatformWebViewWidget createPlatformWebViewWidget(PlatformWebViewWidgetCreationParams params) => _View(params);
}

class _Controller extends PlatformWebViewController {
  _Controller(super.params) : super.implementation();

  @override
  Future<void> setJavaScriptMode(JavaScriptMode mode) async {}

  @override
  Future<void> setBackgroundColor(Color color) async {}

  @override
  Future<void> setPlatformNavigationDelegate(PlatformNavigationDelegate handler) async {}

  @override
  Future<void> loadRequest(LoadRequestParams params) async => opened.add(params.uri);
}

class _Delegate extends PlatformNavigationDelegate {
  _Delegate(super.params) : super.implementation();

  @override
  Future<void> setOnPageFinished(PageEventCallback callback) async {}

  @override
  Future<void> setOnNavigationRequest(NavigationRequestCallback callback) async => navigate = callback;
}

class _View extends PlatformWebViewWidget {
  _View(super.params) : super.implementation();

  @override
  Widget build(BuildContext context) => const Text('provider page');
}

class _Api extends Api {
  _Api() : super('http://x');

  @override
  Future<dynamic> post(String path, [Object? body, Map<String, String>? headers]) async => {
    'url': 'https://pay.example/session',
    'reference': 'r1',
  };
}

// The pay screen shows the web view only on a phone.
final phone = TargetPlatformVariant.only(TargetPlatform.android);

void main() {
  var changed = 0;

  setUp(() {
    WebViewPlatform.instance = _Platform();
    opened.clear();
    navigate = null;
    changed = 0;
  });

  Future<void> open(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: S.localizationsDelegates,
        supportedLocales: S.supportedLocales,
        theme: barqTheme(BarqKind.client, Brightness.dark),
        home: Scaffold(
          body: PayView(
            session: Session(AppKind.customer, api: _Api()),
            trip: const {'tripId': 1, 'fare': 35, 'currency': 'SAR', 'paymentMethod': 'stripe', 'driverName': 'Omar'},
            onChanged: () async => changed++,
          ),
        ),
      ),
    );
    await tester.tap(find.text('Pay now'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Payment'), findsOneWidget);
    expect(opened.single, Uri.parse('https://pay.example/session'));
  }

  test('the return address is recognised wherever the server is', () {
    expect(isPaymentReturn(Uri.parse('https://pay.example.com/api/payments/return/abc123')), isTrue);
    expect(isPaymentReturn(Uri.parse('http://10.0.2.2:8084/api/payments/return/abc123?x=1')), isTrue);
    expect(isPaymentReturn(Uri.parse('https://pay.example/session')), isFalse);
  });

  testWidgets('pay now opens the payment page in a sheet', (tester) async {
    await open(tester);
    expect(find.byIcon(Icons.close), findsOneWidget);
  }, variant: phone);

  testWidgets('the sheet closes by itself at the return address and the trip is asked again', (tester) async {
    await open(tester);
    final before = changed;
    final decision = await navigate!(
      const NavigationRequest(url: 'http://10.0.2.2:8084/api/payments/return/r1', isMainFrame: true),
    );
    expect(decision, NavigationDecision.prevent);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Payment'), findsNothing);
    expect(changed, greaterThan(before));
    // Nothing says it is paid until the server does: the screen is still the pay screen, asking again.
    // (its button shows a spinner while it asks)
    expect(find.byType(PayView), findsOneWidget);
    await tester.pump(const Duration(seconds: 15));
  }, variant: phone);

  testWidgets('other pages load in the sheet', (tester) async {
    await open(tester);
    final decision = await navigate!(const NavigationRequest(url: 'https://pay.example/3ds', isMainFrame: true));
    expect(decision, NavigationDecision.navigate);
    expect(find.text('Payment'), findsOneWidget);
  }, variant: phone);

  testWidgets('closing the sheet by hand pays nothing and goes back to the pay screen', (tester) async {
    await open(tester);
    await tester.tap(find.byIcon(Icons.close));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Payment'), findsNothing);
    expect(find.text('Pay now'), findsOneWidget);
    expect(find.text('Payment received. Thank you.'), findsNothing);
  }, variant: phone);
}
