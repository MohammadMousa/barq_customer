import 'dart:math';

import 'package:barq_shared/barq_shared.dart';
import 'package:flutter/material.dart';

import 'home.dart';
import 'place_search.dart';

class NewRideView extends StatefulWidget {
  const NewRideView({super.key, required this.session, required this.onCreated});

  final Session session;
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
  bool _settingPickup = true;
  int _passengers = 1;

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
    if (_pickup == null || asked) _setPoint(here, pickup: true);
  }

  Future<void> _search() async {
    final place = await Navigator.push(
      context,
      MaterialPageRoute<Place>(builder: (_) => PlaceSearch(session: widget.session)),
    );
    if (place != null && mounted) _setPoint(place.point, pickup: _settingPickup, address: place.label);
  }

  void _setPoint(LatLng point, {required bool pickup, String? address}) {
    setState(() {
      if (pickup) {
        _pickup = point;
        _pickupAddress = address;
        _settingPickup = false;
      } else {
        _dropoff = point;
        _dropoffAddress = address;
      }
      _key = null;
    });
    _loadEstimate();
  }

  Map<String, double> _json(LatLng p) => {'lat': p.latitude, 'lng': p.longitude};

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
          await widget.session.api.post('/api/customer/estimate', {'pickup': _json(pickup), 'dropoff': _json(dropoff)})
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
    _key ??= List.generate(32, (_) => Random.secure().nextInt(16).toRadixString(16)).join();
    try {
      await widget.session.api.post(
        '/api/customer/requests',
        {
          'pickup': _json(_pickup!),
          'dropoff': _json(_dropoff!),
          'pickupAddress': ?_pickupAddress,
          'dropoffAddress': ?_dropoffAddress,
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
        },
        {'Idempotency-Key': _key!},
      );
    } on ApiException catch (e) {
      // A definite refusal: the next try is a new request.
      if (e.status != 0) _key = null;
      rethrow;
    }
    _key = null;
    await widget.onCreated();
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
                    path: path,
                    focus: _me,
                    onTap: (p) => _setPoint(p, pickup: _settingPickup),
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
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: constraints.maxHeight * 0.55),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_config?['services']['ride'] == true && _config?['services']['parcel'] == true) ...[
                      SegmentedButton<bool>(
                        segments: [
                          ButtonSegment(value: false, label: Text(s.ride), icon: const Icon(Icons.directions_car)),
                          ButtonSegment(value: true, label: Text(s.parcel), icon: const Icon(Icons.inventory_2)),
                        ],
                        selected: {_parcel},
                        onSelectionChanged: (v) => setState(() {
                          _parcel = v.first;
                          _key = null;
                        }),
                      ),
                      const SizedBox(height: 8),
                    ],
                    SegmentedButton<bool>(
                      segments: [
                        ButtonSegment(
                          value: true,
                          label: Text(s.pickup),
                          icon: const Icon(Icons.location_on, color: Colors.green),
                        ),
                        ButtonSegment(
                          value: false,
                          label: Text(s.dropoff),
                          icon: const Icon(Icons.location_on, color: Colors.red),
                        ),
                      ],
                      selected: {_settingPickup},
                      onSelectionChanged: (v) => setState(() => _settingPickup = v.first),
                    ),
                    if (_config?['addressSearch'] == true)
                      TextButton.icon(onPressed: _search, icon: const Icon(Icons.search), label: Text(s.searchAddress)),
                    for (final address in [_pickupAddress, _dropoffAddress])
                      if (address != null) Text(address, maxLines: 1, overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 8),
                    if (_pickup == null || _dropoff == null)
                      Text(_settingPickup ? s.tapPickup : s.tapDropoff, textAlign: TextAlign.center)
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
                      TextField(
                        controller: _price,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        textDirection: TextDirection.ltr,
                        onChanged: (_) => _key = null,
                        decoration: InputDecoration(
                          labelText: s.yourPrice(money(estimate['minPrice']), money(estimate['maxPrice'])),
                          suffix: Padding(
                            padding: const EdgeInsetsDirectional.only(start: 8),
                            child: Text(currencyName('${estimate['currency']}')),
                          ),
                        ),
                      ),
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
                      if ((_config?['paymentMethods'] as List? ?? []).length > 1) ...[
                        const SizedBox(height: 8),
                        DropdownButtonFormField<String>(
                          initialValue: _payment,
                          decoration: InputDecoration(labelText: s.payWith),
                          items: [
                            for (final m in _config!['paymentMethods'] as List)
                              DropdownMenuItem(value: '${m['key']}', child: Text(paymentName(context, m['key']))),
                          ],
                          onChanged: (v) => setState(() {
                            _payment = v!;
                            _key = null;
                          }),
                        ),
                      ],
                      const SizedBox(height: 8),
                      ActionButton(label: _parcel ? s.requestParcel : s.requestRide, onPressed: _submit),
                    ],
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
