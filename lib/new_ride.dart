import 'dart:math';

import 'package:barq_shared/barq_shared.dart';
import 'package:flutter/material.dart';

import 'home.dart';
import 'place_search.dart';

class NewRideView extends StatefulWidget {
  const NewRideView({super.key, required this.session, required this.onCreated, this.scheduled = const []});

  final Session session;

  /// Bookings waiting for their time (`scheduled` of the current state).
  final List<Map<String, dynamic>> scheduled;
  final Future<void> Function() onCreated;

  @override
  State<NewRideView> createState() => _NewRideViewState();
}

class _NewRideViewState extends State<NewRideView> {
  final _price = TextEditingController();
  final _notes = TextEditingController();
  LatLng? _me;
  LatLng? _pickup;
  LatLng? _dropoff;
  // Which place the map and search set next: 0 pickup, 1 destination, 2 and up the stops in order.
  int _target = 0;
  final List<_Stop> _stops = [];
  int _passengers = 1;

  // "Later": the country's clock reading, turned into an instant only when sending.
  bool _later = false;
  DateTime? _when;

  // What the server offers right now: services and parcel categories.
  Map<String, dynamic>? _config;
  bool _parcel = false;
  String _payment = 'cash';
  String? _category;
  // Names of places picked by search; a point tapped on the map has none.
  String? _pickupAddress;
  String? _dropoffAddress;
  String _size = 'SMALL';
  final _description = TextEditingController();
  final _recipientName = TextEditingController();
  final _recipientPhone = TextEditingController();
  Map<String, dynamic>? _estimate;
  Object? _error;
  int _estimateNo = 0;

  // Kept until the request is accepted, so pressing again after a lost answer does not create two.
  String? _key;

  @override
  void initState() {
    super.initState();
    _loadConfig();
    _locate();
  }

  Future<void> _loadConfig() async {
    try {
      final config = await widget.session.api.get('/api/public/config') as Map<String, dynamic>;
      if (!mounted) return;
      setState(() {
        _config = config;
        _parcel = config['services']['ride'] != true;
        final methods = [for (final m in config['paymentMethods'] as List) '${m['key']}'];
        if (methods.isNotEmpty && !methods.contains(_payment)) _payment = methods.first;
      });
    } on ApiException {
      // Rides still work; the server refuses what it does not offer.
    }
  }

  Future<void> _locate({bool asked = false}) async {
    final here = await currentLocation();
    if (!mounted) return;
    if (here == null) {
      if (asked) await showMessage(context, S.of(context).noLocation);
      return;
    }
    setState(() => _me = here);
    if (_pickup == null || asked) _setPoint(here, target: 0);
  }

  Future<void> _search() async {
    final place = await Navigator.push(
      context,
      MaterialPageRoute<Place>(builder: (_) => PlaceSearch(session: widget.session)),
    );
    if (place != null && mounted) _setPoint(place.point, target: _target, address: place.label);
  }

  void _setPoint(LatLng point, {required int target, String? address}) {
    setState(() {
      if (target == 0) {
        _pickup = point;
        _pickupAddress = address;
        _target = 1;
      } else if (target == 1) {
        _dropoff = point;
        _dropoffAddress = address;
      } else if (target - 2 < _stops.length) {
        _stops[target - 2]
          ..point = point
          ..address = address;
      }
      _key = null;
    });
    _loadEstimate();
  }

  Map<String, double> _json(LatLng p) => {'lat': p.latitude, 'lng': p.longitude};

  bool get _stopsOn => widget.session.feature('multiple_stops') && !_parcel;

  // The server answered and offers no way to pay: nothing can be requested.
  bool get _noPayment => _config != null && (_config!['paymentMethods'] as List? ?? []).isEmpty;

  int get _maxStops => (_config?['maxStops'] as num?)?.toInt() ?? 3;

  // The stops that have a place, in the form the server takes.
  List<Map<String, Object?>> get _stopsJson => [
    if (_stopsOn)
      for (final stop in _stops)
        if (stop.point != null) {..._json(stop.point!), 'address': ?stop.address},
  ];

  void _addStop() {
    if (_stops.length >= _maxStops) return;
    setState(() {
      _stops.add(_Stop());
      _target = 1 + _stops.length;
    });
  }

  void _removeStop(int index) {
    final had = _stops[index].point != null;
    setState(() {
      _stops.removeAt(index);
      _target = 1;
      _key = null;
    });
    if (had) _loadEstimate();
  }

