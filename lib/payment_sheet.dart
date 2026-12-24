import 'package:barq_shared/barq_shared.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// Whether the payment page can be shown inside the app: on the phone, yes; elsewhere it opens in the browser.
bool get paymentSheetSupported =>
    !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

/// Where the provider sends the customer's browser when it is done, whatever the result: `/api/payments/return/<ref>`.
bool isPaymentReturn(Uri uri) => uri.path.contains('/api/payments/return/');

/// The provider's payment page in a sheet over the pay screen, so the customer stays in the app. True when the page
/// reached the return address and the sheet closed itself; false when it was closed by hand.
///
/// The sheet only shows the page. Whether the trip is paid is decided by the server, which the pay screen asks afterwards.
Future<bool> showPaymentSheet(BuildContext context, Uri url) async {
  final reached = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    // Dragging would fight with scrolling the page.
    enableDrag: false,
    isDismissible: false,
    builder: (_) => FractionallySizedBox(heightFactor: 0.94, child: _PaymentSheet(url: url)),
  );
  return reached ?? false;
}

class _PaymentSheet extends StatefulWidget {
  const _PaymentSheet({required this.url});

  final Uri url;

  @override
  State<_PaymentSheet> createState() => _PaymentSheetState();
}

class _PaymentSheetState extends State<_PaymentSheet> {
  late final WebViewController _controller;
  bool _loading = true;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(NavigationDelegate(onPageFinished: _finished, onNavigationRequest: _navigate))
      ..loadRequest(widget.url);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // No white flash in the dark theme before the page draws.
    _controller.setBackgroundColor(Theme.of(context).colorScheme.surface);
  }

  void _finished(String _) {
    if (mounted) setState(() => _loading = false);
  }

  void _reached() {
    if (_done || !mounted) return;
    _done = true;
    Navigator.of(context).pop(true);
  }

  Future<NavigationDecision> _navigate(NavigationRequest request) async {
    final uri = Uri.tryParse(request.url);
    if (uri == null) return NavigationDecision.navigate;
    if (isPaymentReturn(uri)) {
      _reached();
      return NavigationDecision.prevent;
    }
    // A bank or wallet app link cannot load here: hand it to the phone.
    if (!const ['http', 'https', 'about', 'data'].contains(uri.scheme)) {
      await openLink(uri);
      return NavigationDecision.prevent;
    }
    return NavigationDecision.navigate;
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Padding(
      // Keeps the field being typed in above the keyboard.
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 8, 4),
            child: Row(
              children: [
                Icon(Icons.lock_outline, size: 18, color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 8),
                Expanded(child: Text(s.paymentSheetTitle, style: Theme.of(context).textTheme.titleMedium)),
                IconButton(
                  icon: const Icon(Icons.close),
                  tooltip: s.close,
                  onPressed: () => Navigator.of(context).pop(false),
                ),
              ],
            ),
          ),
          if (_loading) const LinearProgressIndicator(minHeight: 2),
          Expanded(child: WebViewWidget(controller: _controller)),
        ],
      ),
    );
  }
}
