import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:objectbox/objectbox.dart' as obx;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:Easify/models/app_user.dart';
import 'package:Easify/models/game_post.dart';
import 'package:Easify/objectbox.dart';
import 'package:Easify/objectbox.g.dart';
import 'package:Easify/providers/dashboard_provider.dart';
import 'package:Easify/screens/settings_screen.dart';
import 'package:Easify/widgets/games_settings_section.dart';

/// Batch 10 — P64: the owner's red screen after adding a user.
///
/// The dialogs in Paramètres created their text controllers OUTSIDE the
/// dialog and disposed them right after `await showDialog` — while the
/// dialog was still on screen during its closing animation. Its fields
/// then rebuilt with dead controllers and threw
/// "A TextEditingController was used after being disposed" → the red
/// screen (debug) / silent instability (release tablets).
///
/// Now every dialog OWNS its controllers and frees them in its own
/// dispose() — after it has really left the screen. These tests drive
/// the exact flows the owner used, on a real ObjectBox store.
void main() {
  final storeAvailable = Platform.environment['PATH']?.split(';').any(
          (d) => File('$d/objectbox.dll').existsSync()) ??
      false;
  final storeSkip = storeAvailable
      ? null
      : 'objectbox.dll not on PATH — build windows debug and add '
          'build\\windows\\x64\\runner\\Debug to PATH';

  ({obx.Store store, Directory dir, ObjectBox objectbox}) openStore(
      String tag) {
    final dir = Directory.systemTemp.createTempSync(tag);
    final store = Store(getObjectBoxModel(), directory: dir.path);
    return (store: store, dir: dir, objectbox: ObjectBox.attach(store));
  }

  // Landscape window like the owner's desktop / tablet — the PIN keypad
  // needs more than 600 px of height (its small-screen mode kicks in
  // below that).
  void setRealisticWindow(WidgetTester tester) {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  Future<void> enterAdminPin(WidgetTester tester) async {
    for (var i = 0; i < 4; i++) {
      await tester.tap(find.text('0'));
      await tester.pumpAndSettle();
    }
  }

  testWidgets('P64: creating a user no longer red-screens (owner flow)',
      (tester) async {
    setRealisticWindow(tester);
    final s = openStore('easify_b10_add');

    final (hash, salt) = AppUser.hashPin('0000');
    s.store.box<AppUser>().put(
        AppUser(name: 'Admin', pin: hash, pinSalt: salt, isAdmin: true));

    await tester.pumpWidget(ProviderScope(
      overrides: [objectBoxProvider.overrideWithValue(s.objectbox)],
      child: const MaterialApp(
        home: Scaffold(body: UserManagementSection()),
      ),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Ajouter'));
    await tester.pumpAndSettle();
    await enterAdminPin(tester);

    expect(find.text('Ajouter un Utilisateur'), findsOneWidget,
        reason: 'PIN accepted → the add dialog should be open');

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Youssef');
    await tester.enterText(fields.at(1), '1234');
    await tester.enterText(fields.at(2), '1234');
    await tester.pumpAndSettle();

    await tester.tap(find.text("Créer l'utilisateur"));
    // Let the closing animation finish — this is exactly the moment the
    // old code had already disposed the controllers (red screen).
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull,
        reason: 'creating a user must not throw — this WAS the red screen');
    expect(s.store.box<AppUser>().getAll().map((u) => u.name),
        contains('Youssef'));
    expect(find.text('Youssef'), findsOneWidget,
        reason: 'the new user must appear in the list');

    s.store.close();
    s.dir.deleteSync(recursive: true);
  }, skip: storeSkip != null);

  testWidgets('P64: changing a user PIN uses the same safe pattern',
      (tester) async {
    setRealisticWindow(tester);
    final s = openStore('easify_b10_pin');

    final (hash, salt) = AppUser.hashPin('0000');
    s.store.box<AppUser>().put(
        AppUser(name: 'Admin', pin: hash, pinSalt: salt, isAdmin: true));
    final (yHash, ySalt) = AppUser.hashPin('1234');
    final youssef =
        AppUser(name: 'Youssef', pin: yHash, pinSalt: ySalt);
    s.store.box<AppUser>().put(youssef);

    await tester.pumpWidget(ProviderScope(
      overrides: [objectBoxProvider.overrideWithValue(s.objectbox)],
      child: const MaterialApp(
        home: Scaffold(body: UserManagementSection()),
      ),
    ));
    await tester.pumpAndSettle();

    // Two users exist (Admin + Youssef) → two PIN buttons; the list is
    // in insertion order, so Youssef's is the last one.
    await tester.tap(find.byTooltip('Modifier le PIN').last);
    await tester.pumpAndSettle();
    await enterAdminPin(tester);

    expect(find.textContaining('Changer le PIN de Youssef'), findsOneWidget);

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), '5678');
    await tester.enterText(fields.at(1), '5678');
    await tester.pumpAndSettle();

    await tester.tap(find.text('Enregistrer le nouveau PIN'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull,
        reason: 'changing a PIN must not throw either (same bug class)');
    final saved = s.store.box<AppUser>().getAll().firstWhere((u) =>
        u.name == 'Youssef' && u.verifyPin('5678'));
    expect(saved.name, 'Youssef', reason: 'the new PIN must really work');

    s.store.close();
    s.dir.deleteSync(recursive: true);
  }, skip: storeSkip != null);

  testWidgets('P64: "Ajouter un Poste" dialog frees its controller safely',
      (tester) async {
    setRealisticWindow(tester);
    SharedPreferences.setMockInitialValues({'show_games_tab': true});
    final s = openStore('easify_b10_post');

    await tester.pumpWidget(ProviderScope(
      overrides: [objectBoxProvider.overrideWithValue(s.objectbox)],
      child: MaterialApp(
        home: Scaffold(
          body: GamesSettingsSection(objectbox: s.objectbox),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    // The section's own add button (the dialog's button has the same
    // label — .first is the one on screen before the dialog opens).
    await tester
        .tap(find.widgetWithText(ElevatedButton, 'Ajouter').first);
    await tester.pumpAndSettle();

    await tester.enterText(
        find.descendant(
            of: find.byType(AlertDialog), matching: find.byType(TextField)),
        'Poste 5');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ElevatedButton, 'Ajouter').last);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(s.store.box<GamePost>().getAll().map((p) => p.label),
        contains('Poste 5'));

    s.store.close();
    s.dir.deleteSync(recursive: true);
  }, skip: storeSkip != null);
}
