import 'package:barq_shared/barq_shared.dart';
import 'package:flutter/material.dart';

import 'payment_sheet.dart';

/// A completed trip that was to be paid online and is not yet.
class PayView extends StatefulWidget {
  const PayView({super.key, required this.session, required this.trip, required this.onChanged});

  final Session session;
  final Map<String, dynamic> trip;
  final Future<void> Function() onChanged;

  @override
  State<PayView> createState() => _PayViewState();
}

class _PayViewState extends State<PayView> {
  Future<void> _pay() async {
    final navigator = Navigator.of(context, rootNavigator: true);
    final s = S.of(context);
    try {
      final answer =
          await widget.session.api.post('/api/customer/trips/${widget.trip['tripId']}/pay') as Map<String, dynamic>;
      final url = Uri.parse('${answer['url']}');
      if (!paymentSheetSupported) {
        await openLink(url);
        return;
      }
      if (!mounted) return;
      final reached = await showPaymentSheet(context, url);
      if (reached) {
        // The provider has sent the customer back; only the server says whether it was paid, so ask until it does.
        for (var i = 0; i < 8; i++) {
          await widget.onChanged();
          if (!mounted) {
            if (navigator.context.mounted) {
              // The navigator outlives this screen, which is why it was taken before the wait.
              // ignore: use_build_context_synchronously
              showToast(navigator.context, icon: Icons.check_circle, text: s.paymentReceived);
            }
            return;
          }
          await Future<void>.delayed(const Duration(milliseconds: 1500));
        }
      }
    } finally {
      if (mounted) await widget.onChanged();
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final trip = widget.trip;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Icon(Icons.credit_card, size: 56, color: Theme.of(context).colorScheme.primary),
            Text(s.payTitle, textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleLarge),
            Text(
              money(trip['fare'], '${trip['currency']}'),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.displaySmall,
            ),
            Text('${trip['driverName'] ?? ''}', textAlign: TextAlign.center),
            const SizedBox(height: 8),
            Center(
              child: Chip(
                avatar: Icon(paymentIcon(trip['paymentMethod']), size: 18),
                label: Text(paymentName(context, trip['paymentMethod'])),
              ),
            ),
            const SizedBox(height: 12),
            Text(s.payHelp, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            ActionButton(label: s.payNow, onPressed: _pay),
            const SizedBox(height: 8),
            ActionButton(label: s.checkPayment, outlined: true, onPressed: widget.onChanged),
          ],
        ),
      ),
    );
  }
}
