import 'dart:math';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import '../network/api_client.dart';

class PlaceSuggestion {
  final String placeId;
  final String primaryText;
  final String secondaryText;
  final String description;

  const PlaceSuggestion({
    required this.placeId,
    required this.primaryText,
    required this.secondaryText,
    required this.description,
  });

  factory PlaceSuggestion.fromJson(Map<String, dynamic> json) => PlaceSuggestion(
        placeId: json['placeId']?.toString() ?? '',
        primaryText: json['primaryText']?.toString() ?? '',
        secondaryText: json['secondaryText']?.toString() ?? '',
        description: json['description']?.toString() ?? '',
      );
}

class SelectedLocation {
  final String label;
  final String formattedAddress;
  final String area;
  final String city;
  final String state;
  final String pincode;
  final double? lat;
  final double? lng;
  final bool isAllCities;

  const SelectedLocation({
    required this.label,
    this.formattedAddress = '',
    this.area = '',
    this.city = '',
    this.state = '',
    this.pincode = '',
    this.lat,
    this.lng,
    this.isAllCities = false,
  });

  static const allCities = SelectedLocation(
    label: 'All cities',
    city: 'All',
    isAllCities: true,
  );

  bool get hasCoords => lat != null && lng != null;

  factory SelectedLocation.fromResolved(Map<String, dynamic> json) {
    final area = json['area']?.toString().trim() ?? '';
    final city = json['city']?.toString().trim() ?? '';
    final formatted = json['formattedAddress']?.toString().trim() ?? '';
    final label = (area.isNotEmpty && city.isNotEmpty && area.toLowerCase() != city.toLowerCase())
        ? '$area, $city'
        : (city.isNotEmpty ? city : (area.isNotEmpty ? area : formatted));
    return SelectedLocation(
      label: label.isNotEmpty ? label : 'Selected location',
      formattedAddress: formatted,
      area: area,
      city: city,
      state: json['state']?.toString().trim() ?? '',
      pincode: json['pincode']?.toString().trim() ?? '',
      lat: (json['lat'] as num?)?.toDouble(),
      lng: (json['lng'] as num?)?.toDouble(),
    );
  }
}

String generateLocationSessionToken() {
  final rnd = Random.secure();
  final bytes = List<int>.generate(16, (_) => rnd.nextInt(256));
  return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
}

class LocationService {
  final Dio _dio;
  LocationService(this._dio);

  Future<List<PlaceSuggestion>> autocomplete(String query, {String? sessionToken}) async {
    final q = query.trim();
    if (q.length < 2) return const [];
    final res = await _dio.get('/location/autocomplete', queryParameters: {
      'q': q,
      if (sessionToken != null && sessionToken.isNotEmpty) 'sessionToken': sessionToken,
    });
    final list = (res.data as List?) ?? const [];
    return list
        .map((e) => PlaceSuggestion.fromJson(Map<String, dynamic>.from(e as Map)))
        .where((s) => s.placeId.isNotEmpty)
        .toList();
  }

  Future<SelectedLocation> resolvePlace(String placeId, {String? sessionToken}) async {
    final res = await _dio.get('/location/place', queryParameters: {
      'placeId': placeId,
      if (sessionToken != null && sessionToken.isNotEmpty) 'sessionToken': sessionToken,
    });
    return SelectedLocation.fromResolved(Map<String, dynamic>.from(res.data as Map));
  }

  Future<SelectedLocation> reverseGeocode(double lat, double lng) async {
    final res = await _dio.get('/location/reverse', queryParameters: {'lat': lat, 'lng': lng});
    return SelectedLocation.fromResolved(Map<String, dynamic>.from(res.data as Map));
  }

  Future<SelectedLocation> detectCurrentLocation() async {
    final enabled = await Geolocator.isLocationServiceEnabled();
    if (!enabled) {
      throw Exception('Please turn on GPS / Location Services on your phone.');
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied) {
      throw Exception('Location permission denied. You can search your area manually.');
    }
    if (permission == LocationPermission.deniedForever) {
      throw Exception('Location permission is permanently denied. Enable it in Settings or search manually.');
    }

    final pos = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.medium,
        timeLimit: Duration(seconds: 12),
      ),
    );
    return reverseGeocode(pos.latitude, pos.longitude);
  }
}

final locationServiceProvider = Provider<LocationService>(
  (ref) => LocationService(ref.watch(dioProvider)),
);

final activeLocationCoordsProvider = StateProvider<SelectedLocation>(
  (ref) => SelectedLocation.allCities,
);
