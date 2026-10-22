import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:objectbox/objectbox.dart' as obx;

import 'package:Easify/models/product.dart';
import 'package:Easify/models/store_config.dart';
import 'package:Easify/objectbox.dart';
import 'package:Easify/objectbox.g.dart';
import 'package:Easify/providers/dashboard_provider.dart';
import 'package:Easify/screens/settings_screen.dart';

/// Batch 13 — P67: the ghost count in "Majoration des Prix".
///
/// Owner's report (2026-10-22): *"it says 2 products even tho none is
/// selected which means it keeps counting old products i already deleted
/// is that good or error"* — it's an error.
///
/// The surge list stores product **IDs**. Deleting a product used to
/// leave its dead ID behind forever, so the button said "2 Produits"
/// while the selection dialog showed zero checked boxes (it only lists
/// products that exist). Dead IDs never matched a live order (money was
/// never wrong — ObjectBox IDs aren't reused), but the count lied.
///
/// The fix: on load **and** on save, drop every ID whose product no
/// longer exists and persist the cleaned list.
void main() {
  final storeAvailable = Platform.environment['PATH']?.split(';').any(
          (d) => File('$d/objectbox.dll').existsSync()) ??
      false;
  final storeSkip = storeAvailable
      ? null
      : 'objectbox.dll not on PATH — build windows debug and add '
          'build\\windows\\x64\\runner\\Debug to PATH';

  /// Fresh store + config whose surge list holds two REAL products, then
  /// returns the ids so the test can delete some of them.
  ({ObjectBox box, obx.Store store, int firstId, int secondId})
      setUpWithTwoSelected() {
    final tmpDir = Directory.systemTemp.createTempSync('easify_b13_surge');
    final store = obx.Store(getObjectBoxModel(), directory: tmpDir.path);
    final box = ObjectBox.attach(store);

    final firstId = box.productBox
        .put(Product(name: 'Thé', price: 8.0, isAvailable: true));
    final secondId = box.productBox
        .put(Product(name: 'Café', price: 12.0, isAvailable: true));

    box.storeConfigBox.put(StoreConfig(
      isSurgePriceEnabled: true,
      surgePriceAmount: 2.0,
      surgeProductIds: [firstId, secondId],
    ));
    return (box: box, store: store, firstId: firstId, secondId: secondId);
  }

  Future<void> pumpSection(WidgetTester tester, ObjectBox box) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(ProviderScope(
      overrides: [objectBoxProvider.overrideWithValue(box)],
      child: const MaterialApp(
        home: Scaffold(body: SurgePriceSettingsSection()),
      ),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets(
      'P67: deleting every selected product clears the count (no ghosts)',
      (tester) async {
    final (:box, :store, :firstId, :secondId) = setUpWithTwoSelected();

    // The owner deleted both products from the catalog…
    box.productBox.remove(firstId);
    box.productBox.remove(secondId);

    await pumpSection(tester, box);

    // …the button must tell the truth: nothing is selected any more.
    expect(find.text('Choisir Produits'), findsOneWidget,
        reason: 'Dead IDs must not be counted — the old code showed '
            '"2 Produits" with zero products in existence');
    expect(find.text('2 Produits'), findsNothing);

    // And the cleaned list is written back, so it stays truthful.
    final saved = box.storeConfigBox.getAll().first;
    expect(saved.surgeProductIds, isEmpty,
        reason: 'The dead IDs must be persisted as gone, not kept alive');
    expect(saved.isSurgePriceEnabled, isTrue,
        reason: 'Only the product list is cleaned — the switch stays');
    expect(saved.surgePriceAmount, 2.0,
        reason: 'Only the product list is cleaned — the amount stays');

    store.close();
  }, skip: storeSkip != null);

  testWidgets('P67: the products that still exist keep their place',
      (tester) async {
    final (:box, :store, :firstId, :secondId) = setUpWithTwoSelected();

    // Deleted ONE of the two (say the Café).
    box.productBox.remove(secondId);

    await pumpSection(tester, box);

    // The surviving Thé still counts.
    expect(find.text('1 Produits'), findsOneWidget,
        reason: 'Only the ghost of the deleted product may disappear');
    expect(find.text('2 Produits'), findsNothing);
    expect(find.text('Choisir Produits'), findsNothing);

    final saved = box.storeConfigBox.getAll().first;
    expect(saved.surgeProductIds, [firstId]);

    store.close();
  }, skip: storeSkip != null);
}
