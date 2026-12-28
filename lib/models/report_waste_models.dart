import 'dart:typed_data';

import 'package:flutter/material.dart';

/// Supported waste categories for community waste reporting.
enum WasteCategory {
  plastic(
    label: 'Plastic',
    apiKey: 'plastic',
    icon: Icons.local_drink_outlined,
  ),
  paper(
    label: 'Paper',
    apiKey: 'paper',
    icon: Icons.description_outlined,
  ),
  organic(
    label: 'Organic',
    apiKey: 'organic',
    icon: Icons.compost_rounded,
  ),
  eWaste(
    label: 'E-waste',
    apiKey: 'e_waste',
    icon: Icons.devices_other_rounded,
  ),
  other(
    label: 'Other',
    apiKey: 'other',
    icon: Icons.category_outlined,
  );

  const WasteCategory({
    required this.label,
    required this.apiKey,
    required this.icon,
  });

  final String label;
  final String apiKey;
  final IconData icon;
}

/// Source used to attach a waste photo.
enum PhotoSource {
  camera('Captured via Camera'),
  gallery('Uploaded from Gallery');

  const PhotoSource(this.label);

  final String label;
}

/// UI representation of an attached photo, holding compressed bytes and metadata.
@immutable
class ReportPhotoAttachment {
  const ReportPhotoAttachment({
    required this.source,
    required this.fileName,
    required this.capturedAtLabel,
    this.localPath,
    this.previewBytes,
    this.originalSizeBytes,
    this.compressedSizeBytes,
    this.compressionNote,
  });

  final PhotoSource source;
  final String fileName;
  final String capturedAtLabel;
  final String? localPath;
  final Uint8List? previewBytes;
  final int? originalSizeBytes;
  final int? compressedSizeBytes;
  final String? compressionNote;

  bool get hasPreviewBytes =>
      previewBytes != null && previewBytes!.isNotEmpty;

  String get sizeLabel {
    final bytes = compressedSizeBytes ?? originalSizeBytes ?? previewBytes?.length;
    if (bytes == null || bytes <= 0) return capturedAtLabel;
    if (bytes < 1024) return '$bytes B';
    final kb = bytes / 1024.0;
    if (kb < 1024) return '${kb.toStringAsFixed(0)} KB';
    return '${(kb / 1024.0).toStringAsFixed(1)} MB';
  }
}

/// Structured GPS coordinates with optional reverse-geocoded address.
@immutable
class GpsCoordinates {
  const GpsCoordinates({
    required this.latitude,
    required this.longitude,
    this.address,
    this.areaLabel,
    this.accuracyMeters,
  });

  final double latitude;
  final double longitude;
  final String? address;
  final String? areaLabel;
  final int? accuracyMeters;

  bool get isValid =>
      latitude.isFinite &&
      longitude.isFinite &&
      latitude >= -90 &&
      latitude <= 90 &&
      longitude >= -180 &&
      longitude <= 180;

  String get formattedLatitude => latitude.toStringAsFixed(6);
  String get formattedLongitude => longitude.toStringAsFixed(6);

  String get displayLocation =>
      address ?? areaLabel ?? 'Coordinates captured';

  GpsCoordinates copyWith({
    double? latitude,
    double? longitude,
    String? address,
    String? areaLabel,
    int? accuracyMeters,
  }) {
    return GpsCoordinates(
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      address: address ?? this.address,
      areaLabel: areaLabel ?? this.areaLabel,
      accuracyMeters: accuracyMeters ?? this.accuracyMeters,
    );
  }

  Map<String, dynamic> toJson() => {
        'latitude': latitude,
        'longitude': longitude,
        if (address != null) 'address': address,
        if (areaLabel != null) 'area_label': areaLabel,
        if (accuracyMeters != null) 'accuracy_meters': accuracyMeters,
      };
}

/// Complete report payload structured for local persistence and future Supabase sync.
@immutable
class WasteReportDraft {
  const WasteReportDraft({
    required this.category,
    this.photo,
    this.coordinates,
    this.description = '',
  });

  final WasteCategory category;
  final ReportPhotoAttachment? photo;
  final GpsCoordinates? coordinates;
  final String description;

  bool get hasValidCoordinates => coordinates != null && coordinates!.isValid;

  bool get isReadyToSubmit => photo != null && hasValidCoordinates;

  Map<String, dynamic> toJson() => {
        'category': category.apiKey,
        'description': description.trim(),
        'photo_file_name': photo?.fileName,
        'photo_source': photo?.source.name,
        'location': coordinates?.toJson(),
      };
}
