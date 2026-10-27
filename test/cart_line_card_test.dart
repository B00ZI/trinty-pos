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
import 'package:Easify/screens/order_screen.dart';
import 'package:Easify/theme/app_colors.dart';
import 'package:Easify/widgets/product_card.dart';

/// P69 — cart card redesign + order note (owner, 2026-10-25):
///
/// 1. Card: an 80×80 thumbnail with the [−][Qty][+] overlay, collapsed
///    extras summary / expanded itemized list (150ms AnimatedSize),
///    ⚙ Suppléments button top-right (teal count badge), total pinned
///    bottom-right in both states, teal border while expanded. Tap
///    background = toggle.
/// 2. Order note: button pinned at the right end of row 2 in BOTH modes,
///    inline input under the row, live into the cart comment.
void main() {
  final storeAvailable = Platform.environment['PATH']
          ?.split(';')
          .any((d) => File('$d/objectbox.dll').existsSync()) ??
      false;
  final storeSkip = storeAvailable
      ? null
      : 'objectbox.dll not on PATH — build windows debug and add '
          'build\\windows\\x64\\runner\\Debug to PATH';

  /// A shop with one drink and the extras (Lait, Sucre).
  ({ObjectBox box, obx.Store store}) seededStore() {
    final tmpDir = Directory.systemTemp.createTempSync('easify_cart_card');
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
    ]);
    return (box: box, store: store);
  }

  /// Boots the order screen alone. Tablet landscape.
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

  /// The card Container inside the line.
  Finder cardOf(ObjectBox box) => find.descendant(
      of: cartLine(box), matching: find.byKey(const Key('cart-card')));

  /// Switches to the Suppléments view via the ⚙ button.
  Future<void> openExtrasView(
      WidgetTester tester, ObjectBox box) async {
    await tester.tap(find.descendant(
        of: cartLine(box),
        matching: find.byKey(const Key('cart-extras-chip'))));
    await tester.pumpAndSettle();
  }

  testWidgets(
      'tap background expands/collapses (150ms) — gray hairline collapsed, '
      'teal border expanded', (tester) async {
    final (:box, :store) = seededStore();
    addTearDown(store.close);
    await pumpOrder(tester, box);
    await addTheToCart(tester);

    final line = cartLine(box);
    var card = tester.widget<Container>(cardOf(box));
    var deco = card.decoration! as BoxDecoration;
    expect(deco.border!.top.color, AppColors.surface3,
        reason: 'collapsed card wears the hairline');
    expect(deco.border!.top.width, 1);
    expect(find.text('Aucun supplément — ajoutez-en via ⚙'), findsNothing);

    // Tap the title (part of the card background) → expand.
    await tester.tap(
        find.descendant(of: line, matching: find.text('Thé à la menthe')));
    await tester.pumpAndSettle();
    card = tester.widget<Container>(cardOf(box));
    deco = card.decoration! as BoxDecoration;
    expect(deco.border!.top.color, AppColors.primary,
        reason: 'the open card is highlit teal');
    expect(deco.border!.top.width, 2);
    expect(find.text('Aucun supplément — ajoutez-en via ⚙'), findsOneWidget,
        reason: 'the expanded body appeared');

    // Tap again → collapse.
    await tester.tap(
        find.descendant(of: line, matching: find.text('Thé à la menthe')));
    await tester.pumpAndSettle();
    deco = (tester.widget<Container>(cardOf(box)).decoration! as BoxDecoration);
    expect(deco.border!.top.color, AppColors.surface3);
    expect(find.text('Aucun supplément — ajoutez-en via ⚙'), findsNothing);
  }, skip: storeSkip != null);

  testWidgets(
      'collapsed shows the extras summary; ✕ in the expanded list removes '
      'the extra WITHOUT collapsing the card', (tester) async {
    final (:box, :store) = seededStore();
    addTearDown(store.close);
    await pumpOrder(tester, box);
    await addTheToCart(tester);

    final line = cartLine(box);

    // Put Lait on the line through the ⚙ view.
    await openExtrasView(tester, box);
    await tester.tap(find.widgetWithText(ProductCard, 'Lait'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Terminer'));
    await tester.pumpAndSettle();

    // Collapsed: one truncated summary line, no ✕ rows.
    expect(
        find.descendant(of: line, matching: find.text('Lait')), findsOneWidget);
    final chip = find.byKey(const Key('cart-extras-chip'));
    expect(find.descendant(of: chip, matching: find.text('1')), findsOneWidget,
        reason: 'the ⚙ badge counts the extra');
    // The count badge is TEAL, not green (owner, 2026-10-26) — it sits on
    // the mint button, so it must stay in the accent family.
    final badge = find.descendant(
        of: chip,
        matching: find.byWidgetPredicate((w) =>
            w is Container &&
            w.decoration is BoxDecoration &&
            (w.decoration as BoxDecoration).color == AppColors.primary));
    expect(badge, findsOneWidget, reason: 'teal badge on the mint button');
    expect(find.descendant(of: badge, matching: find.text('1')),
        findsOneWidget);
    expect(find.descendant(of: line, matching: find.byTooltip('Retirer')),
        findsNothing);

    // Expand → itemized row with price + 40×40 ✕.
    await tester.tap(
        find.descendant(of: line, matching: find.text('Thé à la menthe')));
    await tester.pumpAndSettle();
    expect(
        find.descendant(of: line, matching: find.text('+2.00 DH')),
        findsOneWidget);
    final removeBtn = find.descendant(
        of: line, matching: find.byTooltip('Retirer'));
    expect(removeBtn, findsOneWidget);

    // ✕ removes the extra — the card stays expanded, the view never opens.
    await tester.tap(removeBtn);
    await tester.pumpAndSettle();
    expect(find.descendant(of: chip, matching: find.text('1')), findsNothing,
        reason: 'the badge is gone with the last extra');
    expect(find.byKey(const Key('extras-title-row')), findsNothing,
        reason: '✕ never opens the Suppléments view');
    expect(find.text('Aucun supplément — ajoutez-en via ⚙'), findsOneWidget,
        reason: 'the card did NOT collapse — it just runs empty');
  }, skip: storeSkip != null);

  testWidgets(
      'the total is pinned bottom-right in both states, and the thumbnail '
      'qty overlay never toggles the card', (tester) async {
    final (:box, :store) = seededStore();
    addTearDown(store.close);
    await pumpOrder(tester, box);
    await addTheToCart(tester);

    final line = cartLine(box);
    final cardRect = tester.getRect(cardOf(box));

    // Collapsed: 10.00 DH bottom-right (scoped to the line — the product
    // card in the grid shows the same price).
    var total = find.descendant(of: line, matching: find.text('10.00 DH'));
    expect(total, findsOneWidget);
    var totalRect = tester.getRect(total);
    expect(totalRect.right, greaterThanOrEqualTo(cardRect.right - 20),
        reason: 'pinned to the right edge of the card');
    expect(totalRect.top, greaterThan(cardRect.center.dy),
        reason: '…in the bottom half');

    // The alignment fix (owner, 2026-10-25): the price bottom-aligns
    // with the IMAGE, so nothing spans below it — top, left and bottom
    // spacing all read as the card's own 12px padding.
    final thumbRect = tester.getRect(
        find.descendant(of: line, matching: find.byType(ClipRRect)));
    expect(totalRect.bottom, closeTo(thumbRect.bottom, 4),
        reason: 'price bottom edge = image bottom edge');
    expect(cardRect.bottom - thumbRect.bottom, lessThanOrEqualTo(20),
        reason: 'below the image: only the 12px padding (+4px margin) — '
            'the old full-width total row left a dead gap there');

    // Expand — the total survives, still bottom-right.
    await tester.tap(
        find.descendant(of: line, matching: find.text('Thé à la menthe')));
    await tester.pumpAndSettle();
    total = find.descendant(of: line, matching: find.text('10.00 DH'));
    expect(total, findsOneWidget);
    final expandedRect = tester.getRect(cardOf(box));
    totalRect = tester.getRect(total);
    expect(totalRect.right, greaterThanOrEqualTo(expandedRect.right - 20));
    expect(totalRect.top, greaterThan(expandedRect.center.dy));

    // Qty + on the overlay: 10 → 20, and the card stays expanded (the
    // overlay's own detector absorbs the tap).
    await tester.tap(
        find.descendant(of: line, matching: find.byIcon(Icons.add_rounded)));
    await tester.pumpAndSettle();
    expect(
        find.descendant(of: line, matching: find.text('20.00 DH')),
        findsOneWidget,
        reason: '(Base + Extras) × Qty follows the quantity');
    expect(find.text('Aucun supplément — ajoutez-en via ⚙'), findsOneWidget,
        reason: 'the qty tap did not collapse the card');
    expect(find.byKey(const Key('extras-title-row')), findsNothing,
        reason: '…nor did it switch views');
  }, skip: storeSkip != null);

  testWidgets('the ⚙ button opens the Suppléments view without expanding',
      (tester) async {
    final (:box, :store) = seededStore();
    addTearDown(store.close);
    await pumpOrder(tester, box);
    await addTheToCart(tester);

    await openExtrasView(tester, box);
    expect(find.byKey(const Key('extras-title-row')), findsOneWidget);
    expect(find.text('Aucun supplément — ajoutez-en via ⚙'), findsNothing,
        reason: 'opening the view leaves the card collapsed');
  }, skip: storeSkip != null);

  testWidgets(
      'the note button sits at the right end of row 2 in BOTH modes; the '
      'inline input writes the cart comment live', (tester) async {
    final (:box, :store) = seededStore();
    addTearDown(store.close);
    await pumpOrder(tester, box);
    await addTheToCart(tester);

    final noteBtn = find.byKey(const Key('order-note-button'));
    final filterBar = find.byKey(const Key('commande-filter-bar'));

    // Products mode: pinned right of the pills.
    expect(find.descendant(of: filterBar, matching: noteBtn), findsOneWidget);
    expect(
      tester.getCenter(noteBtn).dx,
      greaterThan(tester.getCenter(find.text('Tous')).dx),
      reason: 'far right of row 2',
    );
    expect(find.byKey(const Key('order-note-field')), findsNothing);

    // Click → inline input opens; typing lands in the cart comment, which
    // the button's filled state mirrors.
    await tester.tap(noteBtn);
    await tester.pumpAndSettle();
    final field = find.byKey(const Key('order-note-field'));
    expect(field, findsOneWidget, reason: 'a normal input, no popup');
    await tester.enterText(field, 'no pickles');
    await tester.pumpAndSettle();
    var btnDeco = (tester
            .widget<Container>(
                find.descendant(of: noteBtn, matching: find.byType(Container)))
            .decoration!
        as BoxDecoration);
    expect(btnDeco.color, AppColors.primaryLight,
        reason: 'the button turns teal once a note exists');

    // Close and reopen — the text survives (it lives in the cart comment).
    await tester.tap(noteBtn);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('order-note-field')), findsNothing);
    await tester.tap(noteBtn);
    await tester.pumpAndSettle();
    expect(find.text('no pickles'), findsOneWidget);

    // ✕ clears the comment and closes the row.
    await tester.tap(find.byKey(const Key('order-note-clear')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('order-note-field')), findsNothing);
    btnDeco = (tester
            .widget<Container>(
                find.descendant(of: noteBtn, matching: find.byType(Container)))
            .decoration!
        as BoxDecoration);
    expect(btnDeco.color, AppColors.surface0, reason: 'back to outline');

    // Extras mode: the button is still pinned at the right end of row 2.
    await openExtrasView(tester, box);
    expect(find.byKey(const Key('extras-title-row')), findsOneWidget);
    expect(find.descendant(of: filterBar, matching: noteBtn), findsOneWidget,
        reason: 'reachable while editing supplements too');
    expect(
      tester.getCenter(noteBtn).dx,
      greaterThan(
          tester.getCenter(find.text('Suppléments')).dx),
      reason: 'right of the Suppléments title',
    );
    await tester.tap(noteBtn);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('order-note-field')), findsOneWidget);
  }, skip: storeSkip != null);
}
