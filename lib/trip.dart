import 'package:barq_shared/barq_shared.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import 'home.dart';

class TripView extends StatelessWidget {
  const TripView({
    super.key,
    required this.session,
    required this.trip,
    required this.onChanged,
    required this.onCancel,
  });

  final Session session;
  final Map<String, dynamic> trip;
  final Future<void> Function() onChanged;
  final VoidCallback onCancel;

  Future<void> _share(BuildContext context) async {
    try {
      final answer =
          await session.api.post('/api/customer/trips/${trip['id']}/share')
              as Map<String, dynamic>;
      if (!context.mounted) return;
      await SharePlus.instance.share(
        ShareParams(text: S.of(context).shareTripMessage('${answer['url']}')),
      );
    } on ApiException catch (e) {
      if (context.mounted) await showMessage(context, errorText(context, e));
    }
  }

  Future<void> _sos(BuildContext context) async {
    final s = S.of(context);
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(s.sosConfirmTitle),
        content: Text(s.sosConfirmBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(s.cancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: Text(s.sosSend),
          ),
        ],
      ),
    );
    if (sure != true || !context.mounted) return;
    try {
      // Without a fix the alert still goes, just without a position.
      final here = await currentLocation();
      await session.api.post(
        '/api/customer/trips/${trip['id']}/sos',
        here == null ? null : {'lat': here.latitude, 'lng': here.longitude},
      );
      if (context.mounted) await showMessage(context, s.sosSent);
    } on ApiException catch (e) {
      if (context.mounted) await showMessage(context, errorText(context, e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final status = trip['status'];
    final beforeStart = status != 'IN_PROGRESS';
    final running = status != 'COMPLETED' && status != 'CANCELLED';
    // A ride's code is used at the start, a parcel's at delivery.
    final parcel = trip['service'] == 'PARCEL';
    return Column(
      children: [
        Expanded(
          child: Stack(
            children: [
              MapView(
                appId: appId,
                pickup: point(trip, 'pickup'),
                dropoff: point(trip, 'dropoff'),
                stopMarks: stopsOf(trip),
                driver: trip['driverLat'] == null
                    ? null
                    : point(trip, 'driver'),
                parcel: parcel,
                bottomCovered: context.tokens.sheetRadius,
              ),
              // The sheet's rounded top edge, drawn over the foot of the map.
              PositionedDirectional(
                bottom: 0,
                start: 0,
                end: 0,
                height: context.tokens.sheetRadius,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surface,
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(context.tokens.sheetRadius),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        ColoredBox(
          color: Theme.of(context).colorScheme.surface,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.6,
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      // The driver is on the move: the live colour.
                      if (status == 'DRIVER_EN_ROUTE' ||
                          status == 'IN_PROGRESS') ...[
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: context.tokens.spark,
                            shape: BoxShape.circle,
                          ),
                          child: const SizedBox.square(dimension: 10),
                        ),
                        const SizedBox(width: 8),
                      ],
                      Flexible(
                        child: Text(
                          tripStatus(context, status, parcel: parcel),
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                    ],
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        money(trip['fare'], '${trip['currency']}'),
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const Text('  ·  '),
                      Flexible(child: PaymentLabel(trip['paymentMethod'])),
                    ],
                  ),
                  if ((beforeStart || parcel) && trip['startCode'] != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      parcel ? s.deliveryCodeHelp : s.startCodeHelp,
                      textAlign: TextAlign.center,
                    ),
                    Text(
                      '${trip['startCode']}',
                      textAlign: TextAlign.center,
                      textDirection: TextDirection.ltr,
                      style: Theme.of(
                        context,
                      ).textTheme.displaySmall?.copyWith(letterSpacing: 12),
                    ),
                  ],
                  for (final stop
                      in ((trip['stops'] as List?) ?? const [])
                          .cast<Map<String, dynamic>>())
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: stop['reachedAt'] != null
                          ? Icon(
                              Icons.check_circle,
                              color: context.tokens.spark,
                            )
                          : const Icon(Icons.radio_button_unchecked),
                      title: Text(
                        '${s.stopLabel('${(stop['position'] as num?)?.toInt() ?? 0}')}'
                        '${stop['address'] == null ? '' : ' · ${stop['address']}'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: stop['reachedAt'] != null
                          ? Text(s.stopReached)
                          : null,
                    ),
                  ListTile(
                    leading: const CircleAvatar(child: Icon(Icons.person)),
                    title: Text(
                      '${trip['driverName'] ?? ''}  ${stars(trip['otherRating'])}',
                    ),
                    subtitle: Text(vehicleLine(trip)),
                    trailing: IconButton.filledTonal(
                      tooltip: s.call,
                      icon: const Icon(Icons.call),
                      onPressed: () => openLink(
                        Uri(scheme: 'tel', path: '${trip['driverPhone']}'),
                      ),
                    ),
                  ),
                  if (running) ...[
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => _share(context),
                            icon: const Icon(Icons.ios_share),
                            label: Text(s.shareTrip),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: Theme.of(
                                context,
                              ).colorScheme.error,
                              foregroundColor: Theme.of(
                                context,
                              ).colorScheme.onError,
                            ),
                            onPressed: () => _sos(context),
                            icon: const Icon(Icons.sos),
                            label: Text(s.sos),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                  ],
                  if (trip['canCancel'] == true)
                    ActionButton(
                      label: s.cancelTrip,
                      outlined: true,
                      onPressed: () async {
                        if (!await confirm(context, s.cancelTripAsk)) return;
                        onCancel();
                        try {
                          await session.api.post(
                            '/api/customer/trips/${trip['id']}/cancel',
                          );
                        } finally {
                          await onChanged();
                        }
                      },
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
