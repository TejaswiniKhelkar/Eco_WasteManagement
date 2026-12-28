import 'package:ecocycle/config/supabase_config.dart';
import 'package:ecocycle/models/authority_models.dart';
import 'package:ecocycle/models/report_waste_models.dart';
import 'package:ecocycle/models/waste_report.dart';
import 'package:ecocycle/services/auth_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('SupabaseConfig defaults unconfigured without exposing secrets', () {
    expect(SupabaseConfig.url, isEmpty);
    expect(SupabaseConfig.anonKey, isEmpty);
    expect(SupabaseConfig.isConfigured, isFalse);
    expect(SupabaseConfig.reportImagesBucket, 'waste-report-images');
  });

  test('MunicipalAuthority and NearbyWasteIncident deserialize PostGIS RPC JSON',
      () {
    final authority = MunicipalAuthority.fromJson({
      'id': 'auth-1',
      'name': 'Greenwood Municipal Ward Office',
      'authority_type': 'collection_service',
      'contact_phone': '+91-80-5550100',
      'address': 'Sector 4 Civic Center',
      'latitude': 12.9716,
      'longitude': 77.5946,
      'service_radius_km': 20,
      'distance_meters': 3450.0,
    });

    expect(authority.id, 'auth-1');
    expect(authority.authorityType, AuthorityType.collectionService);
    expect(authority.distanceKm, closeTo(3.45, 0.001));

    final incident = NearbyWasteIncident.fromJson({
      'id': 'inc-42',
      'primary_category': 'e_waste',
      'status': 'under_review',
      'report_count': 3,
      'address_text': 'Greenwood Metro Plaza',
      'latitude': 12.97461,
      'longitude': 77.59128,
      'distance_meters': 18.5,
    });

    expect(incident.id, 'inc-42');
    expect(incident.primaryCategory, WasteCategory.eWaste);
    expect(incident.status, WasteReportStatus.underReview);
    expect(incident.reportCount, 3);
    expect(incident.distanceMeters, 18.5);
  });

  test('WasteReport and AppUserRole parse Supabase relational fields', () {
    final report = WasteReport.fromJson({
      'id': 'uuid-123',
      'report_code': 'RPT-2001',
      'incident_id': 'inc-42',
      'reporter_id': 'user-9',
      'ward_id': 'ward-4',
      'category': 'organic',
      'description': 'Market scraps piled near gate.',
      'latitude': 12.96982,
      'longitude': 77.59194,
      'address_text': '5th Ave Farmers Market',
      'status': 'in_progress',
      'reported_at': '2026-12-28T06:30:00Z',
      'updated_at': '2026-12-28T07:00:00Z',
    });

    expect(report.id, 'RPT-2001');
    expect(report.incidentId, 'inc-42');
    expect(report.reporterId, 'user-9');
    expect(report.areaId, 'ward-4');
    expect(report.locationLabel, '5th Ave Farmers Market');
    expect(report.status, WasteReportStatus.inProgress);
    expect(report.updatedAt, isNotNull);

    final legacyAreaReport = WasteReport.fromJson({
      'id': 'uuid-124',
      'area_id': 'area-legacy',
      'category': 'plastic',
    });
    expect(legacyAreaReport.areaId, 'area-legacy');

    expect(
      AppUserRole.fromApiKey('municipal_authority'),
      AppUserRole.municipalAuthority,
    );
    expect(
      AppUserRole.fromApiKey('collection_team'),
      AppUserRole.collectionTeam,
    );
    expect(AppUserRole.fromApiKey(null), AppUserRole.citizen);
  });
}
