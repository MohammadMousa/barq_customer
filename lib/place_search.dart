import 'package:barq_shared/barq_shared.dart';
import 'package:flutter/material.dart';

class Place {
  const Place(this.label, this.point);

  final String label;
  final LatLng point;
}

/// Searches when asked, not while typing: the free search service does not allow that.
class PlaceSearch extends StatefulWidget {
  const PlaceSearch({super.key, required this.session});

  final Session session;

  @override
  State<PlaceSearch> createState() => _PlaceSearchState();
}

class _PlaceSearchState extends State<PlaceSearch> {
  final _query = TextEditingController();
  List<Place>? _places;
  Object? _error;
  bool _busy = false;

  Future<void> _search() async {
    final q = _query.text.trim();
    if (q.length < 3 || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final language = widget.session.locale.languageCode;
      final found = await widget.session.api.get(
        '/api/customer/addresses?q=${Uri.encodeQueryComponent(q)}&language=$language',
      );
      if (!mounted) return;
      setState(
        () => _places = [
          for (final p in found as List)
            Place('${p['label']}', LatLng((p['lat'] as num).toDouble(), (p['lng'] as num).toDouble())),
        ],
      );
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.searchAddress)),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              controller: _query,
              autofocus: true,
              maxLength: 100,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _search(),
              decoration: InputDecoration(
                labelText: s.searchAddress,
                counterText: '',
                suffixIcon: IconButton(onPressed: _search, icon: const Icon(Icons.search)),
              ),
            ),
          ),
          if (_busy) const LinearProgressIndicator(),
          if (_error != null) Padding(padding: const EdgeInsets.all(12), child: Text(errorText(context, _error!))),
          if (_places != null && _places!.isEmpty)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(s.noResults, textAlign: TextAlign.center),
            ),
          Expanded(
            child: ListView(
              children: [
                for (final p in _places ?? const <Place>[])
                  ListTile(
                    leading: const Icon(Icons.place),
                    title: Text(p.label),
                    onTap: () => Navigator.pop(context, p),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
