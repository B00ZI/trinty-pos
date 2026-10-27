import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:objectbox/objectbox.dart' as obx;

import 'package:Easify/models/category.dart';
import 'package:Easify/models/product.dart';
import 'package:Easify/objectbox.dart';
import 'package:Easify/objectbox.g.dart';
import 'package:Easify/providers/dashboard_provider.dart';
import 'package:Easify/screens/management_screen.dart';
import 'package:Easify/screens/order_screen.dart';
import 'package:Easify/widgets/category_icons.dart';

/// Batch 16 — P69 (owner, 2026-10-23): category identity.
///
/// 1. every category can carry its OWN icon (a stable key stored on the
///    entity, picked from a curated palette — no more identical glyphs);
/// 2. the Commande pills show photo → icon → generic fallback;
/// 3. the category dialog (create AND edit) offers the picker grid;
/// 4. the pill row scrolls: touch drag, mouse drag, and a PC wheel.
void main() {
  final storeAvailable = Platform.environment['PATH']
          ?.split(';')
          .any((d) => File('$d/objectbox.dll').existsSync()) ??
      false;
  final storeSkip = storeAvailable
      ? null
      : 'objectbox.dll not on PATH — build windows debug and add '
          'build\\windows\\x64\\runner\\Debug to PATH';

  /// A shop with icon-carrying and icon-less categories side by side.
  ({ObjectBox box, obx.Store store}) seededStore() {
    final tmpDir = Directory.systemTemp.createTempSync('easify_b16_icons');
    final store = obx.Store(getObjectBoxModel(), directory: tmpDir.path);
    final box = ObjectBox.attach(store);
    box.categoryBox.putMany([
      Category(name: 'Cafés', displayOrder: 0, iconName: 'local_cafe'),
      Category(name: 'Pizzas', displayOrder: 1, iconName: 'local_pizza'),
      Category(name: 'Boissons', displayOrder: 2), // no icon → fallback
    ]);
    box.productBox.putMany([
      Product(name: 'Expresso', price: 12, category: 'Cafés'),
      Product(name: 'Margherita', price: 40, category: 'Pizzas'),
      Product(name: 'Thé', price: 10, category: 'Boissons'),
    ]);
    return (box: box, store: store);
  }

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

  test('P69: the icon palette is a stable, unique, generous source', () {
    final keys = kCategoryIcons.map((o) => o.key).toList(growable: false);
    expect(keys.toSet().length, keys.length,
        reason: 'Two options must never share a key — ObjectBox stores '
            'the key, duplicates would be ambiguous');
    expect(keys.length, greaterThanOrEqualTo(30),
        reason: 'Enough choice to tell product types apart');
    expect(categoryIconForKey(null), Icons.category,
        reason: 'Old categories without an icon keep the generic glyph');
    expect(categoryIconForKey('no_such_key'), Icons.category,
        reason: 'A dropped palette entry can never break a pill');
    expect(categoryIconForKey('local_cafe'), Icons.local_cafe);
  });

  test('P69: both dialogs and the backup carry the icon (source scan)', () {
    final management =
        File('lib/screens/management_screen.dart').readAsStringSync();
    expect(management, contains('CategoryIconPicker'),
        reason: 'The create/edit dialog must offer the picker');
    expect(management, contains('categoryIconForKey(cat.iconName)'),
        reason: 'The product dialog lists categories with their icons');

    final backup =
        File('lib/service/data_backup_service.dart').readAsStringSync();
    expect(backup, contains("item['iconName']"),
        reason: 'A backup restore must not lose the category icon');
  });

  testWidgets(
      'P69: the pills show each category’s own icon — with a '
      'generic fallback for the icon-less ones', (tester) async {
    final (:box, :store) = seededStore();
    addTearDown(store.close);

    await pumpOrder(tester, box);

    // The pill ROOT (its InkWell, scoped to the filter bar so a product
    // card mentioning the same word can't hijack the match) — the expects
    // below then look for the avatar Icon INSIDE it.
    Finder pill(String label) => find.descendant(
          of: find.byKey(const Key('commande-filter-bar')),
          matching: find.ancestor(
              of: find.text(label), matching: find.byType(InkWell)),
        );

    expect(
        find.descendant(
            of: pill('Cafés'), matching: find.byIcon(Icons.local_cafe)),
        findsOneWidget,
        reason: 'Cafés wears its chosen glyph');
    expect(
        find.descendant(
            of: pill('Pizzas'), matching: find.byIcon(Icons.local_pizza)),
        findsOneWidget);
    expect(
        find.descendant(
            of: pill('Boissons'), matching: find.byIcon(Icons.category)),
        findsOneWidget,
        reason: 'No icon chosen → the generic fallback');
  }, skip: storeSkip != null);

  testWidgets(
      'P69: the category dialog saves the icon picked in the '
      'grid', (tester) async {
    final (:box, :store) = seededStore();
    addTearDown(store.close);

    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(ProviderScope(
      overrides: [objectBoxProvider.overrideWithValue(box)],
      child: const MaterialApp(home: CategoriesListSection()),
    ));
    await tester.pumpAndSettle();

    // Create flow: FAB → dialog with the palette.
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    expect(find.text('Nouvelle Catégorie'), findsOneWidget);
    final chip = find.byKey(const Key('category-icon-local_pizza'));
    expect(chip, findsOneWidget, reason: 'The palette grid is offered');

    await tester.enterText(find.byType(TextFormField).first, 'Italien');
    await tester.tap(chip);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ElevatedButton, 'Enregistrer'));
    await tester.pumpAndSettle();

    final saved =
        box.categoryBox.getAll().firstWhere((c) => c.name == 'Italien');
    expect(saved.iconName, 'local_pizza',
        reason: 'The chosen key is what ObjectBox stores');
  }, skip: storeSkip != null);

  testWidgets(
      'P69: the pill row scrolls — touch drag, mouse drag and a '
      'PC wheel', (tester) async {
    final tmpDir = Directory.systemTemp.createTempSync('easify_b16_scroll');
    final store = obx.Store(getObjectBoxModel(), directory: tmpDir.path);
    addTearDown(store.close);
    final box = ObjectBox.attach(store);
    // 15 pills ≈ 1500px+ — far wider than the product area.
    box.categoryBox.putMany([
      for (var i = 0; i < 15; i++)
        Category(name: 'Catégorie $i', displayOrder: i, iconName: 'star'),
    ]);

    await pumpOrder(tester, box);

    final pills = find.byWidgetPredicate((w) =>
        w is SingleChildScrollView && w.scrollDirection == Axis.horizontal);
    expect(pills, findsOneWidget);
    final state = tester.state<ScrollableState>(
        find.descendant(of: pills, matching: find.byType(Scrollable)));
    expect(state.position.maxScrollExtent, greaterThan(0),
        reason: 'The row really overflows — scrolling must exist');

    // Touch drag → content moves.
    await tester.drag(pills, const Offset(-400, 0));
    await tester.pumpAndSettle();
    final afterTouch = state.position.pixels;
    expect(afterTouch, greaterThan(0), reason: 'tablet/touch drag scrolls');

    // Mouse drag → same. Like the touch step this must go through
    // tester.drag (it splits big moves): one giant moveBy never fires
    // drag updates when the recognizer starts with DragStartBehavior.start.
    state.position.jumpTo(0);
    await tester.drag(pills, const Offset(-300, 0),
        kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(state.position.pixels, greaterThan(0),
        reason: 'PC mouse drag scrolls');

    // Wheel → the Listener translates vertical travel to horizontal.
    state.position.jumpTo(0);
    await tester.sendEventToBinding(PointerScrollEvent(
      position: tester.getCenter(pills),
      scrollDelta: const Offset(0, 120),
    ));
    await tester.pump();
    expect(state.position.pixels, greaterThan(0),
        reason: 'PC mouse wheel scrolls the pill row');
  }, skip: storeSkip != null);

  testWidgets(
      'P69: the pill row draws NO scrollbar and the pills carry no hover '
      'ink (owner, 2026-10-26)', (tester) async {
    final (:box, :store) = seededStore();
    addTearDown(store.close);
    await pumpOrder(tester, box);

    final filterBar = find.byKey(const Key('commande-filter-bar'));

    // 1. No scrollbar over the category tabs — _PillDragBehavior.buildScrollbar
    //    returns the child untouched (drag + wheel still scroll).
    expect(
        find.descendant(
            of: filterBar, matching: find.byType(RawScrollbar)),
        findsNothing,
        reason: 'the tabs row must not draw a scrollbar');
    expect(
        find.descendant(of: filterBar, matching: find.byType(Scrollbar)),
        findsNothing);

    // 2. No hover highlight on a pill: the ink used to cover the whole
    //    InkWell and only the inner margin strip showed past the pill —
    //    a grey "shadow" on the right of the hovered tab.
    final pillInk = tester.widget<InkWell>(find.descendant(
        of: filterBar,
        matching: find.ancestor(
            of: find.text('Boissons'), matching: find.byType(InkWell))));
    expect(pillInk.hoverColor, Colors.transparent,
        reason: 'the owner wants no hover effect on the tabs');
  }, skip: storeSkip != null);
}
