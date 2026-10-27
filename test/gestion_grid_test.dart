import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:objectbox/objectbox.dart' as obx;

import 'package:Easify/models/app_user.dart';
import 'package:Easify/models/category.dart';
import 'package:Easify/models/product.dart';
import 'package:Easify/objectbox.dart';
import 'package:Easify/objectbox.g.dart';
import 'package:Easify/providers/dashboard_provider.dart';
import 'package:Easify/screens/management_screen.dart';
import 'package:Easify/widgets/admin_pin_dialog.dart';
import 'package:Easify/widgets/category_card.dart';
import 'package:Easify/widgets/product_card.dart';

/// Gestion redesign (owner, 2026-10-26, second pass):
///
///  * products in a bigger Commande-style grid (image + title + price +
///    category) with a row-2 strip of category filter CARDS (image +
///    name + « N produits ») sitting on the plain background;
///  * tap = edit dialog, hold = multi-select → bulk delete (P06 PIN);
///  * header = big icon⇒text tab buttons + the export button (the search
///    field and the Réordonner row were dropped);
///  * categories as BIG image cards with a live count, tap = edit,
///    hold = select; no delete icon on the card — selection is the
///    delete path (P21 guard runs before any PIN).
void main() {
  final storeAvailable = Platform.environment['PATH']
          ?.split(';')
          .any((d) => File('$d/objectbox.dll').existsSync()) ??
      false;
  final storeSkip = storeAvailable
      ? null
      : 'objectbox.dll not on PATH — build windows debug and add '
          'build\\windows\\x64\\runner\\Debug to PATH';

  /// Three categories + four products (one extra, one orphan category).
  ({ObjectBox box, obx.Store store}) seededStore() {
    final tmpDir = Directory.systemTemp.createTempSync('easify_gestion');
    final store = obx.Store(getObjectBoxModel(), directory: tmpDir.path);
    final box = ObjectBox.attach(store);
    box.categoryBox.putMany([
      Category(name: 'Boissons', displayOrder: 0),
      Category(name: 'Cafés', displayOrder: 1),
      Category(name: 'Entrées', displayOrder: 2),
    ]);
    box.productBox.putMany([
      Product(name: 'Thé à la menthe', price: 10, category: 'Boissons'),
      Product(name: 'Cappuccino', price: 15, category: 'Cafés'),
      Product(name: 'Express', price: 8, category: 'Cafés'),
      Product(name: 'Lait', price: 2, category: 'Extra'),
    ]);
    return (box: box, store: store);
  }

  /// An admin with PIN 0000 — the bulk delete goes through the P06 gate.
  void addAdmin(ObjectBox box) {
    final (hash, salt) = AppUser.hashPin('0000');
    box.userBox
        .put(AppUser(name: 'Admin', pin: hash, pinSalt: salt, isAdmin: true));
  }

  Future<void> pumpGestion(WidgetTester tester, ObjectBox box) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(ProviderScope(
      overrides: [objectBoxProvider.overrideWithValue(box)],
      child: const MaterialApp(home: ManagementScreen(showBackButton: false)),
    ));
    await tester.pumpAndSettle();
  }

  /// A product card by its name (the name appears only on its own card).
  Finder productCard(String name) => find.ancestor(
      of: find.text(name), matching: find.byType(ProductCard));

  /// A category card by its name.
  Finder categoryCard(String name) => find.ancestor(
      of: find.text(name), matching: find.byType(CategoryCard));

  /// A category filter card inside the row-2 strip.
  Finder filterCard(String label) => find.descendant(
        of: find.byKey(const Key('gestion-category-filters')),
        matching: find.ancestor(
            of: find.text(label), matching: find.byType(GestureDetector)),
      );

  testWidgets(
      'products live in a grid with image, title, price AND category — '
      'the filter cards carry the per-category counts', (tester) async {
    final (:box, :store) = seededStore();
    addTearDown(store.close);
    await pumpGestion(tester, box);

    // The header: big icon ⇒ text tabs + the export button, NO search.
    expect(find.text('Produits'), findsOneWidget);
    expect(find.text('Catégories'), findsOneWidget);
    expect(find.byTooltip('Sauvegarde'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);

    // A grid, never the old one-under-another list.
    expect(find.byType(GridView), findsOneWidget);
    expect(find.byType(ListView), findsNothing);
    expect(find.byType(ProductCard), findsNWidgets(4),
        reason: 'every product is a card — extras included');

    // The card shows price + category under the title.
    final theCard = productCard('Thé à la menthe');
    expect(find.descendant(of: theCard, matching: find.text('10.00 DH')),
        findsOneWidget);
    expect(find.descendant(of: theCard, matching: find.text('Boissons')),
        findsOneWidget, reason: 'the owner sees where the product lives');

    // Row 2: filter cards — Tous (4 produits) + one per category with
    // its live product count.
    expect(find.byKey(const Key('gestion-category-filters')), findsOneWidget);
    expect(filterCard('Tous'), findsOneWidget);
    expect(
        find.descendant(
            of: filterCard('Tous'), matching: find.text('4 produits')),
        findsOneWidget);
    expect(
        find.descendant(
            of: filterCard('Cafés'), matching: find.text('2 produits')),
        findsOneWidget);
  }, skip: storeSkip != null);

  testWidgets('a tap on a product opens the edit dialog', (tester) async {
    final (:box, :store) = seededStore();
    addTearDown(store.close);
    await pumpGestion(tester, box);

    await tester.tap(productCard('Thé à la menthe'));
    await tester.pumpAndSettle();
    expect(find.text('Modifier Produit'), findsOneWidget,
        reason: 'tap = edit (the old hold-to-edit AppBar mode is gone)');

    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(find.text('Modifier Produit'), findsNothing);
  }, skip: storeSkip != null);

  testWidgets('the category filter cards filter the grid, Tous restores it',
      (tester) async {
    final (:box, :store) = seededStore();
    addTearDown(store.close);
    await pumpGestion(tester, box);

    await tester.tap(filterCard('Cafés'));
    await tester.pumpAndSettle();
    expect(find.byType(ProductCard), findsNWidgets(2));
    expect(productCard('Thé à la menthe'), findsNothing);
    expect(productCard('Express'), findsOneWidget);

    await tester.tap(filterCard('Tous'));
    await tester.pumpAndSettle();
    expect(find.byType(ProductCard), findsNWidgets(4));
  }, skip: storeSkip != null);

  testWidgets(
      'a hold opens multi-select — taps tick cards, ✕ leaves, no FAB '
      'while ticking', (tester) async {
    final (:box, :store) = seededStore();
    addTearDown(store.close);
    await pumpGestion(tester, box);

    await tester.longPress(productCard('Thé à la menthe'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('gestion-select-delete')), findsOneWidget,
        reason: 'the selection bar replaced the filter cards');
    expect(find.byKey(const Key('gestion-category-filters')), findsNothing);
    expect(find.byType(FloatingActionButton), findsNothing);
    expect(find.text('1 produit sélectionné'), findsOneWidget);

    // Tap another card → ticked; tap it again → unticked.
    await tester.tap(productCard('Cappuccino'));
    await tester.pumpAndSettle();
    expect(find.text('2 produits sélectionnés'), findsOneWidget);
    await tester.tap(productCard('Cappuccino'));
    await tester.pumpAndSettle();
    expect(find.text('1 produit sélectionné'), findsOneWidget);

    // A tap while ticking must NEVER open the edit dialog.
    expect(find.text('Modifier Produit'), findsNothing);

    await tester.tap(find.byKey(const Key('gestion-select-cancel')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('gestion-select-delete')), findsNothing);
    expect(find.byKey(const Key('gestion-category-filters')), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsOneWidget);
  }, skip: storeSkip != null);

  testWidgets(
      'bulk delete asks the admin PIN once, then one confirm — and only '
      'the ticked products die', (tester) async {
    final (:box, :store) = seededStore();
    addTearDown(store.close);
    addAdmin(box);
    await pumpGestion(tester, box);

    await tester.longPress(productCard('Thé à la menthe'));
    await tester.pumpAndSettle();
    await tester.tap(productCard('Cappuccino'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('gestion-select-delete')));
    await tester.pumpAndSettle();

    // The P06 gate: one PIN prompt for the whole batch.
    expect(find.byType(AdminPinDialog), findsOneWidget);
    final zero = find.descendant(
        of: find.byType(AdminPinDialog), matching: find.text('0'));
    for (var i = 0; i < 4; i++) {
      await tester.tap(zero);
      await tester.pump();
    }
    await tester.pumpAndSettle();

    // One confirm naming the count.
    expect(find.text('Supprimer 2 produits ?'), findsOneWidget);
    await tester.tap(find.descendant(
        of: find.byType(AlertDialog), matching: find.text('Supprimer')));
    await tester.pumpAndSettle();

    final names =
        box.productBox.getAll().map((p) => p.name).toList(growable: false);
    expect(names, hasLength(2));
    expect(names, contains('Express'));
    expect(names, contains('Lait'));
    expect(find.byType(ProductCard), findsNWidgets(2));
    expect(find.byType(FloatingActionButton), findsOneWidget,
        reason: 'the select mode closed itself');
  }, skip: storeSkip != null);

  testWidgets(
      'categories: BIG image cards with a live « N produits » count, '
      'tap = edit, hold = select', (tester) async {
    final (:box, :store) = seededStore();
    addTearDown(store.close);
    await pumpGestion(tester, box);

    await tester.tap(find.text('Catégories'));
    await tester.pumpAndSettle();

    // Big image grid + the live counter (P21 name link).
    expect(find.byType(CategoryCard), findsNWidgets(3));
    expect(find.descendant(of: categoryCard('Cafés'), matching: find.text('2 produits')),
        findsOneWidget);
    expect(find.descendant(of: categoryCard('Entrées'), matching: find.text('0 produits')),
        findsOneWidget);
    // No delete icon on the card — selection is the delete path.
    expect(find.descendant(
        of: categoryCard('Cafés'), matching: find.byIcon(Icons.delete)),
        findsNothing);

    // Tap = edit dialog.
    await tester.tap(categoryCard('Cafés'));
    await tester.pumpAndSettle();
    expect(find.text('Modifier Catégorie'), findsOneWidget);
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();

    // Hold = multi-select.
    await tester.longPress(categoryCard('Boissons'));
    await tester.pumpAndSettle();
    expect(find.text('1 catégorie sélectionnée'), findsOneWidget);
    await tester.tap(categoryCard('Cafés'));
    await tester.pumpAndSettle();
    expect(find.text('2 catégories sélectionnées'), findsOneWidget);

    // The P21 guard runs BEFORE any PIN: both hold products → refused,
    // one message per category, with the count (as the old 🗑 did).
    await tester.tap(find.byKey(const Key('gestion-select-delete')));
    await tester.pumpAndSettle();
    expect(find.byType(AdminPinDialog), findsNothing);
    expect(find.textContaining('« Cafés » : 2 produits'),
        findsOneWidget, reason: 'the guard names the offenders');
    expect(box.categoryBox.getAll(), hasLength(3),
        reason: 'nothing was deleted');

    await tester.tap(find.byKey(const Key('gestion-select-cancel')));
    await tester.pumpAndSettle();
    expect(find.byType(FloatingActionButton), findsOneWidget);
  }, skip: storeSkip != null);

  testWidgets(
      'bulk delete removes the ticked EMPTY categories after PIN + confirm',
      (tester) async {
    final (:box, :store) = seededStore();
    addTearDown(store.close);
    addAdmin(box);
    await pumpGestion(tester, box);

    await tester.tap(find.text('Catégories'));
    await tester.pumpAndSettle();

    // 'Entrées' is the only empty category — pair it with a hold on it.
    await tester.longPress(categoryCard('Entrées'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('gestion-select-delete')));
    await tester.pumpAndSettle();

    final zero = find.descendant(
        of: find.byType(AdminPinDialog), matching: find.text('0'));
    for (var i = 0; i < 4; i++) {
      await tester.tap(zero);
      await tester.pump();
    }
    await tester.pumpAndSettle();

    expect(find.text('Supprimer 1 catégorie ?'), findsOneWidget);
    await tester.tap(find.descendant(
        of: find.byType(AlertDialog), matching: find.text('Supprimer')));
    await tester.pumpAndSettle();

    final names = box.categoryBox
        .getAll()
        .map((c) => c.name)
        .toList(growable: false);
    expect(names, hasLength(2));
    expect(names, isNot(contains('Entrées')));
  }, skip: storeSkip != null);
}
