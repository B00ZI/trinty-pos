# HANDOFF — next session starts here (created 2026-10-19, after batch 3)

**Read this file first, then `PROBLEMS.md` fully, before saying anything to the owner.**
Everything the owner cares about is recorded in `PROBLEMS.md` (P01–P63 + Decisions log);
the original file-level audit was `AUDIT_EASIFY_2.0.0.2.md` — removed in the
2026-10-20 cleanup (recoverable from git history). This file = the glue:
workflow rules, environment commands, what's done, what's next.

---

## 1. The owner & the workflow (their explicit rules — follow exactly)

- Owner writes informal English, wants **very simple explanations with concrete shop
  stories** ("one day at the café…"), **one plain question at a time**.
- **Nothing changes without approval.** Per batch: explain the problems (what / real-life
  notice / how to see it now / what the fix does) → **wait** → owner says "do batch N" /
  "go" → then implement + test + build + restart + document + commit.
- Problems found while testing are **explained first, fixed only on the owner's say**
  ("find the problem and wait for my say"). The one carried question (P63) was answered
  on 2026-10-20 ("yes it should, you can do that now and close P63") and is now fixed —
  no open questions are being carried; ask about anything new, one at a time.
- UI/design problems are **deferred** to a later UI pass (Section D rows).
- Owner tests personally between batches. **No more `TEST_BATCHN.md` checklist files**
  (owner's cleanup order 2026-10-20 — all checklists deleted): give the test steps
  directly in chat and/or in "What's NEXT" below, plain French-UI terms.
- All work happens in this worktree on branch **3.0.0.0** (renamed from `2.0.0.3`
  on 2026-10-20 — the app jumped to version 3). Branch `2.0.0.2`
  (`9db66ec`, production) and the original folder `C:\Users\HP\Documents\bozi\trinty-pos`
  are **never modified**.

### Product facts that are BY DESIGN (do not "fix" these)

- **Double print**: a normal sale prints **2 copies** (client + kitchen/saving);
  "Ticket Simple" = 1 copy. Print feedback must be **instant**.
- **PIN philosophy (P05)**: PIN = optional deterrent for destructive/admin actions only,
  default `0000`, **no lockout** — deliberate.
- **Market**: small cash-only businesses in Marrakech — no card payment. Promotions,
  freebies for friends and pay-later customers are everyday features. French UI, DH.
- **The owner uses the app mainly on ANDROID tablets** (stated 2026-10-20, batch 6) —
  the Windows build here is the dev/test mirror. Any platform-specific work must
  respect Android first. **APK pipeline is SET UP on this machine** (2026-10-20, see
  "Building the APK" below). Distribution = hand-install, **no Play Store**.
- **Signing-key reality (owner's decision, 2026-10-20)**: the tablets already run an
  old APK signed by a **different machine's key** (that PC is gone, key lost). Smooth
  in-place updates of those old tablets are therefore **impossible** — owner accepts:
  old tablets keep the old app forever; **new/fresh installs** get APKs built here.
  All APKs from this machine sign automatically with `%USERPROFILE%\.android\debug.keystore`
  (auto-created 2026-10-20) — back it up if this machine's identity matters later.
  `applicationId` stays `com.example.Easify` (same as old app, deliberate — new key +
  same id would just be refused; renaming id would fork the app into two icons).
- Release builds (tablets) **skip Flutter assertions** — bugs can be silent there,
  loud in Windows debug (P59 lesson).
- **Extras are per-unit (P61, owner's option B)**: an extra's count applies to every
  unit ("2 thé lait" = 2 lattes); a line with extras is closed (tapping its product
  starts a new line); marker = `"__v": 2` inside the per-line `extraQuantitiesJson`
  (no schema change); old lines without the flag keep the old rule forever.
- **One money formula**: always `PricingService.calculateItemTotal` (snapshot extras).
- **Business day (P19/P27/P28)**: the day boundary lives in
  `StoreConfig.dayStartHour/Minute`; "hours" mode remembers the owner's 2 answers in
  SharedPreferences (`biz_day_mode`, `biz_open_h/m`, `biz_close_h/m`); reset =
  middle of closed hours (`BusinessDayHelper.resetFromHours`); `dayEnd*` fields are
  **dead, never read**; every range query is **end-exclusive `[start, end−1ms]`**.
  Default 00:00 shops behave exactly like stock.

## 2. Environment & commands (this machine)

- Worktree: `C:\Users\HP\Documents\bozi\trinty-pos-2.0.0.2` (Windows, PowerShell).
- Build & run:
  `$env:Path = "$env:Path;C:\dev\flutter\bin"; flutter build windows --debug`
  → `Stop-Process -Name Easify -Force -ErrorAction SilentlyContinue`
  → `Start-Process "...\build\windows\x64\runner\Debug\Easify.exe"`.
- Analyze: exits code 1 when infos exist (**normal**); PowerShell shows harmless
  NativeCommandError noise on stderr. Baseline: **146 infos / 0 errors / 0 warnings** —
  stay ≤ 178 infos, 0 errors.
- Tests: **always pass file paths explicitly**
  (`flutter test test/batch1_printing_test.dart test/batch2_extras_test.dart
  test/batch2_money_parser_test.dart test/batch3_business_day_test.dart
  test/batch4_backup_and_guards_test.dart test/p63_history_today_test.dart
  test/batch5_auth_and_errors_test.dart test/batch6_platform_and_live_test.dart
  test/batch7_categories_test.dart test/batch8_dashboard_trend_test.dart
  test/batch9_french_strings_test.dart test/batch10_dialog_controllers_test.dart
  test/batch11_settings_ui_test.dart test/batch12_hours_list_test.dart
  test/batch13_surge_cleanup_test.dart test/batch14_sidebar_test.dart test/batch15_command_ui_test.dart`) —
  bare `flutter test` hung once, and there is no `test/objectbox_test.dart`
  (`test/widget_test.dart` was deleted in batch 6 — broken template). Baseline:
  **129/129 pass**.
- Real-store tests need `objectbox.dll` on PATH:
  add `;C:\Users\HP\Documents\bozi\trinty-pos-2.0.0.2\build\windows\x64\runner\Debug`
  to `$env:Path` before `flutter test`; without it the batch3 store group **skips
  itself** (declared skip, not a failure).
- **build_runner codegen HANGS on this machine** (stuck ~222/260; kill with
  `taskkill /F /IM dart.exe`). **Never** require `objectbox.g.dart` regeneration —
  all fixes use in-place JSON/flags instead of schema changes.
- Live app DB: `%LOCALAPPDATA%\Easify\objectbox`. To dump it: stop Easify first
  (ObjectBox locks exclusively), open via a temporary flutter test using
  `Store(getObjectBoxModel(), directory: <path>)`, then delete the temp test.
- Owner's current app state (2026-10-19 22:16): **"hours" mode active with reset
  09:00** left over from their own B2/B3 test; they were told how to switch back to
  "Jour standard". Test data: orders #17–#35 dated 19/10 (orders #1–#16 deleted
  earlier). **Batch 6 + batch 7 reviewed by the owner 2026-10-21** ("i already
  reviewed the categories test (batch 7), the batch 6 checks") — no problems
  reported. Batch-8 (P25) build ran 2026-10-21 16:11; the owner installs an
  APK **after his own UI/UX session** ("the app i will do later after ui ux
  fixes").
- Test helper added in batch 4: `ObjectBox.attach(Store)` wraps a manually opened
  store with the app's boxes (used by the real-DB tests; no schema/codegen impact).

## 3. What is DONE (commits on 3.0.0.0 — renamed from 2.0.0.3 — oldest → newest)

| Batch | Commit(s) | Contents |
|---|---|---|
| Batch 1 | `dbf89d8` `1adb67b` `f1144f4` `13dee17` `8d28898` | P13 P14 P16 P29 P31 P32 P33 P35 P36 P37 ✅ (P34 ⚠️ keep) — receipts & printing; two-copy preserved; connect-inside-try; instant "Ticket envoyé"; empty IP/port optional |
| Batch 2 | `d5f5afa` `1111073` `df3e92b` `e182771` | P15 ✅ (extras snapshot) · P22 ✅ (deleted products still count) · P17 ✅ (comma money + "Montant invalide"; tracking = NONE by owner decision) · P18 ✅ (shared MoneyParser, `$`→DH) · P60 ✅ (day-dialog revenue → PricingService) · cart line display (base/extras/Total rows) · **P61 = option B** per-unit extras |
| P62 (found by owner while testing P61) | `fa1ee24` | extra − button targets its own line (was dead outside extras mode; could hit wrong line) |
| Batch 3 | `191a952` | **P19 ✅ P27 ✅ P28 ✅** — one clock for the whole app: funds/expenses/day-dialog/units-sold/auto-clean on the business day (P19b fixed along the way); settings = owner's 2-questions idea with calculated reset (P27); end-exclusive ranges everywhere + picker stores exclusive end (P28). 13 new tests |
| Batch 4 | `b0c5615` + P63 follow-up (same session) | **P23 ✅ P24 ✅ P26 ✅ P30 ✅ P63 ✅** — cart from an old order dropped on a fresh Nouvelle Commande (drafts kept); paid game = order+counter+session+link in ONE sealed tx (both spots); **real full backup v2** (one Sauvegarde button → Exporter/Importer, export by sections, import asks "Ce fichier contient…" first, never wipes, no Wi-Fi password in files, v1 files still import); price 0 ok / negative refused / unique names (products, categories, users — `service/input_rules.dart`); **P63** Histoire snaps to today on open *and* when an old instance is uncovered, plus an "Aujourd'hui" button while browsing. 21 new tests (19 + 2 widget tests) |
| Batch 5 | `37a7e51` | **P42 ✅ P43 ✅ P44 ✅ P45 ✅ P47 ✅ P49 ✅ P50 ✅** — global error handler (`runZonedGuarded` + `PlatformDispatcher.onError` + `FlutterError.onError` → "Une erreur est survenue — réessayez", rate-limited; ErrorBoundary plugged in via `MaterialApp.builder`); 10 context-after-await guards; `dispose()` on all held controllers + dialog fields; dead code deleted (`providers/game_session_provider.dart`, `widgets/bestSellr.dart` incl. its shadowing Product, `comment_dialog.dart`, `order_details.dart`, route `/order/edit/:orderId`, `AuthService.getUsers/verifyPin`, `_printTextLogo`, `_formatPaymentMethod`, unused imports → **6 warnings → 0**); **P47** `setAuthMode`/`getAuthMode` share ONE spelling `per_order` (reader also accepts old `perOrder`) — "PIN par commande" cannot forget itself; **P49** router traces + receipt logging debug-only; **P50** games clock ticks via `ValueNotifier` (only the 2 moving lines rebuild), sessions cached, DB asked ≤ every 10s (~360 queries/hour instead of ~3,600). 7 new tests (`test/batch5_auth_and_errors_test.dart`) |
| Batch 6 | (commit of 2026-10-20, see git log) | **P51 ✅ P52 ✅ P53 ✅ P54 ✅ P55 ✅ P56 ✅ P57 ✅** — owner stated the app is used **mainly on Android tablets**. P53 closed (already in git since batch 2); P55 broken template test deleted; P54 pubspec = real identity (`2.0.0+20002`, French description, 5 dead packages removed); P56 router built ONCE (held by Easify state) + Histoire→Modifier through go_router; P57 live providers (`storeConfigProvider`/`printerConfigProvider`/`allUsersProvider` — settings & users apply immediately, no restart); P51 dev-panel export buttons deleted (Android-only folder, silent no-op on Windows) + `cancelSessionNotification` deleted; **P52** Android: manifest `POST_NOTIFICATIONS`, permission asked once before first alert, growing notification IDs (was `millisecond` 0–999), everything Android-guarded + try/catch, "Partie terminée" alert finally wired to the games auto-end. 6 new tests (`test/batch6_platform_and_live_test.dart`) |
| Batch 7 | (commit of 2026-10-20, see git log) | **P21 ✅** — owner: "do p21". Categories stay linked by NAME (deliberate: ids would need schema + codegen), and `lib/service/category_service.dart` owns the 3 rules that keep the live link true: **rename cascades** to every product behind the old name in ONE write transaction (`putKeepingProducts`) — products can never be orphaned again; **delete refused while products use it** (count in the French message, checked BEFORE the admin PIN); **edit keeps `displayOrder`** (the old dialog rebuilt the entity without it → every edited category reset to 0 and jumped to the front) and **new categories append at the end** (same old bug: created with 0 = front). Legacy orphans (made before this fix) are NOT auto-repaired — the owner is asked
about them (question inlined in section 4). 8 new tests (`test/batch7_categories_test.dart`: 5 service + 3 through the real dialog/card) |
| Batch 8 | (commit of 2026-10-21, see git log) | **P25 ✅** — owner: "go ahad and fix the fake numbers problem on dashbord" (the UI pass itself re-parked: "im planing to do big fix for cosestent ui and colors and better ux… another session"). The dashboard's 3 overview chips (Revenue/Orders/Profit) were hardcoded fiction (`+ 12.5%` `+ 8.4%` `+ 18.7%`, always green). Now `computeTrendPercent` (charts.dart) compares **these 7 days vs the previous 7** — green `+x.x %` up, red `-x.x %` down — and the chip **hides** when the previous week was empty (nothing honest to compare → no invented number). Same chip, real value. 6 new tests (`test/batch8_dashboard_trend_test.dart`: 4 math rules + 2 real-DB widget tests: −50.0 % on a real half-as-good week, no chip on a first week) |
| Batch 9 | (commit of 2026-10-21, see git log) | **P40 ✅ + old-UI-files cleanup** — owner: "chek thos files if ther any thing importent if not ucan remove them… also… the snaky english things u can fix those". `UI_MODERNIZATION_PLAN.md` checked → removed (all important content already in PROBLEMS.md rows + `theme/app_colors.dart` + git history; the PDR itself was never in this repo). Every user-visible English leak fixed: "Dashboard" → "Tableau de bord" (page + hub card), metric cards → "Recettes/Commandes/Dépenses/Bénéfice", chart cards → "Aperçu des …", "Weekly" chip → "7 jours", day names → "Lun…Dim", date filter no longer prints English months, expense widget fully French ("Ajouter une dépense"…), printed-ticket lines → "Caisse moderne"/"Aucun article"/"Easify", Android notification channel → "Alertes parties de jeu" (id kept). Dev panel stays English on purpose (PIN 9999). **Guard test** `test/batch9_french_strings_test.dart` scans `lib/` so English can never sneak back. 2 new tests → **100/100**, analyze 155 infos / 0 errors / 0 warnings; app rebuilt + restarted |
| Batch 10 | (commit of 2026-10-21, see git log) | **P64 ✅ — the owner's red screen after adding a user.** Cause: dialog closures created their TextEditingControllers outside the dialog and disposed them right after `await showDialog` — the dialog is still on screen (closing animation) and its fields rebuilt with dead controllers → "A TextEditingController was used after being disposed". Fix: the 3 dialogs (`_AddUserDialog`, `_ChangePinDialog` in settings_screen.dart, `_LabelInputDialog` in games_settings_section.dart) are real widgets now — they own their controllers, free them in their own `dispose()` (after leaving the screen), and carry their values out through the pop. The games hourly-rate field holds ONE controller for the section's life (was: a fresh undisposed one per rebuild). 3 new tests (`test/batch10_dialog_controllers_test.dart`) drive the real flows on a real store (add user, change PIN, add game post — through the admin keypad). 3 new tests → **103/103**, analyze 155 infos / 0 errors / 0 warnings; app rebuilt + restarted |
| Batch 11 | (commit of 2026-10-21, see git log) | **P65 ✅ — the Settings UI pass, owner's "yes for all".** (1) **6 tabs** in importance order: Utilisateurs → Boutique → Imprimante → Horaires → Jeux → Maintenance — Sécurité merged into Utilisateurs (auth modes = a block in that tab; changing one asks the admin PIN *right there*, tab-level gate removed; Maintenance still PIN-gated to open, now index 5). (2) **Yellow deleted** — `accentYellow`/`accentYellowLight`/`payNowBg`/`payNowText` removed from `app_colors.dart`, all CTAs teal (order Confirmer, Payer/Valider, all save buttons, hub Commande, keypad ✓, rail/mobile tabs selection); new kit `lib/widgets/settings_shell.dart` = one header/card/button style for every section; French texts simplified (short titles: Imprimante, Utilisateurs, Boutique, Horaires, Sécurité, Postes de jeu, Tarif horaire). (3) **Icons unified**: lock = PIN/security (keypad header, PIN fields, dialog titles), schedule = time (Horaires, expense list). (4) **Amber only for real warnings**: kept MODIFIÉE badge, games timer, "admin can't be deleted", "add a user first"; Bénéfice card → green, hub Gestion → violet, dev-panel filter → teal. Bonus: English leak batch 9 missed in `expense_tracking.dart` (`Title/Amount/Cancel/Add/Added:/Delete` → French). 5 new tests (`test/batch11_settings_ui_test.dart`: yellow source-scan, amber-restricted-to-4-files source-scan, 6-tab order, Maintenance gate, security-change gate) → **108/108**, analyze **146** infos / 0 errors / 0 warnings; app rebuilt + restarted |
| Batch 12 | (commit of 2026-10-21, see git log) | **P66 ✅ — the Horaires hours setter.** The Material clock dial (drag a little hand around a circle) is gone: the two hours are **plain dropdown lists of whole hours** (00:00 … 23:00) — owner: "just a simple timer where u can scroll to chose time… no need for 8.30 since we use those times just to calculate the reset time". Same prefs keys (`biz_open_h`/`biz_close_h`, minutes = 0); old 09:30 → rounded to 09:00 on load; junk values fall back to 08:00/20:00. Teal dressing (owner: "make the stter fit the design of the app with teal colrs and evry thing"): chosen hour teal bold + teal ✓, teal chevron/schedule icon, teal focus border, white menu with rLg corners. 2 new tests (`test/batch12_hours_list_test.dart`) → **110/110**, analyze 146 infos / 0 errors / 0 warnings; app rebuilt + restarted |
| Batch 13 | (commit of 2026-10-22, see git log) | **P67 ✅ — ghost count in "Majoration des Prix".** The button said "2 Produits" while nothing existed/selected: the surge list stores product **IDs** and deleting a product left its dead ID forever (the selection dialog only lists living products → zero checks, count 2). Money was never wrong (deleted product can't be ordered, ObjectBox never reuses IDs) — only the count lied and ghosts rode along. Fix: `_pruneDeletedProducts()` on load **and** save keeps only IDs of existing products and persists the cleaned list (switch + amount untouched). 2 new tests (`test/batch13_surge_cleanup_test.dart`) → **112/112**, analyze 146 infos / 0 errors / 0 warnings; app rebuilt + restarted |
| Batch 14 | (commit of 2026-10-22, see git log) | **P68 ✅ — the sidebar shell.** The "Bienvenue" card hub is gone: the app **boots straight into Commande** inside `AppShell` (`lib/screens/app_shell.dart`) — an **icon-only** 72px teal sidebar at tablet width (top tab row under 600px, also icon-only) — owner same-day polish: labels removed (names live in **tooltips**), tab order **Commande/Historique/Jeux/Gestion/Tableau de bord** (Gestion before Tableau de bord), footer = **two icons only** (⚙ Paramètres full-screen + account icon: gray when nobody connected, **teal when a user is**, tap → "Sélectionner un utilisateur" modal; the old name chip is deleted), and the **embedded order screen lost its whole top bar** (56px of redundancy: back arrow gone, Histoire in the sidebar, cart header already counts articles — pushed edit instances from Histoire → Modifier still keep it). Sections switch by **local state inside the shell, NOT router navigation** — every pushed flow is byte-identical (P56 untouched): Histoire → Modifier pushes `/order` with back arrow, receipt button pushes `/history`, ⚙ gear (sidebar bottom) and the dev keypad push `/settings`/`/dev-panel` full-screen. Kept as before: admin PIN on Tableau de bord (wrong → refusal snackbar, no switch), 5-taps on the sidebar **logo** → keypad 9999 → dev panel, activation gate + session-mode picker at boot, show-games pref (Jeux hidden/shown in the sidebar; if hidden while selected → falls back to Commande). Screens gained `showBackButton` (default true; shell passes false) and the order screen's post-save pop is conditional (embedded can never pop the shell). Deleted: `navigation_hub_screen.dart`, `HubSection` enum + hub providers (kept `showGamesProvider`, new `activationGateProvider` for the boot check). Fixed along the way: `UserSelectionDialog` ListTile-in-DecoratedBox framework assertion (now its own transparent `Material`). 10 tests (`test/batch14_sidebar_test.dart` — rewritten same-day for the icon look: tooltips instead of labels, tab-order-by-position, account icon picker + color state, embedded-vs-pushed header) → **122/122**, analyze 146 infos / 0 errors / 0 warnings; app rebuilt + restarted |
| Batch 15 | (commit of 2026-10-22, see git log) | **P69 ✅ — the Commande page polish (pills + search + white right-side cart).** The category drill-down is gone: a **filter bar** sits above the always-visible product grid — "Tous" pill (**default**; all products grouped by category order then product order) + one pill per category (round image + name; **selected = teal fill, white content**). **Search field** at the right end of the pills bar ("Rechercher un produit…" + "Effacer") filters by name in the current view; extras mode ignores it. **Drag-reorder only inside one category** (displayOrder is per-category — "Tous"/searched views use a plain grid; extras grid stays reorderable). **Cart**: white panel, gray line cards + qty chip (white ± buttons), teal prices + teal "Confirmer la Commande", gray-outline "Ticket Simple"; **moved left → right** (1px separator) and **flat** — the rounded top + handle belong to the **phone bottom drawer only** (same white recolor; empty drawer 72→84px fixing a pre-existing 6px clip; no big empty block on the phone — the "Panier vide" header says it). Deleted: the 5 dark-teal `cart*` colors from `app_colors.dart` (only order_screen used them) + `_buildCategoryGrid` + the category breadcrumb (`CategoryCard` stays for Gestion). Hardening: cart count/total/button labels now Flexible/ellipsis/FittedBox (long totals can't overflow the fixed 340px). 7 new tests (`test/batch15_command_ui_test.dart`) → **129/129**, analyze 146 infos / 0 errors / 0 warnings; app rebuilt + restarted |
| P69 round 2 (UI pass, 2026-10-25/26) | `e9dfe59` `d64e642` `863c540` `45059a7` `d25c49e` `80ac937` `c23dc0f` `6a9c4ec` `52bdfb6` | **The owner's Commande + Gestion UI pass**, split into reviewable commits: (1) `e9dfe59` deps (objectbox_generator 4.3.1, analyzer pinned 8.3.0 — build_runner hang fix), (2) `d64e642` **category icons end to end** (`Category.iconName` ObjectBox field, `widgets/category_icons.dart` glyph palette, backup/restore keeps the glyph), (3) `863c540` error snackbar deferred a frame when raised during build, (4) `45059a7` shell wires the **Commande rail toggle** (animated 72px rail wipe; batch14 PIN keypad scoped to its dialog), (5) `d25c49e` **Suppléments move into the product area** — breadcrumb popup replaced by the in-place view (mint canvas, dedicated extras grid with ×N badges, sticky Terminer), `addExtraToLine` API + Option B (extras never merge), ProductCard gains compact/badge + category/long-press slots, (6) `80ac937` **cart line card redesign** — 80px thumb with gradient qty bar [−][n][+], tap = expand extras rows, pinned total both states, ⚙ extras chip with count badge, (7) `c23dc0f` **Commande filter cards + hide-on-scroll + order note** — pills → 150px image cards with live "N produits" counts, row collapses via AnimatedSize while the grid scrolls (never in Suppléments/note), inline order note printed on the ticket, wheel + mouse-drag pan, (8) `6a9c4ec` **Gestion rebuild** — centered icon⇒text tabs, category filter cards, tap=edit / hold=select with multi-select + PIN-guarded bulk delete, big image category cards, icon picker; search + Réordonner removed (`product_item.dart` deleted), (9) `52bdfb6` dead cart-shake removed. 29 new tests across `extras_mode_test`, `cart_line_card_test`, `gestion_grid_test`, `batch16_category_icons_test` → **158/158**, analyze 0 errors / 0 warnings |
| History + Games UI pass (2026-10-28) | `5e807c6` `69fe802` `0396ded` `43a1c0e` `a6b1b4b` `6584f2e` `cfc3bae` (+ docs commit) | The owner's next UI round (P70), 7 code commits: (1) `5e807c6` **"Aujourd'hui" pill** — moved out of the top bar to a floating pill centered at the bottom of the feed (browsing an old day no longer reshapes the header; P63 label/behavior untouched), extra list padding so the pill never hides the last card, (2) `69fe802` **tiny invoice-number search** — 150px numeric `N° facture` input in the top bar; with text it filters orders by number **and sessions by party number across ALL DAYS** (clear × → day feed), French empty state names the query, (3) `0396ded` + `6584f2e` **compact order cards** — number + badges on line 1 with the **actions in the TOP-right** (print = outlined icon+label "Imprimer", edit/delete = plain icons), one meta line (`dd/MM HH:mm · Staff · N art.`), tighter articles box, and the **total alone in the BOTTOM-right** (~half the old height), (4) `43a1c0e` **games top bar dropped** inside the shell (kept when pushed standalone), (5) `a6b1b4b` **modern teal cards** — white bg + 1.5px state-colored border (teal free / amber busy / info prepaid), status chip with a dot, teal icon tile, big tabular-figure timer + price + party/queue lines, "Appuyez pour démarrer" hint, wider grid breakpoints (780/1200, aspect 1.15) so tiles can't squish; P50 clock untouched, (6) `cfc3bae` **delete always asks first** — Annuler / red Supprimer dialog after the existing ownership+PIN gate (the corner icon used to wipe an order on one misplaced tap). New `test/games_cards_test.dart` (no-overflow at 4 window widths + chips/timer/no-bar) and `test/history_card_actions_test.dart` (card geometry + both confirm paths) → **160/160**, analyze 0 errors / 0 warnings |
| Earlier (pre-batch, security/DB) | per Decisions log in PROBLEMS.md | P01 ⚠️ keep · P02 ✅ · P03 ✅ (dev panel PIN 9999) · P04 ✅ (PIN-gated maintenance) · P05 ⚠️ by design · P06 ✅ · P07 ✅ (desktop DB in %LOCALAPPDATA%) · P08 ✅ fail-closed activation · P09 ⚠️ · P10 ⚠️ (owner must back up debug.keystore) · P11 ❌ not a problem · P12 ✅ transactions · P59 ✅ category dropdown crash |

## 4. What's NEXT (in order)

1. **Owner tests — done on his side 2026-10-21:** batch 6 + batch 7 reviewed,
   no problems reported (batch 7's legacy-orphan question never answered with
   a "yes" → no repair tool unless he comes across one). **P64 quick check
   (2026-10-21):** Paramètres → Utilisateurs → Ajouter → admin PIN → name +
   4-digit PIN + "Créer l'utilisateur" → the user appears, **no red screen**;
   same for "Modifier le PIN" and Jeux → "Ajouter un Poste". Only **batch 8**
   (dashboard % chips) awaits his eyes whenever: the 3 overview cards
   (Revenue / Orders / Profit) must show a REAL chip — green `+x.x %` when
   this week beat the previous 7 days, **red `-x.x %`** when it was worse, and
   **no chip at all** when the previous 7 days were empty (totals still show).
   The old `+ 12.5%` / `+ 8.4%` / `+ 18.7%` fiction can never appear again.
   **Batch 11 (Settings) quick check, plain French steps:**
   1. Ouvrir **Paramètres** → il y a **6 onglets seulement** : Utilisateurs,
      Boutique, Imprimante, Horaires, Jeux, Maintenance (plus d'onglet
      "Sécurité" séparé — il est dans Utilisateurs).
   2. Onglet **Utilisateurs** → en dessous, le bloc **Sécurité** avec les 3
      modes ; toucher "PIN par commande" → le **clavier admin apparaît**
      (PIN `0000`) → confirmer → le mode est coché + "Sécurité mise à jour".
   3. Onglet **Maintenance** → le PIN admin est toujours demandé à
      l'ouverture ; annuler → on reste sur Utilisateurs.
   4. **Plus de jaune nulle part** : boutons "Confirmer" (commande),
      "Payer/Valider", tous les "Enregistrer", la carte "Commande" du hub,
      la coche ✓ du clavier PIN → tout est **vert canard (teal)**.
   5. **Le jaune/ambre = avertissements seulement** : badge "MODIFIÉE" en
      Histoire, chrono des jeux presque fini, messages "admin ne peut pas
      être supprimé" / "ajoutez d'abord un utilisateur". La carte
      "Bénéfice" du tableau de bord est maintenant **verte**, la carte
      "Gestion" du hub **violette**.
   6. Vieux wording : titres courts partout ("Imprimante", "Boutique",
      "Horaires" avec "Quand ouvrez-vous et fermez-vous ?").
   **Batch 12 (Horaires setter) quick check:** Paramètres → Horaires →
   "Basé sur mes horaires" → tap "Heure d'ouverture" → **no clock dial**,
   just a list 00:00…23:00 → pick 07:00 (teal + ✓) → the blue line under
   it updates ("Votre journée démarre à 01h30") → "Enregistrer les
   horaires" → reopen → still 07:00. Polish round 2 (owner's feedback):
   clear gap under the two mode radios (divider + 20 px), 24 px between
   the fields, label as a 17 px title, taller touch target, list up to
   560 px tall — finger-scroll on tablets works automatically.
   **Batch 13 (P67 ghost count) quick check:** Paramètres → Boutique →
   "Majoration des Prix" → the button must show the truth: **"Choisir
   Produits"** if every selected product was deleted (it used to say
   "2 Produits" forever), **"1 Produits"** when only one survivor is
   checked → open "Choisir Produits" → only living products, checked
   boxes match the count.
   **Batch 14 (P68 sidebar) quick check** — incl. the same-day polish:
   open the app → it must land **directly on Commande** (no
   "Bienvenue" page, no "Nouvelle Commande" title bar — the products
   start right at the top) with the **icon-only teal rail** on the
   left (press-and-hold an icon → its name appears) in the order
   **Commande → Historique → Jeux (if enabled) → Gestion → Tableau de
   bord** → tap icons, confirm sections switch in place (PIN 0000 on
   Tableau de bord) → build a cart, hop to Historique and back → **the
   cart must still be there** → the ⚙ gear at the bottom opens
   Paramètres full-screen (back arrow returns) → tap the sidebar logo
   **5 times fast** → keypad → 9999 → dev panel opens → the **person
   icon** (gray when nobody is connected, teal after) opens
   "Sélectionner un utilisateur" ("Connecté en tant que : X") →
   Histoire → Modifier must still show its own bar with the back arrow
   and "Modifier N°X". On a phone-width window (<600px) the rail
   becomes an icon-only top row.

   **Batch 15 (P69 Commande pills + search + white cart) quick check:**
   open the app → Commande must open on **"Tous"** (all products, no
   category cards) with the pill row on top → tap "Cafés" → only that
   category shows → tap "Tous" → everything is back → type "thé" in
   **Rechercher un produit** → only matching products → "Effacer" → all
   back → the **cart panel is on the RIGHT, white, flat** (no rounded
   top, no handle): add products → gray line cards, teal prices, teal
   **Confirmer la Commande**, gray **Ticket Simple** → drag a product
   inside one category to reorder (works) → on "Tous" dragging must do
   nothing → a phone-width window keeps the bottom drawer (rounded top
   + handle, white inside).

   **P69 round 2 (Commande cards + note + Suppléments + Gestion) quick check:**
   open the app → Commande opens on "Tous" with a row of **photo filter
   cards** (48px image + name + "N produits") → scroll the product grid down
   a little → the card row **slides away**, scroll back to the top → it
   returns → add 2 products to the cart → each line is a **card with the
   photo on the left** (a [−][n][+] bar over its bottom): tap ± → quantity
   changes without opening anything, tap the card → it **expands** to show
   the extras rows (× to remove one), tap again → collapses, the total stays
   pinned bottom-right → tap the **⚙ badge** (top-right of the card) → the
   product area becomes **Suppléments** (mint canvas, "Suppléments · name"
   title, sticky **Terminer**) → tap an extra → it lands on that line with
   an ×N badge (adding it to another line keeps them **separate** — no
   merging) → **Terminer** → back to products → tap **Note** (right of the
   card row) → type → the note prints on the ticket, clearing it empties the
   field → **Tous** returns everything. In **Gestion**: two big centered
   tabs **[Produits] [Catégories]** → the same photo filter cards under them
   → **tap a product = edit**, **hold a product = select mode** → tap 2-3
   more → the bar counts them → delete → admin PIN → gone together → hold a
   **category card** → select → delete → PIN → (a category with products is
   refused **before** the PIN with the count message) → **Catégories** tab
   shows **big image cards** → edit one → the **icon picker** (pick a glyph,
   it shows on the Commande filter cards too). The **Sauvegarde** icon is
   top-right (tooltip only, no label); export → import on a test device →
   category icons survive.

   **History + Games UI (2026-10-28) quick check:**
   Histoire → the header must **never change shape**: while on today there is
   no "Aujourd'hui" button; tap ‹ once → the header stays exactly as it was
   and a **teal-outlined pill "Aujourd'hui" floats centered at the bottom**
   (the last card still reachable) → tap it → today. Type `45` in the small
   **N° facture** box (right of the date filter) → only cards whose order
   number contains 45 show — **from any day**, plus matching parties → × →
   the day view is back; garbage digits → "Aucun résultat pour « … »".
   Order cards must now be **compact**: number + badges on line 1 with the
   **actions in the top-right** — a teal outlined **[🖨 Imprimer]** (icon +
   text) then the ✎ and 🗑 icons; `hh:mm · Staff · N art.` on line 2,
   articles in a tight box, and the **total alone in the bottom-right
   corner**. Tap 🗑 → a confirmation **must** appear ("Supprimer la commande
   N° X ?" → **Annuler** keeps the order, **Supprimer** in red really
   deletes it). Jeux → **no top bar** inside the sidebar shell (cards
   start at the top); each card is white with a **colored border**: teal +
   `DISPONIBLE` chip + "Appuyez pour démarrer" when free (tap starts a party,
   hold picks a duration), amber + `EN COURS` + big timer + price + `Partie
   #N` + `Suivant #N` + the queue **+** when running (timer ticks every
   second, card does not flicker), blue + `PRÉPAYÉ` for prepaid; resize the
   window narrow → tiles switch to 3 then 2 columns, nothing clips.
2. **After the owner's UI/UX session: build a fresh APK** (recipe §6) — the
   current `Documents\Easify-v3.0.0.apk` predates his UI changes and stays
   only as the interim build. He installs the fresh one on a tablet that
   doesn't have the app → verify P52 notifications on real Android (never yet
   run on real hardware). Line **3.0.0.0 pushed to GitHub** incl. the keystore
   (owner's informed call on the public repo). Old tablets stay on their old
   app (their key is lost — owner accepted; migration = nice-to-have, not
   needed).
3. **Leftovers, individually yes/no** (re-checked 2026-10-21 while hunting for
   non-UI problems — nothing new found): P20 (ObjectBox indexes — **codegen risk:
   requires objectbox.g.dart regeneration which HANGS; propose deferring or doing
   on another machine**), P46 (repository layer drift — recommend defer), P48
   (pointycastle override in license path — keep, owner decided). ~~P21~~ done
   in batch 7, ~~P40~~ done in batch 9.
4. **Section D UI items — CLOSED 2026-10-26.** ~~Settings = batch 11 (P65)~~
   done earlier; ~~P25~~ batch 8; ~~P40~~ batch 9. The P69 round 2 (see §3)
   finished the rest: ~~**P38**~~ teal stays (decided — the whole round was
   built and approved in teal), ~~**P39**~~ sizes redefined by the owner's own
   layout (140px/0.78 product cards, 150px filter cards, 80px cart thumbs),
   ~~**P41**~~ every image card falls back to the category glyph, ~~**P58**~~
   hold = select, now multi-select with PIN-guarded bulk delete. Only leftover
   follow-up: after the owner's eyes on this round, fresh Windows build +
   fresh APK (§6). Note from P51: if he ever wants fancy fonts offline on
   tablets, bundle google_fonts TTFs as assets (needs a yes).

## 5. Per-batch definition of done

1. Implement (in-place flags/JSON only — no schema changes, no codegen).
2. New/updated unit tests in `test/batchN_*.dart`; all previous tests still pass.
3. `flutter analyze` ≤ 178 infos, 0 errors.
4. `flutter build windows --debug`, stop old Easify, start new one.
5. Update `PROBLEMS.md` rows + Decisions log entry (with the owner's own words when
   they made the call); give the owner the test steps **in chat** (simple steps,
   French UI labels, expected results — no checklist files since the 2026-10-20
   cleanup).
6. Commit with a descriptive message referencing the P-numbers.

Files that are the "spine" of the app for money/time:
`lib/service/pricing_service.dart` (money), `lib/service/business_day_helper.dart`
(days), `lib/repositories/order_repository.dart` + `expense_repository.dart` +
`funds_repository.dart` (all end-exclusive ranges), `lib/models/order_item.dart`
(extras JSON + `__v:2`), `lib/providers/order_provider.dart` (cart), 
`lib/service/money_parser.dart` (input parsing).

## 6. Building the APK (Android) — set up 2026-10-20

Toolchain (no admin, no Android Studio):
- **JDK 17**: `C:\dev\android-tools\jdk\jdk-17.0.20.1+1` (Temurin zip).
- **Android SDK**: `C:\dev\android-sdk` (cmdline-tools + platform-tools +
  platforms;android-36 + build-tools;36.0.0; licenses accepted).
- `flutter config --android-sdk C:\dev\android-sdk` already set.
- android/ template bumped to current Flutter minimums: Gradle **8.14.3**
  (wrapper), AGP **8.11.1**, Kotlin **2.2.20** (settings.gradle.kts);
  `android.builtInKotlin=false` + `android.newDsl=false` added by Flutter migrator.

Build command (PowerShell, from the worktree):
```powershell
$env:JAVA_HOME = 'C:\dev\android-tools\jdk\jdk-17.0.20.1+1'
$env:Path = "$env:JAVA_HOME\bin;$env:Path;C:\dev\flutter\bin"
flutter build apk --release
# → build\app\outputs\flutter-apk\app-release.apk  (~72 MB, takes ~17 min first time)
```

Signing: **no key.properties** — Flutter signs release APKs with this machine's
debug keystore `C:\Users\HP\.android\debug.keystore` (auto-created 2026-10-20).
That IS the app's real identity for anything installed from here on; back it up
(`%USERPROFILE%\.android\debug.keystore`) or a future PC cannot update them.
**Copy kept for the owner**: `C:\Users\HP\Documents\cle-de-signature-easify.keystore`
(owner told to store it somewhere permanent — this is a temporary job PC). Debug
keystore credentials (standard): store password `android`, alias `androiddebugkey`,
key password `android` — needed to wire `android/key.properties` on a future machine.
`applicationId` remains `com.example.Easify` — same id as the old tablet app.
