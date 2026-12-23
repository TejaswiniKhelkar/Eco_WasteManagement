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

/// UI representation of an attached photo, structured for future file/XFile integration.
@immutable
class ReportPhotoAttachment {
  const ReportPhotoAttachment({
    required this.source,
    required this.fileName,
    required this.capturedAtLabel,
    this.localPath,
  });

  final PhotoSource source;
  final String fileName;
  final String capturedAtLabel;
  final String? localPath;
}

/// Structured GPS coordinates ready for backend serialization.
@immutable
class GpsCoordinates {
  const GpsCoordinates({
    required this.latitude,
    required this.longitude,
    this.areaLabel,
    this.accuracyMeters,
  });

  final double latitude;
  final double longitude;
  final String? areaLabel;
  final int? accuracyMeters;

  String get formattedLatitude => latitude.toStringAsFixed(6);
  String get formattedLongitude => longitude.toStringAsFixed(6);

  Map<String, dynamic> toJson() => {
        'latitude': latitude,
        'longitude': longitude,
        if (areaLabel != null) 'area_label': areaLabel,
        if (accuracyMeters != null) 'accuracy_meters': accuracyMeters,
      };
}

/// Complete report payload structured for future API submission.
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

  bool get isReadyToSubmit => photo != null && coordinates != null;

  Map<String, dynamic> toJson() => {
        'category': category.apiKey,
        'description': description.trim(),
        'photo_file_name': photo?.fileName,
        'photo_source': photo?.source.name,
        'location': coordinates?.toJson(),
      };
}
