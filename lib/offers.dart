import 'package:barq_shared/barq_shared.dart';
import 'package:flutter/material.dart';

import 'home.dart';

// Sheet heights as a share of the screen: waiting for offers, with offers, and the lowest it can be dragged.
const _emptySheet = 0.34;
const _openSheet = 0.5;
const _minSheet = 0.28;

class OffersView extends StatelessWidget {
  const OffersView({
    super.key,
    required this.session,
    required this.request,
    required this.offers,
    required this.onChanged,
    required this.onCancel,
  });

  final Session session;
  final Map<String, dynamic> request;
  final List<Map<String, dynamic>> offers;
  final Future<void> Function() onChanged;
  final VoidCallback onCancel;

  Future<void> _call(String path) async {
    try {
      await session.api.post(path);
    } finally {
      // A refusal usually means the screen is out of date.
      await onChanged();
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final currency = '${request['currency']}';
    return LayoutBuilder(
      builder: (context, box) => Stack(
        children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            // Down to where the lowest the sheet can be dragged starts, so no band is left between them.
            height: box.maxHeight * (1 - _minSheet),
            child: MapView(
              appId: appId,
              pickup: point(request, 'pickup'),
              dropoff: point(request, 'dropoff'),
              stopMarks: stopsOf(request),
              searching: offers.isEmpty,
              bottomCovered: box.maxHeight * ((offers.isEmpty ? _emptySheet : _openSheet) - _minSheet),
            ),
          ),
          // The sheet starts at half the screen and can be dragged up for a long list or down for the map.
          DraggableScrollableSheet(
            key: ValueKey(offers.isEmpty),
            initialChildSize: offers.isEmpty ? _emptySheet : _openSheet,
            minChildSize: _minSheet,
            maxChildSize: 0.9,
            snap: true,
            builder: (context, controller) => DecoratedBox(
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.vertical(top: Radius.circular(context.tokens.sheetRadius)),
                boxShadow: [
                  BoxShadow(
                    color: Theme.of(context).colorScheme.shadow.withValues(alpha: 0.2),
                    blurRadius: 12,
                    offset: const Offset(0, -2),
                  ),
                ],
              ),
              position: DecorationPosition.background,
              child: ClipRRect(
                borderRadius: BorderRadius.vertical(top: Radius.circular(context.tokens.sheetRadius)),
                child: Material(
                  type: MaterialType.transparency,
                  child: ListView(
                    controller: controller,
                    padding: const EdgeInsets.only(bottom: 12),
                    children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          margin: const EdgeInsets.symmetric(vertical: 8),
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.outlineVariant,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      ListTile(
                        title: Row(
                          children: [
                            // Offers are arriving right now: the live colour.
                            if (offers.isNotEmpty) ...[
                              DecoratedBox(
                                decoration: BoxDecoration(color: context.tokens.spark, shape: BoxShape.circle),
                                child: const SizedBox.square(dimension: 10),
                              ),
                              const SizedBox(width: 8),
                            ],
                            Flexible(
                              child: Text(
                                offers.isEmpty ? s.waitingOffers : s.offersCount(offers.length, count(offers.length)),
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                            ),
                          ],
                        ),
                        subtitle: Text(
                          '${money(request['proposedPrice'], currency)} · ${kmText(request['distanceMetres'])}',
                        ),
                        trailing: offers.isEmpty
                            ? PulseRing(
                                size: 44,
                                child: Icon(
                                  request['service'] == 'PARCEL' ? Icons.inventory_2_outlined : Icons.local_taxi,
                                  size: 20,
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                              )
                            : null,
                      ),
                      for (final offer in offers)
                        Card(
                          key: ValueKey(offer['id']),
                          margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        '${offer['driverName'] ?? ''}  ${stars(offer['rating'])}',
                                        style: Theme.of(context).textTheme.titleMedium,
                                      ),
                                    ),
                                    Text(
                                      money(offer['price'], currency),
                                      style: Theme.of(context).textTheme.titleLarge,
                                    ),
                                  ],
                                ),
                                Text(vehicleLine(offer)),
                                Text(
                                  [
                                    s.tripsDone(count(offer['completedTrips'])),
                                    if (offer['metresToPickup'] != null) s.away(km(offer['metresToPickup'])),
                                  ].join(' · '),
                                ),
                                const SizedBox(height: 8),
                                // Accept first, the quiet reject after it; wraps rather than overflowing at large text.
                                Wrap(
                                  alignment: WrapAlignment.end,
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    ActionButton(
                                      label: s.accept,
                                      compact: true,
                                      onPressed: () => _call('/api/customer/offers/${offer['id']}/accept'),
                                    ),
                                    ActionButton(
                                      label: s.reject,
                                      tonal: true,
                                      compact: true,
                                      onPressed: () => _call('/api/customer/offers/${offer['id']}/reject'),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                        child: ActionButton(
                          label: s.cancelRequest,
                          outlined: true,
                          onPressed: () {
                            onCancel();
                            return _call('/api/customer/requests/${request['id']}/cancel');
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
