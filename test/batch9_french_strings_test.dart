/// Batch 9 — P40 (English leaks): every user-visible string is French.
///
/// The owner found English words inside his French app ("Revenue Overview",
/// "Add expense", "Weekly", English month/day names, English lines on the
/// printed ticket, an English Android notification channel). One rule now
/// guards the whole codebase: those strings can never come back.
///
/// Method: a source scan over `lib/` (no DB, no widgets — fast and it covers
/// every file at once). Two exemptions, both deliberate:
///  - `objectbox.g.dart` — generated code, contains English identifiers only;
///  - `dev_panel_screen.dart` — the hidden developer panel (PIN 9999), owner
///    accepted it stays English (nobody but him ever sees it).
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// English strings that used to leak into the UI / receipts / notifications.
const _forbidden = <String>[
  // charts.dart — dashboard chart cards + week chip + day names
  'Revenue Overview',
  'Orders Overview',
  'Profit Overview',
  'Weekly Performance',
  "'Weekly'",
  "'Mon'",
  "'Tue'",
  "'Wed'",
  "'Thu'",
  "'Fri'",
  "'Sat'",
  "'Sun'",
  // dashboard_screen.dart — page title, metric cards, English months
  "'Dashboard'",
  "'Revenue'",
  "'Orders'",
  "'Spend'",
  "'Profit'",
  'MMM dd',
  'Accès au Dashboard',
  // navigation_hub_screen.dart
  // (the 'Dashboard' entry above covers the hub card title too)
  // expense_tracking.dart — button, dialog, empty list, validations
  'Add expense',
  'Add New expense',
  'No expenses added yet',
  'Please fill in both fields',
  'Please enter a valid amount',
  // printer_helper.dart — text printed on customer tickets
  'No items to display',
  'Modern Point of Sale',
  'Easify POS System',
  'Failed to decode image',
  // notification_service.dart — Android notification channel
  'Game Session Alerts',
  'High priority alerts for finished games',
];

void main() {
  test('P40: no English leak survives anywhere in lib/ (source scan)', () {
    final offenders = <String>[];
    for (final entry in Directory('lib').listSync(recursive: true)) {
      if (entry is! File || !entry.path.endsWith('.dart')) continue;
      final path = entry.path.replaceAll('\\', '/');
      if (path.endsWith('objectbox.g.dart')) continue;
      if (path.endsWith('dev_panel_screen.dart')) continue;

      final content = entry.readAsStringSync();
      for (final bad in _forbidden) {
        if (content.contains(bad)) {
          offenders.add('$path → "$bad"');
        }
      }
    }
    expect(offenders, isEmpty,
        reason: 'English strings found in the UI:\n${offenders.join('\n')}');
  });

  test('P40: the French replacements are really in place', () {
    final charts = File('lib/widgets/charts.dart').readAsStringSync();
    expect(charts, contains('Aperçu des recettes'));
    expect(charts, contains('Aperçu des commandes'));
    expect(charts, contains('Aperçu du bénéfice'));
    expect(charts, contains("['Lun', 'Mar', 'Mer', 'Jeu', 'Ven', 'Sam', 'Dim']"));

    final dashboard =
        File('lib/screens/dashboard_screen.dart').readAsStringSync();
    expect(dashboard, contains("'Tableau de bord'"));
    expect(dashboard, contains("'Recettes'"));
    expect(dashboard, contains("'Commandes'"));
    expect(dashboard, contains("'Dépenses'"));
    expect(dashboard, contains("'Bénéfice'"));

    final expenses = File('lib/widgets/expense_tracking.dart').readAsStringSync();
    expect(expenses, contains('Ajouter une dépense'));
    expect(expenses, contains('Remplissez les deux champs'));
    expect(expenses, contains('Montant invalide'));

    // P68: the shell owns the dashboard PIN gate now (the hub is gone).
    final hub = File('lib/screens/app_shell.dart').readAsStringSync();
    expect(hub, contains('Accès au tableau de bord restreint'));

    final printer = File('lib/service/printer_helper.dart').readAsStringSync();
    expect(printer, contains('Caisse moderne'));
    expect(printer, contains("'Aucun article'"));

    final notifications =
        File('lib/service/notification_service.dart').readAsStringSync();
    expect(notifications, contains('Alertes parties de jeu'));
  });
}
