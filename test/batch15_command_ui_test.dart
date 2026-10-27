import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:objectbox/objectbox.dart' as obx;
import 'package:reorderable_grid_view/reorderable_grid_view.dart';

import 'package:Easify/models/category.dart';
import 'package:Easify/models/product.dart';
import 'package:Easify/objectbox.dart';
import 'package:Easify/objectbox.g.dart';
import 'package:Easify/providers/dashboard_provider.dart';
import 'package:Easify/screens/order_screen.dart';
import 'package:Easify/theme/app_colors.dart';

/// Batch 15 — the Commande page polish (owner, 2026-10-22 / 23):
/// 1. category pills at the top ("Tous" first, default) instead of the
///    category drill-down — the grid is always below;
/// 2. a search field on the FIRST row next to the rail toggle, pills on
///    the second row — the whole block is transparent (no top-bar chrome)
///    and every pill carries its item count;
/// 3. the cart panel: white background, gray small cards, teal main
///    button, moved from the LEFT to the RIGHT side (flat — the rounded
///    top + handle now belong to the phone drawer only);
/// 4. the old dark-teal cart palette is deleted from the theme.
void main() {
  final storeAvailable = Platform.environment['PATH']
          ?.split(';')
          .any((d) => File('$d/objectbox.dll').existsSync()) ??
      false;
  final storeSkip = storeAvailable
      ? null
      : 'objectbox.dll not on PATH — build windows debug and add '
          'build\\windows\\x64\\runner\\Debug to PATH';

  /// A shop with two categories and three products.
  ({ObjectBox box, obx.Store store}) seededStore() {
    final tmpDir = Directory.systemTemp.createTempSync('easify_b15_cmd');
    final store = obx.Store(getObjectBoxModel(), directory: tmpDir.path);
    final box = ObjectBox.attach(store);
    box.categoryBox.putMany([
      Category(name: 'Boissons', displayOrder: 0),
      Category(name: 'Cafés', displayOrder: 1),
    ]);
    box.productBox.putMany([
      Product(name: 'Thé à la menthe', price: 10, category: 'Boissons'),
      Product(name: 'Expresso', price: 12, category: 'Cafés'),
      Product(name: 'Cappuccino', price: 15, category: 'Cafés'),
    ]);
    return (box: box, store: store);
  }

  /// Boots the order screen alone at tablet landscape size.
  Future<void> pumpOrder(WidgetTester tester, ObjectBox box) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(ProviderScope(
      overrides: [objectBoxProvider.overrideWithValue(box)],
      child: const MaterialApp(home: OrderScreen()),
    ));
    await tester.pumpAndSettle();
  }

  test(
      'P69: the dark cart palette and the category drill-down are gone '
      '(source scan)', () {
    final colors = File('lib/theme/app_colors.dart').readAsStringSync();
    for (final dead in [
      'cartBg',
      'cartSurface',
      'cartText',
      'cartMuted',
      'cartAccent'
    ]) {
      expect(colors, isNot(contains(dead)),
          reason: 'The dark-teal cart palette must be deleted, not kept '
              'as dead code');
    }

    final screen = File('lib/screens/order_screen.dart').readAsStringSync();
    expect(screen, isNot(contains('CategoryCard')),
        reason: 'The category-card grid left the order screen');
    expect(screen, contains('_buildFilterBar'), reason: 'Pills replaced it');
    expect(screen, contains('Rechercher un produit'),
        reason: 'The search field must live on the Commande page');
  });

  testWidgets('P69: "Tous" is the default pill and shows every product',
      (tester) async {
    final (:box, :store) = seededStore();
    addTearDown(store.close);

    await pumpOrder(tester, box);

    // The pills row: "Tous" first, then the categories.
    expect(find.text('Tous'), findsOneWidget);
    expect(find.text('Boissons'), findsOneWidget);
    expect(find.text('Cafés'), findsOneWidget);

    // Default view = all products, from both categories.
    expect(find.text('Thé à la menthe'), findsOneWidget);
    expect(find.text('Expresso'), findsOneWidget);
    expect(find.text('Cappuccino'), findsOneWidget);

    // The drill-down breadcrumb is dead.
    expect(find.text('Catégories'), findsNothing,
        reason: 'No more "back to categories" button');
  }, skip: storeSkip != null);

  testWidgets(
      'P69: tapping a pill filters the grid, "Tous" brings '
      'everything back', (tester) async {
    final (:box, :store) = seededStore();
    addTearDown(store.close);

    await pumpOrder(tester, box);

    await tester.tap(find.text('Cafés'));
    await tester.pumpAndSettle();
    expect(find.text('Expresso'), findsOneWidget);
    expect(find.text('Cappuccino'), findsOneWidget);
    expect(find.text('Thé à la menthe'), findsNothing);

    await tester.tap(find.text('Tous'));
    await tester.pumpAndSettle();
    expect(find.text('Thé à la menthe'), findsOneWidget,
        reason: '"Tous" must bring every product back');
  }, skip: storeSkip != null);

  testWidgets('P69: the search field filters by name and can be cleared',
      (tester) async {
    final (:box, :store) = seededStore();
    addTearDown(store.close);

    await pumpOrder(tester, box);

    await tester.enterText(
        find.byKey(const Key('order-search-field')), 'cappu');
    await tester.pumpAndSettle();
    expect(find.text('Cappuccino'), findsOneWidget);
    expect(find.text('Expresso'), findsNothing);
    expect(find.text('Thé à la menthe'), findsNothing);

    // No match → the empty state names the query.
    await tester.enterText(
        find.byKey(const Key('order-search-field')), 'pizza');
    await tester.pumpAndSettle();
    expect(find.text('Aucun produit trouvé pour « pizza »'), findsOneWidget);

    // The clear button resets the grid.
    await tester.enterText(
        find.byKey(const Key('order-search-field')), 'expresso');
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Effacer'));
    await tester.pumpAndSettle();
    expect(find.text('Thé à la menthe'), findsOneWidget);
    expect(find.text('Cappuccino'), findsOneWidget);
  }, skip: storeSkip != null);

  testWidgets(
      'P69: drag-reorder only inside one category — never on '
      '"Tous" or a search result', (tester) async {
    final (:box, :store) = seededStore();
    addTearDown(store.close);

    await pumpOrder(tester, box);

    // "Tous": displayOrder collides across categories → plain grid.
    expect(find.byType(ReorderableGridView), findsNothing);

    await tester.tap(find.text('Cafés'));
    await tester.pumpAndSettle();
    expect(find.byType(ReorderableGridView), findsOneWidget,
        reason: 'A single category can be reordered');

    // A search inside the category freezes the order too.
    await tester.enterText(
        find.byKey(const Key('order-search-field')), 'expresso');
    await tester.pumpAndSettle();
    expect(find.byType(ReorderableGridView), findsNothing);
  }, skip: storeSkip != null);

  testWidgets(
      'P69: the filter block is transparent — no top-bar chrome, '
      'search above the pills', (tester) async {
    final (:box, :store) = seededStore();
    addTearDown(store.close);

    await pumpOrder(tester, box);

    // The block carries no decoration of its own…
    final bar =
        tester.widget<Padding>(find.byKey(const Key('commande-filter-bar')));
    expect(bar, isNotNull);

    // …and no surface0-filled ancestor pretends to be a bar. (The page
    // background is surface1; surface0 = the old top-bar color.)
    final surface0Ancestors = tester
        .widgetList<DecoratedBox>(find.ancestor(
            of: find.byKey(const Key('commande-filter-bar')),
            matching: find.byType(DecoratedBox)))
        .map((d) => d.decoration)
        .whereType<BoxDecoration>()
        .any((d) => d.color == AppColors.surface0);
    expect(surface0Ancestors, isFalse,
        reason: 'The Commande header must melt into the page background');

    // Row 1 = search, row 2 = pills.
    final searchY =
        tester.getCenter(find.byKey(const Key('order-search-field'))).dy;
    final pillsY = tester.getCenter(find.text('Tous')).dy;
    expect(searchY, lessThan(pillsY),
        reason: 'The search sits ABOVE the category pills');
  }, skip: storeSkip != null);

  testWidgets('P69: every pill shows how many items its category holds',
      (tester) async {
    final (:box, :store) = seededStore();
    addTearDown(store.close);

    await pumpOrder(tester, box);

    /// The count lives inside the card (its InkWell).
    Finder countIn(String cardLabel, String count) => find.descendant(
          of: find.ancestor(
              of: find.text(cardLabel), matching: find.byType(InkWell)),
          matching: find.text(count),
        );

    expect(countIn('Tous', '3 produits'), findsOneWidget,
        reason: 'Tous = every product (3)');
    expect(countIn('Boissons', '1 produit'), findsOneWidget);
    expect(countIn('Cafés', '2 produits'), findsOneWidget);
  }, skip: storeSkip != null);

  testWidgets(
      'hide-on-scroll: the category cards collapse while the grid scrolls '
      'down and slide back at the top (owner, 2026-10-26)', (tester) async {
    // A tall catalogue — the grid must actually scroll.
    final tmpDir = Directory.systemTemp.createTempSync('easify_b15_hide');
    final store = obx.Store(getObjectBoxModel(), directory: tmpDir.path);
    addTearDown(store.close);
    final box = ObjectBox.attach(store);
    box.categoryBox.putMany([
      Category(name: 'Boissons', displayOrder: 0),
      Category(name: 'Cafés', displayOrder: 1),
    ]);
    box.productBox.putMany([
      for (var i = 0; i < 24; i++)
        Product(name: 'Produit $i', price: 10, category: 'Boissons'),
    ]);

    await pumpOrder(tester, box);

    // At rest the cards are there, the search row above them.
    expect(find.text('Tous'), findsOneWidget);
    expect(find.byKey(const Key('order-search-field')), findsOneWidget);

    // Scrolling down collapses row 2 — the grid gains the space; the
    // search row never hides.
    final grid = find.byType(GridView);
    await tester.drag(grid, const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(find.text('Tous'), findsNothing,
        reason: 'the cards give their space to the grid');
    expect(find.byKey(const Key('order-search-field')), findsOneWidget,
        reason: 'the search row must stay put');

    // Scrolling back to the top brings the cards back.
    await tester.drag(grid, const Offset(0, 600));
    await tester.pumpAndSettle();
    expect(find.text('Tous'), findsOneWidget,
        reason: 'top of the grid → the cards return');
  }, skip: storeSkip != null);

  testWidgets(
      'P69: the rail toggle only exists with a shell and drives '
      'the callback', (tester) async {
    final (:box, :store) = seededStore();
    addTearDown(store.close);

    var toggles = 0;
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(ProviderScope(
      overrides: [objectBoxProvider.overrideWithValue(box)],
      child: MaterialApp(
        home: OrderScreen(
          showBackButton: false,
          sidebarCollapsed: false,
          onToggleSidebar: () => toggles++,
        ),
      ),
    ));
    await tester.pumpAndSettle();

    final hide = find.byTooltip('Masquer la navigation');
    expect(hide, findsOneWidget,
        reason: 'The shell handed a rail → the button must show');
    await tester.tap(hide);
    expect(toggles, 1, reason: 'The shell owns the state — we only ask');

    // A pushed instance (Histoire → Modifier) has no rail → no button.
    // (Same override count as the first pump — Riverpod forbids changing it.)
    await tester.pumpWidget(ProviderScope(
      overrides: [objectBoxProvider.overrideWithValue(box)],
      child: const MaterialApp(home: OrderScreen()),
    ));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('commande-rail-toggle')), findsNothing);
  }, skip: storeSkip != null);

  testWidgets(
      'P69: the cart panel sits on the right — white, flat, teal '
      'main button', (tester) async {
    final (:box, :store) = seededStore();
    addTearDown(store.close);

    await pumpOrder(tester, box);

    // Empty cart on the right half of the screen.
    expect(find.text('Panier vide'), findsOneWidget);
    final cartEmpty = tester.getCenter(find.text('Panier vide')).dx;
    expect(cartEmpty, greaterThan(1280 / 2),
        reason: 'The panel must live on the RIGHT (was on the left)');

    // White background, no drawer chrome on the side panel.
    final panel = tester.widget<Container>(find.byKey(const Key('cart-panel')));
    final decoration = panel.decoration! as BoxDecoration;
    expect(decoration.color, AppColors.surface0,
        reason: 'White main background, the dark teal wall is gone');
    expect(decoration.borderRadius, isNull,
        reason: 'The side panel is flat — the rounded top belonged to '
            'the old drawer styling');

    // Tap a product → the line appears, still on the right.
    await tester.tap(find.text('Expresso'));
    await tester.pumpAndSettle();
    expect(find.text('1 article'), findsOneWidget);

    // The main button stays teal with white text.
    final confirm = tester.widget<ElevatedButton>(
        find.widgetWithText(ElevatedButton, 'Confirmer la Commande'));
    expect(confirm.style?.backgroundColor?.resolve(const <WidgetState>{}),
        AppColors.primary);
  }, skip: storeSkip != null);

  testWidgets(
      'P69: on a phone the cart stays a bottom drawer (rounded '
      'top + handle)', (tester) async {
    final (:box, :store) = seededStore();
    addTearDown(store.close);

    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(ProviderScope(
      overrides: [objectBoxProvider.overrideWithValue(box)],
      child: const MaterialApp(home: OrderScreen()),
    ));
    await tester.pumpAndSettle();

    final panel = tester.widget<Container>(find.byKey(const Key('cart-panel')));
    final decoration = panel.decoration! as BoxDecoration;
    expect(decoration.color, AppColors.surface0,
        reason: 'The phone drawer gets the same white recolor');
    expect(decoration.borderRadius, isNotNull,
        reason: 'A bottom sheet over the screen legitimately keeps '
            'its rounded top');
  }, skip: storeSkip != null);
}
