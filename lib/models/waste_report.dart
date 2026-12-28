import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import 'report_waste_models.dart';

/// Lifecycle status of a community-submitted waste report.
enum WasteReportStatus {
  submitted(label: 'Submitted', apiKey: 'submitted'),
  underReview(label: 'Under Review', apiKey: 'under_review'),
  inProgress(label: 'In Progress', apiKey: 'in_progress'),
  resolved(label: 'Resolved', apiKey: 'resolved');

  const WasteReportStatus({
    required this.label,
    required this.apiKey,
  });

  final String label;
  final String apiKey;

  /// Next logical status in the workflow, or `null` once resolved.
  WasteReportStatus? get nextStatus {
    return switch (this) {
      WasteReportStatus.submitted => WasteReportStatus.underReview,
      WasteReportStatus.underReview => WasteReportStatus.inProgress,
      WasteReportStatus.inProgress => WasteReportStatus.resolved,
      WasteReportStatus.resolved => null,
    };
  }

  static WasteReportStatus fromApiKey(String? raw) {
    if (raw == 'pending') return WasteReportStatus.submitted;
    return WasteReportStatus.values.firstWhere(
      (status) => status.apiKey == raw,
      orElse: () => WasteReportStatus.submitted,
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
    this.imageBytes,
    this.locationLabel,
    this.incidentId,
    this.reporterId,
    this.areaId,
    this.updatedAt,
  });

  final String id;
  final WasteCategory category;
  final String description;
  final String? imagePath;
  final Uint8List? imageBytes;
  final double latitude;
  final double longitude;
  final DateTime reportedAt;
  final WasteReportStatus status;
  final String? locationLabel;
  final String? incidentId;
  final String? reporterId;
  final String? areaId;
  final DateTime? updatedAt;

  LatLng get latLng => LatLng(latitude, longitude);

  bool get hasImage =>
      (imageBytes != null && imageBytes!.isNotEmpty) ||
      (imagePath != null && imagePath!.trim().isNotEmpty);

  WasteReport copyWith({
    String? id,
    WasteCategory? category,
    String? description,
    String? imagePath,
    Uint8List? imageBytes,
    double? latitude,
    double? longitude,
    DateTime? reportedAt,
    WasteReportStatus? status,
    String? locationLabel,
    String? incidentId,
    String? reporterId,
    String? areaId,
    DateTime? updatedAt,
  }) {
    return WasteReport(
      id: id ?? this.id,
      category: category ?? this.category,
      description: description ?? this.description,
      imagePath: imagePath ?? this.imagePath,
      imageBytes: imageBytes ?? this.imageBytes,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      reportedAt: reportedAt ?? this.reportedAt,
      status: status ?? this.status,
      locationLabel: locationLabel ?? this.locationLabel,
      incidentId: incidentId ?? this.incidentId,
      reporterId: reporterId ?? this.reporterId,
      areaId: areaId ?? this.areaId,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  factory WasteReport.fromJson(Map<String, dynamic> json) {
    final categoryKey = json['category'] as String?;
    final category = WasteCategory.values.firstWhere(
      (item) => item.apiKey == categoryKey,
      orElse: () => WasteCategory.other,
    );

    return WasteReport(
      id: json['report_code'] as String? ?? json['id'] as String? ?? '',
      category: category,
      description: json['description'] as String? ?? '',
      imagePath: json['image_path'] as String?,
      latitude: (json['latitude'] as num?)?.toDouble() ?? 0.0,
      longitude: (json['longitude'] as num?)?.toDouble() ?? 0.0,
      reportedAt: DateTime.tryParse(json['reported_at'] as String? ?? '') ??
          DateTime.now(),
      status: WasteReportStatus.fromApiKey(json['status'] as String?),
      locationLabel:
          json['address_text'] as String? ?? json['location_label'] as String?,
      incidentId: json['incident_id'] as String?,
      reporterId: json['reporter_id'] as String?,
      areaId: json['ward_id'] as String? ?? json['area_id'] as String?,
      updatedAt: DateTime.tryParse(json['updated_at'] as String? ?? ''),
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
