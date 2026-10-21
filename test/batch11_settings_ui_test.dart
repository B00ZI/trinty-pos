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
import 'package:Easify/screens/settings_screen.dart';

/// Batch 11 — P65: the owner's Settings rebuild.
///
/// His three decisions (2026-10-21: "yes for all"):
///  1. 6 tabs, Sécurité merged into Utilisateurs, importance order;
///  2. yellow removed everywhere — teal is THE app color;
///  3. amber kept only for real warnings.
///
/// These tests lock all three: the token can't come back, amber can't
/// leak into decoration again, the tab structure stays as agreed, and
/// the merged security block still asks the admin PIN before changing.
void main() {
  final storeAvailable = Platform.environment['PATH']?.split(';').any(
          (d) => File('$d/objectbox.dll').existsSync()) ??
      false;
  final storeSkip = storeAvailable
      ? null
      : 'objectbox.dll not on PATH — build windows debug and add '
          'build\\windows\\x64\\runner\\Debug to PATH';

  test('P65: yellow is gone from the codebase (source scan)', () {
    final offenders = <String>[];
    for (final entry in Directory('lib').listSync(recursive: true)) {
      if (entry is! File || !entry.path.endsWith('.dart')) continue;
      final content = entry.readAsStringSync();
      for (final bad in ['accentYellow', 'payNowBg', 'payNowText']) {
        if (content.contains(bad)) {
          offenders.add('${entry.path.replaceAll('\\', '/')} → "$bad"');
        }
      }
    }
    expect(offenders, isEmpty,
        reason: 'Yellow must never come back (owner decision, 2026-10-21):\n'
            '${offenders.join('\n')}');
  });

  test('P65: amber is only used for real warnings', () {
    // Files where amber is allowed: it ALWAYS means "watch out" there.
    const allowed = {
      'lib/theme/app_colors.dart', // the token itself
      'lib/screens/history_screen.dart', // the "MODIFIÉE" badge
      'lib/screens/games_screen.dart', // timer about to run out
      'lib/screens/settings_screen.dart', // "admin can't be deleted" +
      // "add a user before enabling security"
    };
    final offenders = <String>[];
    for (final entry in Directory('lib').listSync(recursive: true)) {
      if (entry is! File || !entry.path.endsWith('.dart')) continue;
      final path = entry.path.replaceAll('\\', '/');
      if (allowed.contains(path)) continue;
      if (entry.readAsStringSync().contains('AppColors.warning')) {
        offenders.add(path);
      }
    }
    expect(offenders, isEmpty,
        reason: 'Amber is reserved for real warnings only:\n'
            '${offenders.join('\n')}');
  });

  testWidgets(
      'P65: 6 tabs in importance order, Sécurité merged into Utilisateurs',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final tmpDir = Directory.systemTemp.createTempSync('easify_b11_tabs');
    final store = obx.Store(getObjectBoxModel(), directory: tmpDir.path);
    final objectbox = ObjectBox.attach(store);

    await tester.pumpWidget(ProviderScope(
      overrides: [objectBoxProvider.overrideWithValue(objectbox)],
      child: const MaterialApp(home: SettingsScreen()),
    ));
    await tester.pumpAndSettle();

    final rail = tester.widget<NavigationRail>(find.byType(NavigationRail));
    expect(rail.destinations.length, 6, reason: '7 tabs → 6 (Sécurité merged)');
    expect(rail.selectedIndex, 0);

    // The agreed order: Utilisateurs, Boutique, Imprimante, Horaires,
    // Jeux, Maintenance.
    final labels = rail.destinations
        .map((d) => (d.label as Text).data)
        .toList(growable: false);
    expect(labels, [
      'Utilisateurs',
      'Boutique',
      'Imprimante',
      'Horaires',
      'Jeux',
      'Maintenance',
    ]);

    // The first tab carries BOTH blocks now.
    expect(find.text('Utilisateurs'), findsWidgets);
    expect(find.text('Sécurité'), findsOneWidget);
    expect(find.text('PIN par commande'), findsOneWidget,
        reason: 'the auth modes live inside the merged tab');

    store.close();
    tmpDir.deleteSync(recursive: true);
  }, skip: storeSkip != null);

  testWidgets('P65: opening Maintenance still asks the admin PIN',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final tmpDir = Directory.systemTemp.createTempSync('easify_b11_gate');
    final store = obx.Store(getObjectBoxModel(), directory: tmpDir.path);
    final objectbox = ObjectBox.attach(store);
    final (hash, salt) = AppUser.hashPin('0000');
    store.box<AppUser>().put(
        AppUser(name: 'Admin', pin: hash, pinSalt: salt, isAdmin: true));

    await tester.pumpWidget(ProviderScope(
      overrides: [objectBoxProvider.overrideWithValue(objectbox)],
      child: const MaterialApp(home: SettingsScreen()),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Maintenance'));
    await tester.pumpAndSettle();
    expect(find.text('Accès Administrateur'), findsOneWidget,
        reason: 'Maintenance (was index 6, now 5) must stay PIN-gated');

    // Wrong on purpose first: pop without a PIN → stay on Utilisateurs.
    Navigator.of(tester.element(find.text('Accès Administrateur'))).pop();
    await tester.pumpAndSettle();
    expect(find.text('Nettoyage automatique'), findsNothing);
    expect(tester.widget<NavigationRail>(find.byType(NavigationRail)).selectedIndex, 0);

    // Right PIN → Maintenance opens.
    await tester.tap(find.text('Maintenance'));
    await tester.pumpAndSettle();
    for (var i = 0; i < 4; i++) {
      await tester.tap(find.text('0'));
      await tester.pumpAndSettle();
    }
    expect(find.text('Nettoyage automatique'), findsOneWidget);

    store.close();
    tmpDir.deleteSync(recursive: true);
  }, skip: storeSkip != null);

  testWidgets('P65: changing the security mode asks the admin PIN',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});

    final tmpDir = Directory.systemTemp.createTempSync('easify_b11_auth');
    final store = obx.Store(getObjectBoxModel(), directory: tmpDir.path);
    final objectbox = ObjectBox.attach(store);
    final (hash, salt) = AppUser.hashPin('0000');
    store.box<AppUser>().put(
        AppUser(name: 'Admin', pin: hash, pinSalt: salt, isAdmin: true));
    final (yHash, ySalt) = AppUser.hashPin('1234');
    store.box<AppUser>().put(AppUser(name: 'Youssef', pin: yHash, pinSalt: ySalt));

    await tester.pumpWidget(ProviderScope(
      overrides: [objectBoxProvider.overrideWithValue(objectbox)],
      child: const MaterialApp(home: SettingsScreen()),
    ));
    await tester.pumpAndSettle();

    // The old tab-level gate is gone; the gate moved to the action.
    await tester.ensureVisible(find.text('PIN par commande'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('PIN par commande'));
    await tester.pumpAndSettle();
    expect(find.text('Accès Administrateur'), findsOneWidget,
        reason: 'the security choice must not be free anymore');

    for (var i = 0; i < 4; i++) {
      await tester.tap(find.text('0'));
      await tester.pumpAndSettle();
    }

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('auth_mode'), 'per_order');
    expect(tester.takeException(), isNull);

    store.close();
    tmpDir.deleteSync(recursive: true);
  }, skip: storeSkip != null);
}
