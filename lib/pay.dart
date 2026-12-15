import 'package:barq_shared/barq_shared.dart';
import 'package:flutter/material.dart';

/// A completed trip that was to be paid online and is not yet.
class PayView extends StatelessWidget {
  const PayView({super.key, required this.session, required this.trip, required this.onChanged});

  final Session session;
  final Map<String, dynamic> trip;
  final Future<void> Function() onChanged;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(Icons.credit_card, size: 56),
            Text(s.payTitle, textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleLarge),
            Text(
              money(trip['fare'], '${trip['currency']}'),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.displaySmall,
            ),
            Text(
              '${trip['driverName'] ?? ''} · ${paymentName(context, trip['paymentMethod'])}',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            Text(s.payHelp, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            ActionButton(
              label: s.payNow,
              onPressed: () async {
                try {
                  final answer =
                      await session.api.post('/api/customer/trips/${trip['tripId']}/pay') as Map<String, dynamic>;
                  await openLink(Uri.parse('${answer['url']}'));
                } finally {
                  await onChanged();
                }
              },
            ),
            const SizedBox(height: 8),
            ActionButton(label: s.checkPayment, outlined: true, onPressed: onChanged),
          ],
        ),
      ),
    );
  }
}
