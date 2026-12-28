import 'package:flutter/foundation.dart';

import 'report_waste_models.dart';
import 'waste_report.dart';

/// Type of waste management authority or specialized drop-off service.
enum AuthorityType {
  municipality(apiKey: 'municipality', label: 'Municipality'),
  collectionService(apiKey: 'collection_service', label: 'Collection Service'),
  eWasteCenter(apiKey: 'e_waste_center', label: 'E-Waste Center'),
  hazardousFacility(apiKey: 'hazardous_facility', label: 'Hazardous Facility');

  const AuthorityType({
    required this.apiKey,
    required this.label,
  });

  final String apiKey;
  final String label;

  static AuthorityType fromApiKey(String? raw) {
    return AuthorityType.values.firstWhere(
      (type) => type.apiKey == raw,
      orElse: () => AuthorityType.municipality,
    );
  }
}

/// Municipal authority or collection service discovered via PostGIS 20 km query.
@immutable
class MunicipalAuthority {
  const MunicipalAuthority({
    required this.id,
    required this.name,
    required this.authorityType,
    required this.latitude,
    required this.longitude,
    this.contactPhone,
    this.contactEmail,
    this.address,
    this.serviceRadiusKm = 20.0,
    this.distanceMeters,
  });

  final String id;
  final String name;
  final AuthorityType authorityType;
  final double latitude;
  final double longitude;
  final String? contactPhone;
  final String? contactEmail;
  final String? address;
  final double serviceRadiusKm;
  final double? distanceMeters;

  double? get distanceKm =>
      distanceMeters != null ? distanceMeters! / 1000.0 : null;

  factory MunicipalAuthority.fromJson(Map<String, dynamic> json) {
    return MunicipalAuthority(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      authorityType: AuthorityType.fromApiKey(json['authority_type'] as String?),
      contactPhone: json['contact_phone'] as String?,
      contactEmail: json['contact_email'] as String?,
      address: json['address'] as String?,
      latitude: (json['latitude'] as num?)?.toDouble() ?? 0.0,
      longitude: (json['longitude'] as num?)?.toDouble() ?? 0.0,
      serviceRadiusKm:
          (json['service_radius_km'] as num?)?.toDouble() ?? 20.0,
      distanceMeters: (json['distance_meters'] as num?)?.toDouble(),
    );
  }
}

/// Open waste incident returned by PostGIS duplicate-detection queries.
@immutable
class NearbyWasteIncident {
  const NearbyWasteIncident({
    required this.id,
    required this.primaryCategory,
    required this.status,
    required this.reportCount,
    required this.latitude,
    required this.longitude,
    this.addressText,
    this.distanceMeters,
  });

  final String id;
  final WasteCategory primaryCategory;
  final WasteReportStatus status;
  final int reportCount;
  final double latitude;
  final double longitude;
  final String? addressText;
  final double? distanceMeters;

  factory NearbyWasteIncident.fromJson(Map<String, dynamic> json) {
    final categoryKey = json['primary_category'] as String?;
    final category = WasteCategory.values.firstWhere(
      (item) => item.apiKey == categoryKey,
      orElse: () => WasteCategory.other,
    );

    return NearbyWasteIncident(
      id: json['id'] as String? ?? '',
      primaryCategory: category,
      status: WasteReportStatus.fromApiKey(json['status'] as String?),
      reportCount: (json['report_count'] as num?)?.toInt() ?? 1,
      addressText: json['address_text'] as String?,
      latitude: (json['latitude'] as num?)?.toDouble() ?? 0.0,
      longitude: (json['longitude'] as num?)?.toDouble() ?? 0.0,
      distanceMeters: (json['distance_meters'] as num?)?.toDouble(),
    );
  }
}
