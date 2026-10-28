import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:objectbox/objectbox.dart' as obx;

import 'package:Easify/models/game_post.dart';
import 'package:Easify/models/game_session.dart';
import 'package:Easify/objectbox.dart';
import 'package:Easify/objectbox.g.dart';
import 'package:Easify/providers/dashboard_provider.dart';
import 'package:Easify/screens/games_screen.dart';

/// Games redesign (owner, 2026-10-28):
///
///  * no 56px top bar inside the shell (showBackButton: false → no bar);
///  * white card + colored BORDER per state (teal free / amber busy),
///    a status chip with a dot, the teal icon tile, title, big tabular
///    timer + price + party line on the busy card;
///  * the layout must hold without overflow at every window width the
///    grid switches breakpoints at (2 / 3 / 4 columns).
void main() {
  final storeAvailable = Platform.environment['PATH']
          ?.split(';')
          .any((d) => File('$d/objectbox.dll').existsSync()) ??
      false;
  final storeSkip = storeAvailable
      ? null
      : 'objectbox.dll not on PATH — build windows debug and add '
          'build\\windows\\x64\\runner\\Debug to PATH';

  /// Four posts; the first one hosts a running (non-prepaid) party #7.
  ({ObjectBox box, obx.Store store}) seededStore() {
    final tmpDir = Directory.systemTemp.createTempSync('easify_games');
    final store = obx.Store(getObjectBoxModel(), directory: tmpDir.path);
    final box = ObjectBox.attach(store);
    final posts =
        List.generate(4, (i) => GamePost(label: 'Poste ${i + 1}'));
    box.gamePostBox.putMany(posts);
    posts.first.isActive = true;
    box.gamePostBox.put(posts.first);
    box.gameSessionBox.put(GameSession(
      postLabel: 'Poste 1',
      partyNumber: 7,
      tierLabel: 'Standard',
      startTime: DateTime.now().subtract(const Duration(minutes: 12)),
      ratePerHour: 50,
      status: 0,
    )..post.target = posts.first);
    return (box: box, store: store);
  }

  Future<void> pumpGames(WidgetTester tester, ObjectBox box) async {
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [objectBoxProvider.overrideWithValue(box)],
      child: const MaterialApp(home: GamesScreen(showBackButton: false)),
    ));
    // Two pumps: the ObjectBox watch streams deliver their first list on a
    // microtask, so the real grid lays out in the second frame.
    await tester.pump();
    await tester.pump();
  }

  /// Drain every recorded exception (several cards can overflow at once).
  List<Object> drainExceptions(WidgetTester tester) {
    final errs = <Object>[];
    while (true) {
      final ex = tester.takeException();
      if (ex == null) break;
      errs.add(ex);
    }
    return errs;
  }

  testWidgets(
      'games cards: chip + timer + border, no top bar — and NO overflow '
      'at 4, 3 or 2 columns', (tester) async {
    final (:box, :store) = seededStore();
    addTearDown(store.close);

    for (final size in const [
      Size(1280, 800), // 4 columns
      Size(1100, 720), // 3 columns
      Size(900, 650), // 3 columns
      Size(700, 600), // 2 columns
    ]) {
      tester.view.physicalSize = size;
      await pumpGames(tester, box);
      expect(drainExceptions(tester), isEmpty,
          reason: 'no RenderFlex overflow at ${size.width.toInt()}px');
    }

    // Inside the shell there is NO top bar — the rail says where you are.
    expect(find.text('Postes de Jeu'), findsNothing);

    // The three free cards: teal chip + a start hint.
    expect(find.text('DISPONIBLE'), findsNWidgets(3));
    expect(find.text('Appuyez pour démarrer'), findsNWidgets(3));

    // The busy card: amber chip, party line, running clock, price.
    expect(find.text('EN COURS'), findsOneWidget);
    expect(find.text('Partie #7'), findsOneWidget);
    expect(find.textContaining('00:12'), findsOneWidget);
    expect(find.textContaining(' DH'), findsWidgets);

    // Unmount so the 1s periodic clock timer is cancelled.
    await tester.pumpWidget(const SizedBox());
  }, skip: storeSkip != null);
}