  Future<void> _loadEstimate() async {
    final pickup = _pickup, dropoff = _dropoff;
    if (pickup == null || dropoff == null) return;
    final number = ++_estimateNo;
    setState(() {
      _estimate = null;
      _error = null;
    });
    try {
      final estimate =
          await widget.session.api.post('/api/customer/estimate', {
                'pickup': _json(pickup),
                'dropoff': _json(dropoff),
                if (_stopsJson.isNotEmpty) 'stops': _stopsJson,
              })
              as Map<String, dynamic>;
      // An answer for points that have since moved is ignored.
      if (!mounted || number != _estimateNo) return;
      setState(() {
        _estimate = estimate;
        _price.text = (estimate['suggestedFare'] as num).toStringAsFixed(2);
      });
    } on ApiException catch (e) {
      if (mounted && number == _estimateNo) setState(() => _error = e);
    }
  }

  /// One currency unit up or down, kept inside what the server allows.
  void _step(int direction, Map<String, dynamic> estimate) {
    final now = num.tryParse(westernDigits(_price.text)) ?? (estimate['suggestedFare'] as num);
    final low = estimate['minPrice'] as num, high = estimate['maxPrice'] as num;
    setState(() {
      _price.text = (now + direction).clamp(low, high).toStringAsFixed(2);
      _key = null;
    });
  }

  Future<void> _submit() async {
    final price = num.tryParse(westernDigits(_price.text));
    if (price == null) {
      await showMessage(context, S.of(context).errPrice);
      return;
    }
    final details = [_description, _recipientName, _recipientPhone];
    if (_parcel && (_category == null || details.any((c) => c.text.trim().isEmpty))) {
      await showMessage(context, S.of(context).errParcelFields);
      return;
    }
    if (_scheduling && _later && _when == null) {
      await showMessage(context, S.of(context).chooseTime);
      return;
    }
    if (_stopsOn && _stops.any((x) => x.point == null)) {
      await showMessage(context, S.of(context).stopsFirst);
      return;
    }
    _key ??= List.generate(32, (_) => Random.secure().nextInt(16).toRadixString(16)).join();
    try {
      await widget.session.api.post(
        '/api/customer/requests',
        {
          'pickup': _json(_pickup!),
          'dropoff': _json(_dropoff!),
          'pickupAddress': ?_pickupAddress,
          'dropoffAddress': ?_dropoffAddress,
          if (_stopsJson.isNotEmpty) 'stops': _stopsJson,
          'paymentMethod': _payment,
          'service': _parcel ? 'PARCEL' : 'RIDE',
          if (!_parcel) 'passengers': _passengers,
          if (_parcel)
            'parcel': {
              'category': _category,
              'size': _size,
              'description': _description.text,
              'recipientName': _recipientName.text,
              'recipientPhone': westernDigits(_recipientPhone.text),
            },
          'notes': _notes.text,
          'price': price,
          if (_scheduling && _later) 'scheduledAt': zoneInstant(_when!).toIso8601String(),
        },
        {'Idempotency-Key': _key!},
      );
    } on ApiException catch (e) {
      // A definite refusal: the next try is a new request.
      if (e.status != 0) _key = null;
      rethrow;
    }
    _key = null;
    final booked = _scheduling && _later;
    if (booked) {
      _later = false;
      _when = null;
    }
    await widget.onCreated();
    if (booked && mounted) await showMessage(context, S.of(context).bookedDone);
  }

  bool get _scheduling => widget.session.feature('scheduled_rides');

