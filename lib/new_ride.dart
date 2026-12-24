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
                    bottomCovered: context.tokens.sheetRadius,
                    onTap: (p) => _setPoint(p, pickup: _settingPickup),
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
                        active: _settingPickup,
                        marker: _Marker.pickup,
                        onTap: () => setState(() => _settingPickup = true),
                        onSearch: _config?['addressSearch'] == true ? _search : null,
                        searchTooltip: s.searchAddress,
                      ),
                      const SizedBox(height: 8),
                      _PlaceField(
                        label: s.dropoff,
                        value: _dropoff == null ? s.tapDropoff : (_dropoffAddress ?? s.pinnedPlace),
                        empty: _dropoff == null,
                        active: !_settingPickup,
                        marker: _Marker.dropoff,
                        onTap: () => setState(() => _settingPickup = false),
                        onSearch: _config?['addressSearch'] == true ? _search : null,
                        searchTooltip: s.searchAddress,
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
                        ActionButton(label: _parcel ? s.requestParcel : s.requestRide, onPressed: _submit),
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

enum _Marker { pickup, dropoff }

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
  });

  final String label;
  final String value;
  final bool empty;
  final bool active;
  final _Marker marker;
  final VoidCallback onTap;
  final VoidCallback? onSearch;
  final String searchTooltip;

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
                  color: marker == _Marker.dropoff ? colors.primary : colors.surface,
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
