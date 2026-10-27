import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:objectbox/objectbox.dart' as obx;

import 'package:Easify/models/category.dart';
import 'package:Easify/models/product.dart';
import 'package:Easify/objectbox.dart';
import 'package:Easify/objectbox.g.dart';
import 'package:Easify/providers/dashboard_provider.dart';
import 'package:Easify/providers/order_provider.dart';
import 'package:Easify/screens/order_screen.dart';
import 'package:Easify/service/error_reporter.dart';
import 'package:Easify/widgets/product_card.dart';

/// P69 — the in-place Suppléments view (owner, 2026-10-25):
/// tapping a cart line (or its "Suppléments" chip) switches the PRODUCT
/// AREA itself to extras — no popup. Same header rows, the pill row
/// becomes a Suppléments title, a slightly tinted canvas with smaller
/// cards, an extras-scoped search, and a sticky Terminer footer.
///
/// Also holds the two regressions found while building this:
/// 1. the "Tous" pill stopped clearing the category filter
///    (`copyWith(categoryFilter: null)` was swallowed by `??`);
/// 2. build/layout errors made the ErrorReporter call showSnackBar
///    DURING build, which ScaffoldMessenger rejects with its own error,
///    masking the original one.
void main() {
  final storeAvailable = Platform.environment['PATH']
          ?.split(';')
          .any((d) => File('$d/objectbox.dll').existsSync()) ??
      false;
  final storeSkip = storeAvailable
      ? null
      : 'objectbox.dll not on PATH — build windows debug and add '
          'build\\windows\\x64\\runner\\Debug to PATH';

  /// A shop with one drink, one pastry and [extraCount] Extra products
  /// (Lait, Sucre, then generic ones).
  ({ObjectBox box, obx.Store store}) seededStore({int extraCount = 2}) {
    final tmpDir = Directory.systemTemp.createTempSync('easify_p69_mode');
    final store = obx.Store(getObjectBoxModel(), directory: tmpDir.path);
    final box = ObjectBox.attach(store);
    box.categoryBox.putMany([
      Category(name: 'Boissons', displayOrder: 0),
      Category(name: 'Pâtisseries', displayOrder: 1),
    ]);
    box.productBox.putMany([
      Product(name: 'Thé à la menthe', price: 10, category: 'Boissons'),
      Product(name: 'Croissant', price: 8, category: 'Pâtisseries'),
      Product(name: 'Lait', price: 2, category: 'Extra'),
      Product(name: 'Sucre', price: 1, category: 'Extra'),
      for (var i = 2; i < extraCount; i++)
        Product(name: 'Supplément $i', price: 3, category: 'Extra'),
    ]);
    return (box: box, store: store);
  }

  /// Boots the order screen alone. Defaults to tablet landscape.
  Future<void> pumpOrder(
    WidgetTester tester,
    ObjectBox box, {
    Size size = const Size(1280, 800),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(ProviderScope(
      overrides: [objectBoxProvider.overrideWithValue(box)],
      child: const MaterialApp(home: OrderScreen()),
    ));
    await tester.pumpAndSettle();
  }

  /// Adds the thé to the cart by tapping its product card.
  Future<void> addTheToCart(WidgetTester tester) async {
    await tester.tap(find.text('Thé à la menthe'));
    await tester.pumpAndSettle();
  }

  /// The cart line Dismissible — key is cart_<productId>_<index>.
  Finder cartLine(ObjectBox box) {
    final id = box.productBox
        .getAll()
        .firstWhere((p) => p.name == 'Thé à la menthe')
        .id;
    return find.byKey(Key('cart_${id}_0'));
  }

  /// Switches to the Suppléments view the way the shop does: tap the ⚙
  /// button on the card (owner redesign 2026-10-25 — a tap on the card
  /// body expands/collapses it instead of opening the view).
  Future<void> openExtrasView(
      WidgetTester tester, ObjectBox box) async {
    final line = cartLine(box);
    await tester.tap(find.descendant(
        of: line, matching: find.byKey(const Key('cart-extras-chip'))));
    await tester.pumpAndSettle();
  }

  testWidgets(
      'the qty + stepper never opens the extras view; tapping the line '
      'expands it; the ⚙ button opens the view in place (no popup)',
      (tester) async {
    final (:box, :store) = seededStore();
    addTearDown(store.close);
    await pumpOrder(tester, box);
    await addTheToCart(tester);

    final line = cartLine(box);
    expect(line, findsOneWidget, reason: 'the cart line is rendered');
    expect(
      find.descendant(of: line, matching: find.byIcon(Icons.tune_rounded)),
      findsOneWidget,
      reason: 'every card carries the ⚙ Suppléments button',
    );

    // The qty + button lives INSIDE the thumbnail overlay — its own tap
    // must win the gesture arena: quantity bumps, card stays collapsed,
    // no mode switch.
    await tester.tap(
        find.descendant(of: line, matching: find.byIcon(Icons.add_rounded)));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('extras-title-row')), findsNothing,
        reason: 'the qty stepper must not switch the view');
    expect(find.text('Rechercher un produit…'), findsOneWidget,
        reason: 'still in products mode');
    expect(find.text('Aucun supplément — ajoutez-en via ⚙'), findsNothing,
        reason: 'the card did not expand either');
    expect(find.descendant(of: line, matching: find.text('2')), findsOneWidget,
        reason: 'the quantity did bump to 2');

    // Tapping the card body expands it — it does NOT open the view.
    await tester.tap(
        find.descendant(of: line, matching: find.text('Thé à la menthe')));
    await tester.pumpAndSettle();
    expect(find.text('Aucun supplément — ajoutez-en via ⚙'), findsOneWidget,
        reason: 'the card expanded in place (150ms AnimatedSize settled)');
    expect(find.byKey(const Key('extras-title-row')), findsNothing,
        reason: 'expanding is not opening the Suppléments view');

    // Tap again → collapse.
    await tester.tap(
        find.descendant(of: line, matching: find.text('Thé à la menthe')));
    await tester.pumpAndSettle();
    expect(find.text('Aucun supplément — ajoutez-en via ⚙'), findsNothing);

    // The ⚙ button switches the PRODUCT AREA in place.
    await openExtrasView(tester, box);
    expect(find.byType(Dialog), findsNothing,
        reason: 'no popup — the view lives in the product area');
    expect(find.byKey(const Key('extras-title-row')), findsOneWidget);
    expect(
      find.descendant(
          of: find.byKey(const Key('extras-title-row')),
          matching: find.text('Suppléments')),
      findsOneWidget,
    );
    expect(
      find.descendant(
          of: find.byKey(const Key('extras-title-row')),
          matching: find.text('· Thé à la menthe')),
      findsOneWidget,
      reason: 'the title names the line being edited',
    );
    expect(find.text('Tous'), findsNothing,
        reason: 'the pill row is replaced by the title');
    expect(find.text('Rechercher un supplément…'), findsOneWidget,
        reason: 'the search field announces the new scope');
    expect(find.widgetWithText(ProductCard, 'Lait'), findsOneWidget);
    expect(find.widgetWithText(ProductCard, 'Sucre'), findsOneWidget);
    expect(find.widgetWithText(ProductCard, 'Thé à la menthe'), findsNothing,
        reason: 'the extras grid shows only extras');

    // Terminer takes you back to products.
    expect(find.byKey(const Key('extras-footer')), findsOneWidget);
    expect(find.text('Terminer'), findsOneWidget);
    await tester.tap(find.text('Terminer'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('extras-title-row')), findsNothing);
    expect(find.text('Tous'), findsOneWidget, reason: 'the pills are back');
    expect(find.text('Rechercher un produit…'), findsOneWidget,
        reason: 'the hint follows the mode back');
    expect(find.widgetWithText(ProductCard, 'Thé à la menthe'), findsOneWidget);
  }, skip: storeSkip != null);

  testWidgets(
      'the search follows the view: extras-only inside it, products outside; '
      'the active pill survives the round-trip', (tester) async {
    final (:box, :store) = seededStore();
    addTearDown(store.close);
    await pumpOrder(tester, box);
    await addTheToCart(tester);

    // Pick a pill BEFORE entering, so exit has something to restore.
    await tester.tap(find.text('Pâtisseries'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ProductCard, 'Croissant'), findsOneWidget);
    expect(find.widgetWithText(ProductCard, 'Thé à la menthe'), findsNothing);

    await openExtrasView(tester, box);

    // A product name finds NOTHING here — this grid only holds extras.
    await tester.enterText(
        find.byKey(const Key('order-search-field')), 'thé');
    await tester.pumpAndSettle();
    expect(find.text('Aucun supplément trouvé pour « thé »'), findsOneWidget);
    expect(find.widgetWithText(ProductCard, 'Thé à la menthe'), findsNothing);

    // An extra's name finds that extra only.
    await tester.enterText(
        find.byKey(const Key('order-search-field')), 'lait');
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ProductCard, 'Lait'), findsOneWidget);
    expect(find.widgetWithText(ProductCard, 'Sucre'), findsNothing);

    // Exit: query gone, pill back where it was.
    await tester.tap(find.text('Terminer'));
    await tester.pumpAndSettle();
    expect(find.text('Rechercher un produit…'), findsOneWidget);
    expect(find.widgetWithText(ProductCard, 'Croissant'), findsOneWidget,
        reason: 'the Pâtisseries pill is still active');
    expect(find.widgetWithText(ProductCard, 'Thé à la menthe'), findsNothing);
    expect(find.widgetWithText(ProductCard, 'Lait'), findsNothing,
        reason: 'the extras query no longer hides products');
  }, skip: storeSkip != null);

  testWidgets(
      'selected extras get the teal border + ×N badge, and Terminer stays '
      'visible while the grid scrolls (20 extras at 1024×600)', (tester) async {
    final (:box, :store) = seededStore(extraCount: 20);
    addTearDown(store.close);
    await pumpOrder(tester, box, size: const Size(1024, 600));
    await addTheToCart(tester);
    await openExtrasView(tester, box);

    expect(tester.takeException(), isNull,
        reason: 'the old sheet overflowed its dialog with 20 extras — the '
            'grid must simply scroll');

    // The tinted canvas: a translucent tint, not the flat page color.
    final canvas = tester.widget<Container>(
        find.byKey(const Key('extras-canvas')));
    expect(canvas.color, isNotNull);
    expect(canvas.color!.a, lessThan(1.0),
        reason: 'the view must read as "somewhere else"');

    // Not on the line yet.
    var lait = tester
        .widget<ProductCard>(find.widgetWithText(ProductCard, 'Lait'));
    expect(lait.selected, isFalse);

    // Tap once → on the line: teal border, no ×1 badge yet.
    final chip = find.byKey(const Key('cart-extras-chip'));
    await tester.tap(find.widgetWithText(ProductCard, 'Lait'));
    await tester.pumpAndSettle();
    lait = tester.widget<ProductCard>(find.widgetWithText(ProductCard, 'Lait'));
    expect(lait.selected, isTrue, reason: 'teal border');
    expect(lait.badgeCount, 1);
    expect(find.text('×2'), findsNothing);
    expect(find.descendant(of: chip, matching: find.text('1')), findsOneWidget,
        reason: 'the line chip shows the extra count');

    // Tap again → ×2 badge on the card, chip follows.
    await tester.tap(find.widgetWithText(ProductCard, 'Lait'));
    await tester.pumpAndSettle();
    lait = tester.widget<ProductCard>(find.widgetWithText(ProductCard, 'Lait'));
    expect(lait.badgeCount, 2);
    expect(find.text('×2'), findsOneWidget);

    // Scroll deep — the sticky footer is outside the scroll view, so it
    // never scrolls away.
    await tester.drag(find.byKey(const Key('extras-canvas')),
        const Offset(0, -600));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('extras-footer')), findsOneWidget);
    expect(find.text('Terminer'), findsOneWidget);

    await tester.tap(find.text('Terminer'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('extras-title-row')), findsNothing);
    expect(find.text('Tous'), findsOneWidget);
  }, skip: storeSkip != null);

  testWidgets('products already in the cart get the teal border in the grid',
      (tester) async {
    final (:box, :store) = seededStore();
    addTearDown(store.close);
    await pumpOrder(tester, box);

    expect(
      tester
          .widget<ProductCard>(find.widgetWithText(ProductCard, 'Croissant'))
          .selected,
      isFalse,
    );
    await addTheToCart(tester);
    expect(
      tester
          .widget<ProductCard>(find.widgetWithText(ProductCard, 'Thé à la menthe'))
          .selected,
      isTrue,
      reason: 'the picked product is highlit',
    );
    expect(
      tester
          .widget<ProductCard>(find.widgetWithText(ProductCard, 'Croissant'))
          .selected,
      isFalse,
    );
  }, skip: storeSkip != null);

  test('extras mode auto-exits when its line disappears or the cart clears', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final notifier = container.read(cartProvider.notifier);
    final the = Product(id: 1, name: 'Thé', price: 10);
    final cafe = Product(id: 2, name: 'Café', price: 12);

    notifier.addToCart(the);
    notifier.addToCart(cafe);
    final lineThe = container.read(cartProvider).lines.first;

    notifier.enterExtrasMode(lineThe);
    expect(container.read(cartProvider).activeParentForExtras, same(lineThe));

    notifier.exitExtrasMode();
    expect(container.read(cartProvider).activeParentForExtras, isNull);

    // Swipe-away of the target line closes the view — it can't point at
    // a line that no longer exists.
    notifier.enterExtrasMode(lineThe);
    notifier.removeLineAt(0);
    expect(container.read(cartProvider).activeParentForExtras, isNull,
        reason: 'removeLineAt must drop the mode with the line');

    // The qty stepper down to 0 removes the line too.
    notifier.addToCart(the);
    final line2 = container.read(cartProvider).lines.first;
    notifier.enterExtrasMode(line2);
    notifier.removeItem(0);
    expect(container.read(cartProvider).activeParentForExtras, isNull,
        reason: 'removeItem must drop the mode with the line');

    // Clearing the cart closes it as well.
    notifier.addToCart(the);
    notifier.enterExtrasMode(container.read(cartProvider).lines.first);
    notifier.clearCart();
    expect(container.read(cartProvider).activeParentForExtras, isNull);
    expect(container.read(cartProvider).lines, isEmpty);
  });

  test(
      'regression: setCategoryFilter(null) clears the filter — '
      'the "Tous" pill', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final notifier = container.read(cartProvider.notifier);

    notifier.setCategoryFilter('Boissons');
    expect(container.read(cartProvider).categoryFilter, 'Boissons');

    notifier.setCategoryFilter(null);
    expect(container.read(cartProvider).categoryFilter, isNull,
        reason: 'copyWith swallowed null with `??`, so "Tous" never '
            'reactivated after picking a category');
  });

  testWidgets(
      'regression: the ErrorReporter never calls showSnackBar during '
      'build (it masks the original error)', (tester) async {
    final messengerKey = GlobalKey<ScaffoldMessengerState>();
    final reporter = ErrorReporter(messengerKey);

    await tester.pumpWidget(MaterialApp(
      scaffoldMessengerKey: messengerKey,
      home: Scaffold(
        body: Builder(builder: (context) {
          // Simulates FlutterError.onError firing mid-build.
          reporter.report('boom', StackTrace.current);
          return const SizedBox.shrink();
        }),
      ),
    ));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull,
        reason: 'ScaffoldMessenger throws when showSnackBar runs during '
            'build — the reporter must defer to the next frame');
    expect(find.text('Une erreur est survenue — réessayez'), findsOneWidget,
        reason: 'the message still reaches the shop, just after the frame');
  });
}
