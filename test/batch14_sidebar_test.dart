import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:objectbox/objectbox.dart' as obx;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:Easify/models/app_user.dart';
import 'package:Easify/objectbox.dart';
import 'package:Easify/objectbox.g.dart';
import 'package:Easify/providers/dashboard_provider.dart';
import 'package:Easify/providers/navigation_provider.dart';
import 'package:Easify/screens/app_shell.dart';
import 'package:Easify/screens/dashboard_screen.dart';
import 'package:Easify/screens/management_screen.dart';
import 'package:Easify/screens/order_screen.dart';
import 'package:Easify/theme/app_colors.dart';
import 'package:Easify/widgets/admin_pin_dialog.dart';

/// Batch 14 — P68: the sidebar shell.
///
/// The old "Bienvenue" hub (pick a card, get pushed somewhere) is gone.
/// The app now boots straight into Commande behind a permanent sidebar;
/// sections switch in place, Paramètres still opens full-screen, the
/// dashboard stays admin-PIN-gated, and the 5-taps-on-the-logo dev
/// keypad moved to the sidebar logo.
///
/// Owner polish (2026-10-22, same day): the rail is icon-only (names
/// live in tooltips), the order is Commande → Historique → Jeux →
/// Gestion → Tableau de bord, the footer is two icons (⚙ + account),
/// and the embedded order screen lost its top bar entirely.
void main() {
  final storeAvailable = Platform.environment['PATH']?.split(';').any(
          (d) => File('$d/objectbox.dll').existsSync()) ??
      false;
  final storeSkip = storeAvailable
      ? null
      : 'objectbox.dll not on PATH — build windows debug and add '
          'build\\windows\\x64\\runner\\Debug to PATH';

  /// A fresh empty shop (no users, no products).
  ({ObjectBox box, obx.Store store}) freshStore() {
    final tmpDir = Directory.systemTemp.createTempSync('easify_b14_shell');
    final store = obx.Store(getObjectBoxModel(), directory: tmpDir.path);
    return (box: ObjectBox.attach(store), store: store);
  }

  /// Seeds the default admin (PIN 0000), same as batch11.
  void addAdmin(ObjectBox box) {
    final (hash, salt) = AppUser.hashPin('0000');
    box.userBox
        .put(AppUser(name: 'Admin', pin: hash, pinSalt: salt, isAdmin: true));
  }

  /// Boots the shell at tablet size with the activation gate answered
  /// (secure storage has no platform channel under `flutter test`).
  Future<void> pumpShell(
    WidgetTester tester,
    ObjectBox box, {
    Map<String, Object> prefs = const {},
  }) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues(prefs);

    await tester.pumpWidget(ProviderScope(
      overrides: [
        objectBoxProvider.overrideWithValue(box),
        // The activation dialog is undismissable — tests answer the gate.
        activationGateProvider.overrideWith((ref) async => true),
      ],
      child: const MaterialApp(home: AppShell()),
    ));
    await tester.pumpAndSettle();
  }

  /// The account icon in the sidebar footer — teal when a user is
  /// connected, gray when nobody is.
  Icon accountIcon(WidgetTester tester) => tester.widget<Icon>(
        find.descendant(
          of: find.byKey(const Key('app-shell-account')),
          matching: find.byIcon(Icons.person_outline),
        ),
      );

  test('P68: the welcome hub is gone and the shell took over (source scan)',
      () {
    expect(File('lib/screens/navigation_hub_screen.dart').existsSync(), isFalse,
        reason: 'The old card hub must be deleted, not just bypassed');

    final shell = File('lib/screens/app_shell.dart').readAsStringSync();
    expect(shell, contains('Accès au tableau de bord restreint'),
        reason: 'The dashboard PIN gate moved hub → shell');
    expect(shell, isNot(contains('Bienvenue')),
        reason: 'No welcome page ever again');
    expect(shell, isNot(contains('Sélectionnez une section')));

    final router = File('lib/router.dart').readAsStringSync();
    expect(router, contains('const AppShell()'),
        reason: 'The home route must build the shell (boots into Commande)');

    final navProvider =
        File('lib/providers/navigation_provider.dart').readAsStringSync();
    expect(navProvider, isNot(contains('HubSection')),
        reason: 'Dead hub enum/providers must be deleted with the hub');

    // Nothing in lib/ may still reference the deleted screen.
    final strays = <String>[];
    for (final entry in Directory('lib').listSync(recursive: true)) {
      if (entry is! File || !entry.path.endsWith('.dart')) continue;
      final content = entry.readAsStringSync();
      if (content.contains('NavigationHubScreen') ||
          content.contains('navigation_hub_screen')) {
        strays.add(entry.path);
      }
    }
    expect(strays, isEmpty,
        reason: 'Files still importing the dead hub: $strays');
  });

  testWidgets(
      'P68: the app boots straight into Commande — icon rail, no top bar',
      (tester) async {
    final (:box, :store) = freshStore();
    addTearDown(store.close);

    await pumpShell(tester, box);

    // Straight into the order screen: no welcome, no card grid.
    expect(find.byType(OrderScreen), findsOneWidget);
    expect(find.text('Bienvenue'), findsNothing);
    expect(find.text('Sélectionnez une section'), findsNothing);

    // Owner (2026-10-22): the embedded order screen dropped its whole
    // top bar — no title, no back arrow, no receipt shortcut.
    expect(find.text('Nouvelle Commande'), findsNothing,
        reason: 'Embedded Commande shows no header anymore');
    expect(find.byIcon(Icons.arrow_back_ios_new_rounded), findsNothing,
        reason: 'Embedded sections must not show a back arrow');

    // The rail is icon-only: the names live in the tooltips.
    expect(find.byTooltip('Commande'), findsOneWidget);
    expect(find.byTooltip('Historique'), findsOneWidget);
    expect(find.byTooltip('Gestion'), findsOneWidget);
    expect(find.byTooltip('Tableau de bord'), findsOneWidget);
    // …but Jeux stays hidden until Paramètres turns it on.
    expect(find.byTooltip('Jeux'), findsNothing);

    // No leftover text labels anywhere in the rail.
    expect(find.text('Commande'), findsNothing);
    expect(find.text('Gestion'), findsNothing);
  }, skip: storeSkip != null);

  testWidgets(
      'P68: tab order is Commande → Historique → (Jeux) → Gestion → '
      'Tableau de bord', (tester) async {
    final (:box, :store) = freshStore();
    addTearDown(store.close);

    await pumpShell(tester, box,
        prefs: const {'show_games_tab': true});

    // Each destination is higher on the rail than the next one.
    double yOf(String label) => tester.getTopLeft(find.byTooltip(label)).dy;
    expect(yOf('Commande'), lessThan(yOf('Historique')));
    expect(yOf('Historique'), lessThan(yOf('Jeux')));
    expect(yOf('Jeux'), lessThan(yOf('Gestion')),
        reason: 'Owner order: Gestion BEFORE Tableau de bord');
    expect(yOf('Gestion'), lessThan(yOf('Tableau de bord')));
  }, skip: storeSkip != null);

  testWidgets('P68: the sidebar switches sections in place', (tester) async {
    final (:box, :store) = freshStore();
    addTearDown(store.close);

    await pumpShell(tester, box);

    await tester.tap(find.byTooltip('Gestion'));
    await tester.pumpAndSettle();
    expect(find.byType(ManagementScreen), findsOneWidget);
    expect(find.byType(OrderScreen), findsNothing);

    // Tapping the current section again is a no-op, not a crash.
    await tester.tap(find.byTooltip('Gestion'));
    await tester.pumpAndSettle();
    expect(find.byType(ManagementScreen), findsOneWidget);

    await tester.tap(find.byTooltip('Commande'));
    await tester.pumpAndSettle();
    expect(find.byType(OrderScreen), findsOneWidget);
    expect(find.byType(ManagementScreen), findsNothing);
  }, skip: storeSkip != null);

  testWidgets('P68: Jeux appears in the sidebar when the setting is on',
      (tester) async {
    final (:box, :store) = freshStore();
    addTearDown(store.close);

    await pumpShell(tester, box,
        prefs: const {'show_games_tab': true});

    expect(find.byTooltip('Jeux'), findsOneWidget,
        reason: 'show_games_tab=true must surface the Jeux destination');
    expect(find.byTooltip('Gestion'), findsOneWidget,
        reason: 'the other destinations must stay');
  }, skip: storeSkip != null);

  testWidgets('P68: Tableau de bord still demands the admin PIN',
      (tester) async {
    final (:box, :store) = freshStore();
    addTearDown(store.close);
    addAdmin(box);

    await pumpShell(tester, box);

    await tester.tap(find.byTooltip('Tableau de bord'));
    await tester.pumpAndSettle();
    expect(find.text('Accès Administrateur'), findsOneWidget,
        reason: 'The dashboard keeps its admin gate after the hub died');

    // Wrong code → refused, still on Commande. (Keypad digits are scoped
    // to the dialog — the category pills now show item counts of their
    // own, so a bare find.text('0') would match them too.)
    final pinKey1 = find.descendant(
        of: find.byType(AdminPinDialog), matching: find.text('1'));
    for (var i = 0; i < 4; i++) {
      await tester.tap(pinKey1);
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(find.byType(DashboardScreen), findsNothing);
    expect(find.byType(OrderScreen), findsOneWidget);
    expect(
        find.text('Accès au tableau de bord restreint aux administrateurs'),
        findsOneWidget);

    // Right code → the dashboard opens.
    await tester.tap(find.byTooltip('Tableau de bord'));
    await tester.pumpAndSettle();
    final pinKey0 = find.descendant(
        of: find.byType(AdminPinDialog), matching: find.text('0'));
    for (var i = 0; i < 4; i++) {
      await tester.tap(pinKey0);
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(find.byType(DashboardScreen), findsOneWidget);
  }, skip: storeSkip != null);

  testWidgets('P68: five taps on the sidebar logo open the dev keypad',
      (tester) async {
    final (:box, :store) = freshStore();
    addTearDown(store.close);

    await pumpShell(tester, box);

    final logo = find.byKey(const Key('app-shell-logo'));
    expect(logo, findsOneWidget);

    for (var i = 0; i < 5; i++) {
      await tester.tap(logo);
      await tester.pump(const Duration(milliseconds: 30));
    }
    await tester.pumpAndSettle();
    expect(find.text('Accès Administrateur'), findsOneWidget,
        reason: 'The hidden dev keypad must survive on the sidebar logo');

    // Cancel → the panel stays closed with the usual refusal.
    await tester.tap(find.text('ANNULER'));
    await tester.pumpAndSettle();
    expect(find.text('Accès développeur restreint'), findsOneWidget);
  }, skip: storeSkip != null);

  testWidgets('P68: session mode still picks the user at boot', (tester) async {
    final (:box, :store) = freshStore();
    addTearDown(store.close);
    final (hash, salt) = AppUser.hashPin('1234');
    box.userBox.put(AppUser(name: 'Karim', pin: hash, pinSalt: salt));

    await pumpShell(tester, box,
        prefs: const {'auth_mode': 'session'});

    // Non-cancelable picker, as before the sidebar existed.
    expect(find.text('Sélectionner un utilisateur'), findsOneWidget);
    expect(find.text('Annuler'), findsNothing);

    await tester.tap(find.text('Karim'));
    await tester.pump();
    for (var i = 0; i < 4; i++) {
      await tester.tap(find.text('${i + 1}'));
      await tester.pump();
    }
    await tester.pumpAndSettle();

    expect(find.text('Sélectionner un utilisateur'), findsNothing);
    expect(find.text('Connecté en tant que : Karim'), findsOneWidget);
    // The name chip is gone — the account icon turns teal instead.
    expect(find.text('Karim'), findsNothing);
    expect(accountIcon(tester).color, AppColors.primary,
        reason: 'The account icon shows who is connected by its color');
  }, skip: storeSkip != null);

  testWidgets('P68: the account icon opens the user picker (cancelable)',
      (tester) async {
    final (:box, :store) = freshStore();
    addTearDown(store.close);
    final (hash, salt) = AppUser.hashPin('1234');
    box.userBox.put(AppUser(name: 'Karim', pin: hash, pinSalt: salt));

    await pumpShell(tester, box); // auth off → nobody connected

    // Gray while nobody is connected.
    expect(accountIcon(tester).color, AppColors.ink3);

    // A simple icon, like Gestion's backup one → opens the modal.
    await tester.tap(find.byKey(const Key('app-shell-account')));
    await tester.pumpAndSettle();
    expect(find.text('Sélectionner un utilisateur'), findsOneWidget);
    expect(find.text('Annuler'), findsOneWidget,
        reason: 'Tapping the icon is cancelable, unlike the session boot');

    await tester.tap(find.text('Karim'));
    await tester.pump();
    for (var i = 0; i < 4; i++) {
      await tester.tap(find.text('${i + 1}'));
      await tester.pump();
    }
    await tester.pumpAndSettle();

    expect(find.text('Connecté en tant que : Karim'), findsOneWidget);
    expect(accountIcon(tester).color, AppColors.primary);
  }, skip: storeSkip != null);

  testWidgets(
      'P68: a pushed order screen keeps its top bar (embedded drops it)',
      (tester) async {
    final (:box, :store) = freshStore();
    addTearDown(store.close);

    // In the shell: no header at all (asserted in the boot test too).
    await pumpShell(tester, box);
    expect(find.byType(OrderScreen), findsOneWidget);
    expect(find.text('Nouvelle Commande'), findsNothing);
    expect(find.byIcon(Icons.receipt_long_rounded),
        findsNWidgets(1), // only the cart panel's decorative icon
        reason: 'The header receipt button must be gone when embedded');

    // Pushed instance (router default): the bar comes back — back
    // arrow + title are what make a pushed screen usable. (Same override
    // count as pumpShell — Riverpod rejects adding/removing overrides.)
    await tester.pumpWidget(ProviderScope(
      overrides: [
        objectBoxProvider.overrideWithValue(box),
        activationGateProvider.overrideWith((ref) async => true),
      ],
      child: const MaterialApp(home: OrderScreen()),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Nouvelle Commande'), findsOneWidget);
    expect(find.byIcon(Icons.arrow_back_ios_new_rounded), findsOneWidget);
    expect(find.byIcon(Icons.receipt_long_rounded), findsNWidgets(2));
  }, skip: storeSkip != null);
}