  Future<void> _pickTime() async {
    final today = zoneClock(DateTime.now().toUtc());
    final start = DateTime(today.year, today.month, today.day);
    final rules = _config?['scheduling'] as Map?;
    final lead = (rules?['minLeadMinutes'] as num?)?.toInt() ?? 30;
    final days = (rules?['maxDays'] as num?)?.toInt() ?? 7;
    final first = _when ?? today.add(Duration(minutes: lead + 30));
    final date = await showDatePicker(
      context: context,
      initialDate: DateTime(first.year, first.month, first.day),
      firstDate: start,
      lastDate: start.add(Duration(days: days + 1)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(context: context, initialTime: TimeOfDay(hour: first.hour, minute: first.minute));
    if (time == null || !mounted) return;
    setState(() {
      _when = DateTime(date.year, date.month, date.day, time.hour, time.minute);
      _key = null;
    });
  }

  Future<void> _cancelBooking(Map<String, dynamic> booking) async {
    try {
      await widget.session.api.post('/api/customer/requests/${booking['id']}/cancel');
      await widget.onCreated();
    } on ApiException catch (e) {
      if (mounted) await showMessage(context, errorText(context, e));
    }
  }

  @override
  void dispose() {
    _price.dispose();
    _notes.dispose();
    _description.dispose();
    _recipientName.dispose();
    _recipientPhone.dispose();
    super.dispose();
  }

  List<Widget> _parcelFields(BuildContext context) {
    final s = S.of(context);
    final categories = (_config?['parcelCategories'] as List? ?? []).cast<Map<String, dynamic>>();
    Widget field(TextEditingController controller, String label, {TextInputType? keyboard, int max = 100}) => Padding(
      padding: const EdgeInsets.only(top: 8),
      child: TextField(
        controller: controller,
        keyboardType: keyboard,
        maxLength: max,
        onChanged: (_) => _key = null,
        decoration: InputDecoration(labelText: label, counterText: ''),
      ),
    );
    return [
      const SizedBox(height: 8),
      DropdownButtonFormField<String>(
        initialValue: _category,
        decoration: InputDecoration(labelText: s.parcelCategory),
        items: [for (final c in categories) DropdownMenuItem(value: '${c['key']}', child: Text(localName(context, c)))],
        onChanged: (v) => setState(() {
          _category = v;
          _key = null;
        }),
      ),
      const SizedBox(height: 8),
      DropdownButtonFormField<String>(
        initialValue: _size,
        decoration: InputDecoration(labelText: s.parcelSizeLabel),
        items: [
          for (final size in ['SMALL', 'MEDIUM', 'LARGE'])
            DropdownMenuItem(value: size, child: Text(parcelSize(context, size))),
        ],
        onChanged: (v) => setState(() {
          _size = v!;
          _key = null;
        }),
      ),
      field(_description, s.parcelDescription, max: 255),
      field(_recipientName, s.recipientName),
      field(_recipientPhone, s.recipientPhone, keyboard: TextInputType.phone, max: 20),
      const SizedBox(height: 8),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final estimate = _estimate;
    final path = (estimate?['path'] as List?)
        ?.map((p) => LatLng((p[0] as num).toDouble(), (p[1] as num).toDouble()))
        .toList();
    return LayoutBuilder(
      builder: (context, constraints) {
        return Column(
          children: [
            Expanded(
              child: Stack(
                children: [
                  MapView(
                    appId: appId,
                    pickup: _pickup,
                    dropoff: _dropoff,
                    stops: [if (_stopsOn) for (final x in _stops) ?x.point],
                    path: path,
                    focus: _me,
                    bottomCovered: context.tokens.sheetRadius,
                    onTap: (p) => _setPoint(p, target: _target),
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
                        borderRadius: BorderRadius.vertical(top: Radius.circular(context.tokens.sheetRadius)),
                      ),
                    ),
                  ),
                  PositionedDirectional(
                    top: 8,
                    end: 8,
                    child: FloatingActionButton.small(
                      tooltip: s.myLocation,
                      onPressed: () => _locate(asked: true),
                      child: const Icon(Icons.my_location),
                    ),
                  ),
                ],
              ),
            ),
            ColoredBox(
              color: Theme.of(context).colorScheme.surface,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: constraints.maxHeight * 0.55),
                child: SingleChildScrollView(
                  padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_scheduling && widget.scheduled.isNotEmpty) ...[
                        Text(s.bookedRides, style: Theme.of(context).textTheme.labelLarge),
                        for (final b in widget.scheduled)
                          ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(b['service'] == 'PARCEL' ? Icons.inventory_2 : Icons.schedule),
                            title: Text(s.bookedFor(zoneText(b['scheduledAt']))),
                            subtitle: Text(
                              [b['pickupAddress'], b['dropoffAddress']]
                                  .where((v) => v != null && '$v'.isNotEmpty)
                                  .map((v) => '$v')
                                  .join(' → '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            trailing: TextButton(onPressed: () => _cancelBooking(b), child: Text(s.cancelBooking)),
                          ),
                        const Divider(),
                      ],
                      if (_config?['services']['ride'] == true && _config?['services']['parcel'] == true) ...[
                        Row(
                          children: [
                            Expanded(
                              child: _ChoiceCard(
                                icon: Icons.directions_car,
                                title: s.ride,
                                hint: s.rideHint,
                                selected: !_parcel,
                                color: Theme.of(context).colorScheme.primary,
                                fill: context.tokens.soft,
                                onTap: () => setState(() {
                                  _parcel = false;
                                  _key = null;
                                }),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: _ChoiceCard(
                                icon: Icons.inventory_2,
                                title: s.parcel,
                                hint: s.parcelHint,
                                selected: _parcel,
                                color: context.tokens.parcel,
                                fill: context.tokens.parcelSoft,
                                onTap: () => setState(() {
                                  _parcel = true;
                                  _key = null;
                                }),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                      ],
                      _PlaceField(
                        label: s.pickup,
                        value: _pickup == null ? s.tapPickup : (_pickupAddress ?? s.pinnedPlace),
                        empty: _pickup == null,
                        active: _target == 0,
                        marker: _Marker.pickup,
                        onTap: () => setState(() => _target = 0),
                        onSearch: _config?['addressSearch'] == true ? _search : null,
                        searchTooltip: s.searchAddress,
                      ),
                      const SizedBox(height: 8),
                      if (_stopsOn)
                        for (var i = 0; i < _stops.length; i++) ...[
                          _PlaceField(
                            label: s.stopLabel('${i + 1}'),
                            value: _stops[i].point == null ? s.tapStop : (_stops[i].address ?? s.pinnedPlace),
                            empty: _stops[i].point == null,
                            active: _target == i + 2,
                            marker: _Marker.stop,
                            onTap: () => setState(() => _target = i + 2),
                            onSearch: _config?['addressSearch'] == true ? _search : null,
                            searchTooltip: s.searchAddress,
                            onRemove: () => _removeStop(i),
                            removeTooltip: s.removeStop,
                          ),
                          const SizedBox(height: 8),
                        ],
                      _PlaceField(
                        label: s.dropoff,
                        value: _dropoff == null ? s.tapDropoff : (_dropoffAddress ?? s.pinnedPlace),
                        empty: _dropoff == null,
                        active: _target == 1,
                        marker: _Marker.dropoff,
                        onTap: () => setState(() => _target = 1),
                        onSearch: _config?['addressSearch'] == true ? _search : null,
                        searchTooltip: s.searchAddress,
                      ),
                      if (_stopsOn && _stops.length < _maxStops)
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: TextButton.icon(
                            onPressed: _addStop,
                            icon: const Icon(Icons.add_location_alt_outlined),
                            label: Text(s.addStop),
                          ),
                        ),
                      const SizedBox(height: 12),
                      if (_pickup == null || _dropoff == null)
                        const SizedBox.shrink()
                      else if (_error != null) ...[
                        Text(errorText(context, _error!), textAlign: TextAlign.center),
                        TextButton(onPressed: _loadEstimate, child: Text(s.retry)),
                      ] else if (estimate == null)
                        const Center(child: CircularProgressIndicator())
                      else ...[
                        Text(
                          '${s.routeInfo(km(estimate['distanceMetres']), minutes(estimate['durationSeconds']))}\n'
                          '${s.suggested(money(estimate['suggestedFare'], '${estimate['currency']}'))}',
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            _StepButton(icon: Icons.remove, label: '-', onTap: () => _step(-1, estimate)),
                            Expanded(
                              child: TextField(
                                controller: _price,
                                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                textDirection: TextDirection.ltr,
                                textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontSize: 44, height: 1.1),
                                onChanged: (_) => _key = null,
                                decoration: InputDecoration(
                                  filled: false,
                                  border: InputBorder.none,
                                  enabledBorder: InputBorder.none,
                                  focusedBorder: InputBorder.none,
                                  suffix: Padding(
                                    padding: const EdgeInsetsDirectional.only(start: 8),
                                    child: Text(
                                      currencyName('${estimate['currency']}'),
                                      style: Theme.of(context).textTheme.titleMedium,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            _StepButton(icon: Icons.add, label: '+', onTap: () => _step(1, estimate)),
                          ],
                        ),
                        Text(
                          s.yourPrice(money(estimate['minPrice']), money(estimate['maxPrice'])),
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        if ((_config?['paymentMethods'] as List? ?? []).length > 1) ...[
                          const SizedBox(height: 12),
                          Text(s.payWith, style: Theme.of(context).textTheme.labelLarge),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            children: [
                              for (final m in (_config!['paymentMethods'] as List).cast<Map<String, dynamic>>())
                                ChoiceChip(
                                  avatar: Icon(paymentIcon(m['key']), size: 18),
                                  label: Text(paymentName(context, m['key'])),
                                  selected: _payment == '${m['key']}',
                                  showCheckmark: false,
                                  onSelected: (_) => setState(() {
                                    _payment = '${m['key']}';
                                    _key = null;
                                  }),
                                ),
                            ],
                          ),
                        ],
                        if (_parcel)
                          ..._parcelFields(context)
                        else
                          Row(
                            children: [
                              Text(s.passengers),
                              const SizedBox(width: 12),
                              DropdownButton<int>(
                                value: _passengers,
                                items: [for (var i = 1; i <= 6; i++) DropdownMenuItem(value: i, child: Text('$i'))],
                                onChanged: (v) => setState(() {
                                  _passengers = v!;
                                  _key = null;
                                }),
                              ),
                            ],
                          ),
                        TextField(
                          controller: _notes,
                          maxLength: 500,
                          onChanged: (_) => _key = null,
                          decoration: InputDecoration(labelText: _parcel ? s.notesParcel : s.notes, counterText: ''),
                        ),
                        const SizedBox(height: 8),
                        if (_scheduling) ...[
                          SegmentedButton<bool>(
                            segments: [
                              ButtonSegment(value: false, label: Text(s.rideNow), icon: const Icon(Icons.bolt)),
                              ButtonSegment(value: true, label: Text(s.rideLater), icon: const Icon(Icons.schedule)),
                            ],
                            selected: {_later},
                            onSelectionChanged: (v) => setState(() {
                              _later = v.first;
                              _key = null;
                            }),
                          ),
                          if (_later)
                            OutlinedButton.icon(
                              icon: const Icon(Icons.event),
                              onPressed: _pickTime,
                              label: Text(_when == null ? s.chooseTime : zoneText(zoneInstant(_when!).toIso8601String())),
                            ),
                          const SizedBox(height: 8),
                        ],
                        if (_noPayment)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Text(s.noPaymentMethod, textAlign: TextAlign.center),
                          ),
                        ActionButton(
                          label: _scheduling && _later
                              ? (_parcel ? s.bookParcel : s.bookRide)
                              : (_parcel ? s.requestParcel : s.requestRide),
                          onPressed: _noPayment ? null : _submit,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// One of the two big choices at the top of the sheet: a ride or a parcel.
class _ChoiceCard extends StatelessWidget {
  const _ChoiceCard({
    required this.icon,
    required this.title,
    required this.hint,
    required this.selected,
    required this.color,
    required this.fill,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String hint;
  final bool selected;
  final Color color;
  final Color fill;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: fill,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: selected ? BorderSide(color: color, width: 2) : BorderSide(color: context.tokens.line),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Icon(icon, color: color),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: text.titleMedium?.copyWith(color: color), maxLines: 1),
                      Text(hint, style: text.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

enum _Marker { pickup, stop, dropoff }

/// A stop being set: empty until a place is chosen.
class _Stop {
  LatLng? point;
  String? address;
}

/// A place on the request: a rounded field that says where it is, and is the one the next map tap sets when active.
class _PlaceField extends StatelessWidget {
  const _PlaceField({
    required this.label,
    required this.value,
    required this.empty,
    required this.active,
    required this.marker,
    required this.onTap,
    required this.onSearch,
    required this.searchTooltip,
    this.onRemove,
    this.removeTooltip = '',
  });

  final String label;
  final String value;
  final bool empty;
  final bool active;
  final _Marker marker;
  final VoidCallback onTap;
  final VoidCallback? onSearch;
  final String searchTooltip;
  final VoidCallback? onRemove;
  final String removeTooltip;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Material(
      color: context.tokens.bg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: active ? BorderSide(color: colors.primary, width: 2) : BorderSide(color: context.tokens.line),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(14, 6, 6, 6),
          child: Row(
            children: [
              Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: marker == _Marker.pickup ? colors.surface : colors.primary,
                  border: Border.all(color: colors.primary, width: 3),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: text.bodySmall),
                    Text(
                      value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.bodyMedium?.copyWith(
                        color: empty ? context.tokens.muted : colors.onSurface,
                        fontWeight: empty ? FontWeight.w400 : FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              if (active && onSearch != null)
                IconButton(tooltip: searchTooltip, onPressed: onSearch, icon: const Icon(Icons.search)),
              if (onRemove != null) IconButton(tooltip: removeTooltip, onPressed: onRemove, icon: const Icon(Icons.close)),
            ],
          ),
        ),
      ),
    );
  }
}

/// A round plus or minus beside the price.
class _StepButton extends StatelessWidget {
  const _StepButton({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return IconButton.filledTonal(
      onPressed: onTap,
      icon: Icon(icon),
      iconSize: 24,
      style: IconButton.styleFrom(minimumSize: const Size.square(48), fixedSize: const Size.square(48)),
    );
  }
}
