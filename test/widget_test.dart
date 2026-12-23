import 'package:ecocycle/main.dart';
import 'package:ecocycle/models/report_waste_models.dart';
import 'package:ecocycle/screens/report_waste_screen.dart';
import 'package:ecocycle/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('EcoCycle home screen renders all sections and bottom navigation',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(const EcoCycleApp());

    expect(find.text('EcoCycle', findRichText: true), findsOneWidget);
    expect(find.text('Welcome back, Maya'), findsOneWidget);
    expect(find.text('Cleanliness Overview'), findsOneWidget);
    expect(find.text('92'), findsOneWidget);
    expect(find.text('Report Waste'), findsOneWidget);
    expect(find.text('Nearby Waste Hotspots'), findsOneWidget);
    expect(find.text('Oakwood Park North Gate'), findsOneWidget);
    expect(find.text('Waste Management Tips'), findsOneWidget);
    expect(find.text('Rinse & dry recyclables first'), findsOneWidget);

    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Map'), findsOneWidget);
    expect(find.text('Reports'), findsOneWidget);
    expect(find.text('Profile'), findsOneWidget);
  });

  testWidgets('EcoCycle home screen adapts cleanly to narrow phone viewport',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(const EcoCycleApp());

    expect(find.text('EcoCycle', findRichText: true), findsOneWidget);
    expect(find.text('Cleanliness Overview'), findsOneWidget);
    expect(find.text('Report Waste'), findsOneWidget);
  });

  testWidgets('EcoCycle home screen adapts cleanly to wide tablet viewport',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1024, 768));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(const EcoCycleApp());

    expect(find.text('Cleanliness Overview'), findsOneWidget);
    expect(find.text('Next Collection Window'), findsOneWidget);
    expect(find.text('Nearby Waste Hotspots'), findsOneWidget);
    expect(find.text('Waste Management Tips'), findsOneWidget);
  });

  testWidgets('Bottom navigation switches tabs and Report Waste opens screen',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(const EcoCycleApp());

    await tester.tap(find.text('Map'));
    await tester.pump();
    expect(find.text('Waste Map'), findsOneWidget);

    await tester.tap(find.text('Reports'));
    await tester.pump();
    expect(
      find.text('Track submitted waste reports and resolution status here.'),
      findsOneWidget,
    );

    await tester.tap(find.text('Profile'));
    await tester.pump();
    expect(
      find.text('Manage your eco points, badges, and district preferences.'),
      findsOneWidget,
    );

    await tester.tap(find.text('Home'));
    await tester.pump();

    await tester.tap(find.text('Report Waste'));
    await tester.pumpAndSettle();
    expect(find.text('Photo Evidence'), findsOneWidget);
    expect(find.text('Submit Report'), findsOneWidget);
  });

  testWidgets('ReportWasteScreen handles photo, category, GPS, notes, and submit',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    WasteReportDraft? submittedDraft;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: ReportWasteScreen(
          onSubmitDraft: (draft) => submittedDraft = draft,
        ),
      ),
    );

    // Categories are all present.
    expect(find.text('Plastic'), findsOneWidget);
    expect(find.text('Paper'), findsOneWidget);
    expect(find.text('Organic'), findsOneWidget);
    expect(find.text('E-waste'), findsOneWidget);
    expect(find.text('Other'), findsOneWidget);

    // Capture camera photo, then switch to gallery upload.
    await tester.tap(find.text('Capture Photo'));
    await tester.pump();
    expect(find.text('Captured via Camera'), findsOneWidget);
    expect(find.text('ecocycle_cam_01.jpg'), findsOneWidget);

    await tester.tap(find.text('Upload Gallery'));
    await tester.pump();
    expect(find.text('Uploaded from Gallery'), findsOneWidget);
    expect(find.text('ecocycle_gallery_01.jpg'), findsOneWidget);

    // Select E-waste category.
    await tester.ensureVisible(find.text('E-waste'));
    await tester.tap(find.text('E-waste'));
    await tester.pump();

    // Capture GPS coordinates.
    await tester.ensureVisible(find.text('Capture Current GPS Location'));
    await tester.tap(find.text('Capture Current GPS Location'));
    await tester.pump();
    expect(find.text('12.971599'), findsOneWidget);
    expect(find.text('77.594566'), findsOneWidget);
    expect(find.text('GPS Locked'), findsOneWidget);

    // Enter optional description.
    await tester.ensureVisible(find.byType(TextField));
    await tester.enterText(
      find.byType(TextField),
      'Discarded power bank near park bench.',
    );
    await tester.pump();

    // Submit report.
    await tester.ensureVisible(find.text('Submit Report'));
    await tester.tap(find.text('Submit Report'));
    await tester.pumpAndSettle();

    expect(submittedDraft, isNotNull);
    expect(submittedDraft!.category, WasteCategory.eWaste);
    expect(submittedDraft!.photo?.source, PhotoSource.gallery);
    expect(submittedDraft!.coordinates?.latitude, 12.971599);
    expect(
      submittedDraft!.description,
      'Discarded power bank near park bench.',
    );
    expect(find.text('Report Ready for Submission'), findsOneWidget);
  });

  testWidgets('ReportWasteScreen adapts cleanly to narrow and wide viewports',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const ReportWasteScreen(),
      ),
    );
    expect(find.text('Photo Evidence'), findsOneWidget);
    expect(find.text('GPS Location'), findsOneWidget);

    await tester.binding.setSurfaceSize(const Size(1024, 768));
    await tester.pump();
    expect(find.text('Photo Evidence'), findsOneWidget);
    expect(find.text('Waste Category'), findsOneWidget);
    expect(find.text('Submit Report'), findsOneWidget);
  });
}
