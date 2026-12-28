import 'package:barq_shared/barq_shared.dart';
import 'package:flutter/material.dart';

import 'new_ride.dart';
import 'offers.dart';
import 'pay.dart';
import 'trip.dart';

const appId = 'com.barq.barq_customer';

/// Shows what the server says is going on: a trip, an open request, or a new ride.
class CustomerHome extends StatefulWidget {
  const CustomerHome({super.key, required this.session});

  final Session session;

  @override
  State<CustomerHome> createState() => _CustomerHomeState();
}

class _CustomerHomeState extends State<CustomerHome> {
  late final Live _live = Live(widget.session.api, widget.session.realtime, '/api/customer/current');

  int? _tripId;
  int? _requestId;
  bool _cancelledByMe = false;
  final _rating = RatingPrompter();
  bool _telling = false;

  @override
  void initState() {
    super.initState();
    _live.addListener(_noticeEndings);
    _live.addListener(_askRating);
  }

  // Not while the end of the trip is still on screen.
  Future<void> _askRating() async {
    if (_telling || _live.data == null || !mounted) return;
    _telling = true;
    try {
      await _rating.offer(context, widget.session, _live.data!['toRate'] as Map<String, dynamic>?);
    } finally {
      _telling = false;
    }
  }

  /// A trip or a request that disappears has ended; say how.
  Future<void> _noticeEndings() async {
    final data = _live.data;
    if (data == null) return;
    final trip = data['trip'] as Map<String, dynamic>?;
    final request = data['request'] as Map<String, dynamic>?;
    final endedTrip = trip == null ? _tripId : null;
    final lostRequest = request == null && trip == null && _requestId != null && !_cancelledByMe;
    _tripId = trip?['id'] as int?;
    _requestId = request?['id'] as int?;

    if (endedTrip != null) {
      _telling = true;
      try {
        final ended = await widget.session.api.get('/api/customer/trips/$endedTrip') as Map<String, dynamic>;
        if (!mounted) return;
        final s = S.of(context);
        final done = ended['status'] == 'COMPLETED';
        // A trip still to be paid online shows the payment screen instead.
        if (done && ended['paymentMethod'] == 'cash') {
          await showMessage(context, s.payCash(money(ended['fare'], '${ended['currency']}')));
        } else if (!done && !_cancelledByMe) {
          await showMessage(context, s.tripCancelled);
        }
      } on ApiException catch (e) {
        if (mounted) await showMessage(context, errorText(context, e));
      }
      _cancelledByMe = false;
      _telling = false;
      await _askRating();
    } else if (lostRequest) {
      await showMessage(context, S.of(context).requestExpired);
    }
  }

  @override
  void dispose() {
    _live.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _live,
      builder: (context, _) {
        final data = _live.data;
        final Widget body;
        if (data == null) {
          body = const Center(child: CircularProgressIndicator());
        } else if (data['trip'] != null) {
          body = TripView(
            session: widget.session,
            trip: data['trip'] as Map<String, dynamic>,
            onChanged: _live.refresh,
            onCancel: () => _cancelledByMe = true,
          );
        } else if (data['request'] != null) {
          body = OffersView(
            session: widget.session,
            request: data['request'] as Map<String, dynamic>,
            offers: (data['offers'] as List).cast<Map<String, dynamic>>(),
            onChanged: _live.refresh,
            onCancel: () => _cancelledByMe = true,
          );
        } else if (data['unpaid'] != null) {
          body = PayView(
            session: widget.session,
            trip: data['unpaid'] as Map<String, dynamic>,
            onChanged: _live.refresh,
          );
        } else {
          body = NewRideView(
            session: widget.session,
            scheduled: ((data['scheduled'] as List?) ?? const []).cast<Map<String, dynamic>>(),
            onCreated: () {
              _cancelledByMe = false;
              return _live.refresh();
            },
          );
        }
        return HomeScaffold(
          session: widget.session,
          offline: _live.offline,
          unread: (data?['unread'] as int?) ?? 0,
          onNotificationsClosed: _live.refresh,
          footerMenu: [PageLinks(widget.session, const ['terms', 'privacy', 'faq', 'safety-tips'])],
          body: body,
        );
      },
    );
  }
}

/// "White Toyota Camry · ABC 1234", leaving out whatever the server did not give. Each part is its own run, so the
/// letters and digits of a plate keep their order next to text of the other direction.
String vehicleLine(Map<String, dynamic> item) => [
  isolate([item['color'], item['make'], item['model']].where((v) => v != null && '$v'.isNotEmpty).join(' ')),
  // A plate is not broken across two lines.
  isolate('${item['plate'] ?? ''}'.replaceAll(' ', '\u00A0')),
].where((v) => v.isNotEmpty).join(' · ');
