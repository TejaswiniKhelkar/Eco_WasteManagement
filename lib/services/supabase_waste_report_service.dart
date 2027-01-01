import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';
import '../models/authority_models.dart';
import '../models/report_waste_models.dart';
import '../models/waste_report.dart';
import '../models/waste_report_query.dart';
import '../utils/waste_report_filter.dart';
import 'waste_report_service.dart';

/// Supabase (PostgreSQL + PostGIS + Storage) implementation of [WasteReportService].
class SupabaseWasteReportService implements WasteReportService {
  SupabaseWasteReportService({
    required this.client,
  });

  final SupabaseClient client;
  final ValueNotifier<int> _changes = ValueNotifier<int>(0);

  @override
  ValueListenable<int> get changes => _changes;

  @override
  Future<List<WasteReport>> fetchReports({
    WasteCategory? categoryFilter,
    WasteReportStatus? statusFilter,
  }) {
    return queryReports(
      WasteReportQuery(
        category: categoryFilter,
        status: statusFilter,
      ),
    );
  }

  @override
  Future<List<WasteReport>> queryReports(
    WasteReportQuery query, {
    DateTime? referenceDate,
  }) async {
    var builder = client.from('waste_reports').select(
          'id, report_code, incident_id, reporter_id, ward_id, category, '
          'description, latitude, longitude, address_text, status, '
          'reported_at, updated_at, report_images(storage_path, image_kind)',
        );

    if (query.status != null) {
      builder = builder.eq('status', query.status!.apiKey);
    }
    if (query.category != null) {
      builder = builder.eq('category', query.category!.apiKey);
    }

    final dateRange = query.resolveDateRange(referenceDate: referenceDate);
    if (dateRange != null) {
      builder = builder
          .gte('reported_at', dateRange.start.toUtc().toIso8601String())
          .lte('reported_at', dateRange.end.toUtc().toIso8601String());
    }

    final rows = await builder.order(
      'reported_at',
      ascending: query.sortOrder == ReportSortOrder.oldestFirst,
    );

    final mapped = await Future.wait(
      rows.map((row) => _mapReportRow(row)),
    );

    return WasteReportFilterEngine.apply(
      mapped,
      query,
      referenceDate: referenceDate,
    );
  }

  @override
  Future<WasteReport?> fetchReportById(String id) async {
    final rows = await client
        .from('waste_reports')
        .select(
          'id, report_code, incident_id, reporter_id, ward_id, category, '
          'description, latitude, longitude, address_text, status, '
          'reported_at, updated_at, report_images(storage_path, image_kind)',
        )
        .or('id.eq.$id,report_code.eq.$id')
        .limit(1);

    if (rows.isEmpty) return null;
    return _mapReportRow(rows.first);
  }

  @override
  Future<WasteReport> submitReport(WasteReportDraft draft) async {
    final photo = draft.photo;
    final coordinates = draft.coordinates;
    if (photo == null || coordinates == null) {
      throw ArgumentError(
        'Both photo evidence and GPS coordinates are required to submit.',
      );
    }

    final userId = client.auth.currentUser?.id;
    if (userId == null) {
      throw StateError('Authentication is required to submit a report.');
    }

    String? uploadedPath;
    final previewBytes = photo.previewBytes;
    if (previewBytes != null && previewBytes.isNotEmpty) {
      final safeName = photo.fileName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
      uploadedPath =
          '$userId/${DateTime.now().millisecondsSinceEpoch}_$safeName';

      await client.storage.from(SupabaseConfig.reportImagesBucket).uploadBinary(
            uploadedPath,
            previewBytes,
            fileOptions: const FileOptions(
              contentType: 'image/jpeg',
              upsert: false,
            ),
          );
    }

    final response = await client.rpc(
      'create_citizen_waste_report',
      params: {
        'p_category': draft.category.apiKey,
        'p_description': draft.description.trim(),
        'p_latitude': coordinates.latitude,
        'p_longitude': coordinates.longitude,
        'p_address_text': coordinates.address ?? coordinates.areaLabel,
        'p_ward_id': draft.wardId,
        'p_storage_path': uploadedPath,
        'p_image_byte_size': previewBytes?.length,
      },
    );

    final row = response as Map<String, dynamic>;
    final created = WasteReport.fromJson({
      ...row,
      'image_path': uploadedPath,
    }).copyWith(imageBytes: previewBytes);

    _changes.value++;
    return created;
  }

  @override
  Future<WasteReport> updateReportStatus({
    required String reportId,
    required WasteReportStatus status,
  }) async {
    final existing = await fetchReportById(reportId);
    if (existing == null || existing.incidentId == null) {
      throw StateError('Waste report "$reportId" was not found.');
    }

    await client.rpc(
      'transition_incident_status',
      params: {
        'p_incident_id': existing.incidentId,
        'p_to_status': status.apiKey,
      },
    );

    final refreshed = await fetchReportById(reportId);
    _changes.value++;
    return refreshed ?? existing.copyWith(status: status);
  }

  /// Checks for open incidents matching [category] within [radiusMeters] (default 50 m).
  Future<List<NearbyWasteIncident>> findNearbyOpenIncidents({
    required double latitude,
    required double longitude,
    required WasteCategory category,
    double radiusMeters = 50,
  }) async {
    final result = await client.rpc(
      'find_nearby_open_incidents',
      params: {
        'p_latitude': latitude,
        'p_longitude': longitude,
        'p_category': category.apiKey,
        'p_radius_meters': radiusMeters,
      },
    );

    final rows = (result as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>();

    return rows
        .map(NearbyWasteIncident.fromJson)
        .toList(growable: false);
  }

  Future<WasteReport> _mapReportRow(Map<String, dynamic> row) async {
    final images = (row['report_images'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .toList();

    String? signedImageUrl;
    if (images.isNotEmpty) {
      final evidence = images.firstWhere(
        (img) => img['image_kind'] == 'evidence',
        orElse: () => images.first,
      );
      final storagePath = evidence['storage_path'] as String?;
      if (storagePath != null && storagePath.isNotEmpty) {
        try {
          signedImageUrl = await client.storage
              .from(SupabaseConfig.reportImagesBucket)
              .createSignedUrl(storagePath, 3600);
        } catch (_) {
          signedImageUrl = storagePath;
        }
      }
    }

    return WasteReport.fromJson({
      ...row,
      'image_path': ?signedImageUrl,
    });
  }
}
