import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:Easify/models/order.dart' as order_model;
import 'package:Easify/models/order_item.dart';
import 'package:Easify/objectbox.dart';
import 'package:Easify/objectbox.g.dart';
import 'package:Easify/providers/dashboard_provider.dart'
    show objectBoxProvider;
import 'package:Easify/screens/history_screen.dart';

/// P70 follow-up (owner, 2026-10-28): the compact history card's actions
/// live in the TOP-right corner (print as icon+TEXT, edit/delete as plain
/// icons), the total sits alone in the BOTTOM-right corner — and deleting
/// always asks first (the corner icon used to wipe an order on one
/// misplaced tap).
///
/// Real-store test: needs `objectbox.dll` on PATH (ships with the debug
/// build); skips instead of failing without it.
void main() {
  final storeAvailable = Platform.environment['PATH']?.split(';').any(
          (d) => File('$d/objectbox.dll').existsSync()) ??
      false;
  final storeSkip = storeAvailable
      ? null
      : 'objectbox.dll not on PATH — build windows debug and add '
          'build\\windows\\x64\\runner\\Debug to PATH';

  /// One order of a single 10.00 DH item, numbered 1, sold today.
  Future<({ObjectBox objectbox, order_model.Order order})>
      pumpHistoryWithOneOrder(WidgetTester tester) async {
    final dir = Directory.systemTemp.createTempSync('easify_p70');
    final store = Store(getObjectBoxModel(), directory: dir.path);
    final objectbox = ObjectBox.attach(store);
    addTearDown(() {
      store.close();
      dir.deleteSync(recursive: true);
    });

    final order = order_model.Order(date: DateTime.now(), orderNumber: 1);
    final item = OrderItem(quantity: 1);
    item.price = 10;
    item.productName = 'The';
    order.items.add(item);
    objectbox.store.box<order_model.Order>().put(order);

    await tester.pumpWidget(ProviderScope(
      overrides: [objectBoxProvider.overrideWithValue(objectbox)],
      child: const MaterialApp(home: HistoryScreen()),
    ));
    await tester.pumpAndSettle();
    return (objectbox: objectbox, order: order);
  }

  testWidgets(
      'actions top-right (print = icon+text), total bottom-right, and '
      'delete asks for confirmation first', (tester) async {
    final h = await pumpHistoryWithOneOrder(tester);
    order_box() => h.objectbox.store.box<order_model.Order>();

    // The one card of the day, with all three actions.
    expect(find.text('Commande N° 1'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Imprimer'), findsOneWidget,
        reason: 'print carries an icon AND its label');
    expect(find.byTooltip('Modifier'), findsOneWidget);
    expect(find.byTooltip('Supprimer'), findsOneWidget);

    // Geometry: actions in the top-right, the total in the bottom-right.
    final cardRect = tester.getRect(find.byType(Card));
    final delRect = tester.getRect(find.byTooltip('Supprimer'));
    final printRect =
        tester.getRect(find.widgetWithText(OutlinedButton, 'Imprimer'));
    final totalRect = tester.getRect(find.text('10.00 DH'));

    expect(delRect.center.dy, lessThan(cardRect.center.dy),
        reason: 'the icons live in the TOP half');
    expect(printRect.center.dy, lessThan(cardRect.center.dy),
        reason: 'print sits with them, top-right');
    expect(totalRect.center.dy, greaterThan(cardRect.center.dy),
        reason: 'the total lives in the BOTTOM half');
    expect(cardRect.right - delRect.right, lessThan(48),
        reason: 'actions hug the right edge');
    expect(cardRect.right - totalRect.right, lessThan(48),
        reason: 'the total hugs the right edge too');
    expect(delRect.top, lessThan(totalRect.top),
        reason: 'actions are ABOVE the total');

    // Delete asks first — Annuler keeps the order alive.
    await tester.tap(find.byTooltip('Supprimer'));
    await tester.pumpAndSettle();
    expect(find.text('Supprimer la commande N° 1 ?'), findsOneWidget);
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(find.text('Commande N° 1'), findsOneWidget,
        reason: 'cancel must not delete anything');
    expect(order_box().get(1)!.isDeleted, isFalse);

    // Asking again and confirming really deletes it.
    await tester.tap(find.byTooltip('Supprimer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Supprimer'));
    await tester.pumpAndSettle();
    expect(find.text('Commande N° 1'), findsNothing,
        reason: 'a confirmed delete leaves the normal feed');
    expect(order_box().get(1)!.isDeleted, isTrue,
        reason: '…and really soft-deletes it');
  }, skip: storeSkip != null);
}
