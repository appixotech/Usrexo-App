import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../network/api_client.dart';
import '../services/location_service.dart';
import '../theme/usrexo_theme.dart';

/// Opens a reusable Google Places + GPS Location Picker modal bottom sheet.
Future<SelectedLocation?> showLocationPickerSheet(
  BuildContext context, {
  String title = 'Choose location',
  bool allowAllCities = true,
  String? currentLabel,
}) {
  return showModalBottomSheet<SelectedLocation>(
    context: context,
    isScrollControlled: true,
    backgroundColor: UsrexoColors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _LocationPickerSheet(
      title: title,
      allowAllCities: allowAllCities,
      currentLabel: currentLabel,
    ),
  );
}

class _LocationPickerSheet extends ConsumerStatefulWidget {
  final String title;
  final bool allowAllCities;
  final String? currentLabel;

  const _LocationPickerSheet({
    required this.title,
    required this.allowAllCities,
    this.currentLabel,
  });

  @override
  ConsumerState<_LocationPickerSheet> createState() => _LocationPickerSheetState();
}

class _LocationPickerSheetState extends ConsumerState<_LocationPickerSheet> {
  final _searchCtrl = TextEditingController();
  Timer? _debounce;
  List<PlaceSuggestion> _suggestions = const [];
  bool _searching = false;
  bool _resolving = false;
  bool _locating = false;
  String? _error;
  int _seq = 0;
  String _sessionToken = generateLocationSessionToken();

  static const _quickCities = [
    ('Noida Sector 62', 'Noida', 28.6279, 77.3649),
    ('Hauz Khas, New Delhi', 'New Delhi', 28.5494, 77.2001),
    ('Indiranagar, Bengaluru', 'Bengaluru', 12.9784, 77.6408),
    ('Bandra West, Mumbai', 'Mumbai', 19.0596, 72.8295),
  ];

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onSearchChanged(String raw) {
    _debounce?.cancel();
    final q = raw.trim();
    if (q.length < 2) {
      setState(() {
        _suggestions = const [];
        _searching = false;
        _error = null;
      });
      return;
    }
    setState(() {
      _searching = true;
      _error = null;
    });
    _debounce = Timer(const Duration(milliseconds: 300), () => _fetchSuggestions(q));
  }

  Future<void> _fetchSuggestions(String q) async {
    final seq = ++_seq;
    try {
      final results = await ref
          .read(locationServiceProvider)
          .autocomplete(q, sessionToken: _sessionToken);
      if (!mounted || seq != _seq) return;
      setState(() {
        _suggestions = results;
        _searching = false;
      });
    } catch (e) {
      if (!mounted || seq != _seq) return;
      setState(() {
        _searching = false;
        _error = extractApiError(e);
      });
    }
  }

  Future<void> _selectSuggestion(PlaceSuggestion s) async {
    if (_resolving || _locating) return;
    setState(() {
      _resolving = true;
      _error = null;
    });
    try {
      final resolved = await ref
          .read(locationServiceProvider)
          .resolvePlace(s.placeId, sessionToken: _sessionToken);
      _sessionToken = generateLocationSessionToken();
      if (!mounted) return;
      Navigator.pop(context, resolved);
    } catch (e) {
      if (mounted) {
        setState(() {
          _resolving = false;
          _error = extractApiError(e);
        });
      }
    }
  }

  Future<void> _useCurrentLocation() async {
    if (_locating || _resolving) return;
    setState(() {
      _locating = true;
      _error = null;
    });
    try {
      final resolved = await ref.read(locationServiceProvider).detectCurrentLocation();
      if (!mounted) return;
      Navigator.pop(context, resolved);
    } catch (e) {
      if (mounted) {
        setState(() {
          _locating = false;
          _error = extractApiError(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 14, 16, 16 + bottomInset),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.78),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.black12,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Text(
                    widget.title,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: UsrexoColors.navy),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded, size: 20),
                ),
              ],
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _searchCtrl,
              autofocus: false,
              onChanged: _onSearchChanged,
              decoration: InputDecoration(
                hintText: 'Search area, street, or city...',
                prefixIcon: const Icon(Icons.search_rounded, color: Colors.black45),
                suffixIcon: _searchCtrl.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.close_rounded, size: 18),
                        onPressed: () {
                          _searchCtrl.clear();
                          _onSearchChanged('');
                        },
                      )
                    : null,
                filled: true,
                fillColor: UsrexoColors.ivory,
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: UsrexoColors.ivoryBorder),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: UsrexoColors.ivoryBorder),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Material(
              color: UsrexoColors.orangeSoft,
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: (_locating || _resolving) ? null : _useCurrentLocation,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                  child: Row(
                    children: [
                      _locating
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2, color: UsrexoColors.orangeDeep),
                            )
                          : const Icon(Icons.my_location_rounded, size: 18, color: UsrexoColors.orangeDeep),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _locating ? 'Detecting your current location...' : 'Use Current Location (GPS)',
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: UsrexoColors.orangeDeep),
                        ),
                      ),
                      const Icon(Icons.chevron_right_rounded, size: 18, color: UsrexoColors.orangeDeep),
                    ],
                  ),
                ),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF1F2),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFFECDD3)),
                ),
                child: Text(
                  _error!,
                  style: const TextStyle(fontSize: 11.5, color: Color(0xFFBE123C), fontWeight: FontWeight.w600),
                ),
              ),
            ],
            if (_resolving || _searching) ...[
              const SizedBox(height: 12),
              const Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2, color: UsrexoColors.navy),
                ),
              ),
            ],
            const SizedBox(height: 8),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  if (_suggestions.isNotEmpty)
                    ..._suggestions.map(
                      (s) => ListTile(
                        dense: true,
                        leading: const Icon(Icons.location_on_outlined, color: UsrexoColors.navy, size: 20),
                        title: Text(s.primaryText, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                        subtitle: s.secondaryText.isNotEmpty
                            ? Text(s.secondaryText, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11))
                            : null,
                        onTap: () => _selectSuggestion(s),
                      ),
                    )
                  else ...[
                    if (widget.allowAllCities)
                      ListTile(
                        dense: true,
                        leading: const Icon(Icons.public_rounded, color: UsrexoColors.orange, size: 20),
                        title: const Text('All cities', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                        subtitle: const Text('Browse all listings across India', style: TextStyle(fontSize: 11)),
                        trailing: widget.currentLabel == 'All cities'
                            ? const Icon(Icons.check_rounded, color: UsrexoColors.navy, size: 18)
                            : null,
                        onTap: () => Navigator.pop(context, SelectedLocation.allCities),
                      ),
                    if (widget.allowAllCities) ...[
                      const Padding(
                        padding: EdgeInsets.fromLTRB(12, 8, 12, 4),
                        child: Text(
                          'POPULAR AREAS',
                          style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Colors.black45, letterSpacing: 0.6),
                        ),
                      ),
                      ..._quickCities.map(
                        (c) => ListTile(
                          dense: true,
                          leading: const Icon(Icons.location_on_rounded, color: UsrexoColors.orange, size: 19),
                          title: Text(c.$1, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                          trailing: widget.currentLabel == c.$1
                              ? const Icon(Icons.check_rounded, color: UsrexoColors.navy, size: 18)
                              : null,
                          onTap: () => Navigator.pop(
                            context,
                            SelectedLocation(
                              label: c.$1,
                              formattedAddress: c.$1,
                              area: c.$1.split(',').first.trim(),
                              city: c.$2,
                              lat: c.$3,
                              lng: c.$4,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
