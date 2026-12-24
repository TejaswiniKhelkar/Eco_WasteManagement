import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import 'report_waste_models.dart';

/// Lifecycle status of a community-submitted waste report.
enum WasteReportStatus {
  pending(label: 'Pending', apiKey: 'pending'),
  inProgress(label: 'In Progress', apiKey: 'in_progress'),
  resolved(label: 'Resolved', apiKey: 'resolved');

  const WasteReportStatus({
    required this.label,
    required this.apiKey,
  });

  final String label;
  final String apiKey;

  static WasteReportStatus fromApiKey(String? raw) {
    return WasteReportStatus.values.firstWhere(
      (status) => status.apiKey == raw,
      orElse: () => WasteReportStatus.pending,
    );
  }
}

/// Core domain model representing a reported waste hotspot on EcoCycle.
@immutable
class WasteReport {
  const WasteReport({
    required this.id,
    required this.category,
    required this.description,
    required this.latitude,
    required this.longitude,
    required this.reportedAt,
    required this.status,
    this.imagePath,
    this.locationLabel,
  });

  final String id;
  final WasteCategory category;
  final String description;
  final String? imagePath;
  final double latitude;
  final double longitude;
  final DateTime reportedAt;
  final WasteReportStatus status;
  final String? locationLabel;

  LatLng get latLng => LatLng(latitude, longitude);

  bool get hasImage => imagePath != null && imagePath!.trim().isNotEmpty;

  WasteReport copyWith({
    String? id,
    WasteCategory? category,
    String? description,
    String? imagePath,
    double? latitude,
    double? longitude,
    DateTime? reportedAt,
    WasteReportStatus? status,
    String? locationLabel,
  }) {
    return WasteReport(
      id: id ?? this.id,
      category: category ?? this.category,
      description: description ?? this.description,
      imagePath: imagePath ?? this.imagePath,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      reportedAt: reportedAt ?? this.reportedAt,
      status: status ?? this.status,
      locationLabel: locationLabel ?? this.locationLabel,
    );
  }

  factory WasteReport.fromJson(Map<String, dynamic> json) {
    final categoryKey = json['category'] as String?;
    final category = WasteCategory.values.firstWhere(
      (item) => item.apiKey == categoryKey,
      orElse: () => WasteCategory.other,
    );

    return WasteReport(
      id: json['id'] as String? ?? '',
      category: category,
      description: json['description'] as String? ?? '',
      imagePath: json['image_path'] as String?,
      latitude: (json['latitude'] as num?)?.toDouble() ?? 0.0,
      longitude: (json['longitude'] as num?)?.toDouble() ?? 0.0,
      reportedAt: DateTime.tryParse(json['reported_at'] as String? ?? '') ??
          DateTime.now(),
      status: WasteReportStatus.fromApiKey(json['status'] as String?),
      locationLabel: json['location_label'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'category': category.apiKey,
        'description': description,
        if (imagePath != null) 'image_path': imagePath,
        'latitude': latitude,
        'longitude': longitude,
        'reported_at': reportedAt.toIso8601String(),
        'status': status.apiKey,
        if (locationLabel != null) 'location_label': locationLabel,
      };
}
