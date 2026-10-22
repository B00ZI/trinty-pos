import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:objectbox/objectbox.dart' as obx;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:Easify/objectbox.dart';
import 'package:Easify/objectbox.g.dart';
import 'package:Easify/widgets/business_day_settings.dart';

/// Batch 12 — P66: the Horaires hours are chosen from a plain list of
/// whole hours (00:00 … 23:00).
///
/// The owner: "just a simple timer where u can scroll to chose time —
/// we can just show 7 00 8 00, no need for 8.30 since we use those
/// times just to calculate the reset time, so u can just put clear
/// list of times."
///
/// So: the Material clock widget is gone; picking an hour updates the
/// reset line immediately, and a minute saved by the old picker is
/// rounded down to the hour.
void main() {
  final storeAvailable = Platform.environment['PATH']?.split(';').any(
          (d) => File('$d/objectbox.dll').existsSync()) ??
      false;
  final storeSkip = storeAvailable
      ? null
      : 'objectbox.dll not on PATH — build windows debug and add '
          'build\\windows\\x64\\runner\\Debug to PATH';

  testWidgets('P66: choosing 07:00 from the list moves the reset time',
      (tester) async {
    // Real tablet size — the P66c spacing + big labels would push the
    // open hours list past the default 800x600 test window.
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({
      'biz_day_mode': 'hours',
      'biz_open_h': 8,
      'biz_close_h': 20,
    });

    final tmpDir = Directory.systemTemp.createTempSync('easify_b12_hours');
    final store = obx.Store(getObjectBoxModel(), directory: tmpDir.path);
    final objectbox = ObjectBox.attach(store);

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: BusinessDaySettingsWidget(objectbox: objectbox),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    // No clock widget anywhere — a list of hours instead.
    expect(find.text('Heure d\'ouverture'), findsOneWidget);
    expect(find.text('Heure de fermeture'), findsOneWidget);
    expect(find.text('07:00'), findsNothing,
        reason: 'the list is closed until you open it');

    // Open the "ouverture" list and pick 07:00.
    await tester.tap(find.text('08:00'));
    await tester.pumpAndSettle();
    expect(find.text('07:00'), findsOneWidget,
        reason: 'a clear list of whole hours');
    await tester.tap(find.text('07:00').last);
    await tester.pumpAndSettle();

    // 07:00 → 20:00 closed = 11 h; middle of the closed hours = 01:30.
    expect(find.text('Votre journée démarre à 01h30'), findsOneWidget);

    // Save → whole hours are what lands in the preferences.
    await tester.tap(find.text('Enregistrer les horaires'));
    await tester.pumpAndSettle();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt('biz_open_h'), 7);
    expect(prefs.getInt('biz_open_m'), 0);
    expect(prefs.getInt('biz_close_h'), 20);

    store.close();
    tmpDir.deleteSync(recursive: true);
  }, skip: storeSkip != null);

  testWidgets('P66: a minute saved by the old clock picker is rounded down',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'biz_day_mode': 'hours',
      'biz_open_h': 9,
      'biz_open_m': 30, // old clock picker value
      'biz_close_h': 18,
      'biz_close_m': 0,
    });

    final tmpDir = Directory.systemTemp.createTempSync('easify_b12_round');
    final store = obx.Store(getObjectBoxModel(), directory: tmpDir.path);
    final objectbox = ObjectBox.attach(store);

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: BusinessDaySettingsWidget(objectbox: objectbox),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('09:00'), findsOneWidget,
        reason: 'the old 09:30 becomes 09:00');
    expect(find.text('18:00'), findsOneWidget);
    expect(tester.takeException(), isNull);

    store.close();
    tmpDir.deleteSync(recursive: true);
  }, skip: storeSkip != null);
}
