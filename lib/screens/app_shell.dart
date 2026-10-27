import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/app_user.dart';
import '../providers/dashboard_provider.dart';
import '../providers/navigation_provider.dart';
import '../router.dart';
import '../service/auth_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import '../widgets/admin_pin_dialog.dart';
import '../widgets/activation_dialog.dart';
import '../widgets/user_selection_dialog.dart';
import 'dashboard_screen.dart';
import 'games_screen.dart';
import 'history_screen.dart';
import 'management_screen.dart';
import 'order_screen.dart';

/// P68 — the app's permanent shell: a teal sidebar (top tabs on phones)
/// that replaces the old welcome hub. The app boots straight into
/// Commande; sections switch in place, so the cart and every screen's
/// state live exactly where they did before.
///
/// Pushed flows are untouched: Paramètres and the dev panel open
/// full-screen on top (with their back arrows), and Histoire → Modifier
/// still pushes the order screen through the router.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  bool _isLoading = true;
  bool _isCheckingActivation = true;
  AppUser? _selectedUser;
  // Path (not index) so hiding/ showing Jeux can't shift the selection.
  String _currentSection = AppRoutes.order;
  DateTime? _lastTitleTap;
  int _titleTapCount = 0;
  // P69: the Commande page owns a toggle that hides the rail completely
  // (owner, 2026-10-23) — session-only, restarting the app shows it again.
  bool _railCollapsed = false;

  @override
  void initState() {
    super.initState();
    _initShowGames();
    _checkActivation();
  }

  Future<void> _initShowGames() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getBool('show_games_tab') ?? false;
    ref.read(showGamesProvider.notifier).state = saved;
    if (mounted) {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _checkActivation() async {
    final activated = await ref.read(activationGateProvider.future);
    if (mounted) {
      setState(() => _isCheckingActivation = false);
      if (!activated) {
        await _showActivationDialog();
      }
      _checkSessionAuth();
    }
  }

  Future<void> _checkSessionAuth() async {
    final mode = await AuthService.getAuthMode();
    if (mode == AuthMode.session && mounted) {
      _showUserSelectionFlow(isCancelable: false);
    }
  }

  Future<void> _showActivationDialog() async {
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => ActivationDialog(
        onActivated: () => Navigator.of(context).pop(),
      ),
    );
  }

  void _showUserSelectionFlow({bool isCancelable = true}) async {
    final objectbox = ref.read(objectBoxProvider);
    final selected = await showDialog<AppUser>(
      context: context,
      barrierDismissible: isCancelable,
      builder: (context) => UserSelectionDialog(
        objectbox: objectbox,
        isCancelable: isCancelable,
      ),
    );
    if (selected != null && mounted) {
      setState(() => _selectedUser = selected);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Connecté en tant que : ${selected.name}')),
      );
    }
  }

  /// The 5 taps only reveal the keypad — the panel itself opens with the
  /// fixed owner code (PROBLEMS.md P03). Same secret as the old hub
  /// title, now on the sidebar logo.
  void _onLogoTap() {
    final now = DateTime.now();
    if (_lastTitleTap != null &&
        now.difference(_lastTitleTap!) < const Duration(milliseconds: 600)) {
      _titleTapCount++;
    } else {
      _titleTapCount = 1;
    }
    _lastTitleTap = now;

    if (_titleTapCount >= 5) {
      _titleTapCount = 0;
      _openDevPanel();
    }
  }

  Future<void> _openDevPanel() async {
    final objectbox = ref.read(objectBoxProvider);
    final allowed =
        await AdminPinDialog.verifyFixedCode(context, objectbox, '9999');
    if (!mounted) return;
    if (allowed) {
      context.push(AppRoutes.devPanel);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Accès développeur restreint')),
      );
    }
  }

  /// Sidebar tap: the dashboard stays admin-only, exactly like the old
  /// hub card (a wrong/ cancelled PIN never leaves the current section).
  Future<void> _selectSection(String path) async {
    if (path == AppRoutes.dashboard) {
      final objectbox = ref.read(objectBoxProvider);
      final isAdmin = await AdminPinDialog.verify(context, objectbox);
      if (!mounted) return;
      if (!isAdmin) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text(
                  'Accès au tableau de bord restreint aux administrateurs')),
        );
        return;
      }
    }
    setState(() => _currentSection = path);
  }

  /// The destination list is rebuilt from this one function so the
  /// sidebar, the mobile tabs and the body can never disagree about
  /// which sections exist (Jeux follows show_games_tab).
  /// Order is the owner's call (2026-10-22): Commande → Historique →
  /// Jeux → Gestion → Tableau de bord.
  List<_SectionSpec> _specsFor(bool showGames) => [
        const _SectionSpec(
          path: AppRoutes.order,
          icon: Icons.shopping_cart_outlined,
          selectedIcon: Icons.shopping_cart,
          label: 'Commande',
        ),
        const _SectionSpec(
          path: AppRoutes.history,
          icon: Icons.receipt_long_outlined,
          selectedIcon: Icons.receipt_long,
          label: 'Historique',
        ),
        if (showGames)
          const _SectionSpec(
            path: AppRoutes.games,
            icon: Icons.sports_esports_outlined,
            selectedIcon: Icons.sports_esports,
            label: 'Jeux',
          ),
        const _SectionSpec(
          path: AppRoutes.management,
          icon: Icons.inventory_2_outlined,
          selectedIcon: Icons.inventory_2,
          label: 'Gestion',
        ),
        const _SectionSpec(
          path: AppRoutes.dashboard,
          icon: Icons.analytics_outlined,
          selectedIcon: Icons.analytics,
          label: 'Tableau de bord',
        ),
      ];

  void _toggleRail() => setState(() => _railCollapsed = !_railCollapsed);

  Widget _sectionWidget(String path, {required bool isMobile}) {
    switch (path) {
      case AppRoutes.history:
        return HistoryScreen(
          currentUser: _selectedUser,
          showBackButton: false,
        );
      case AppRoutes.games:
        return GamesScreen(
          assignedUser: _selectedUser,
          showBackButton: false,
        );
      case AppRoutes.dashboard:
        return const DashboardScreen(showBackButton: false);
      case AppRoutes.management:
        return const ManagementScreen(showBackButton: false);
      default:
        return OrderScreen(
          assignedUser: _selectedUser,
          showBackButton: false,
          // Phones have no rail (top tabs instead) → no toggle button.
          sidebarCollapsed: _railCollapsed,
          onToggleSidebar: isMobile ? null : _toggleRail,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final showGames = ref.watch(showGamesProvider);
    final isMobile = MediaQuery.of(context).size.width < 600;

    if (_isCheckingActivation || _isLoading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    final specs = _specsFor(showGames);
    // Jeux turned off in Paramètres while it was open → fall back.
    final currentPath = specs.any((s) => s.path == _currentSection)
        ? _currentSection
        : AppRoutes.order;

    return Scaffold(
      backgroundColor: AppColors.surface1,
      body: SafeArea(
        child: isMobile
            ? Column(
                children: [
                  _buildMobileBar(specs, currentPath),
                  Container(height: 1, color: AppColors.surface3),
                  Expanded(child: _sectionWidget(currentPath, isMobile: true)),
                ],
              )
            : Row(
                children: [
                  // P69: one animated block — rail (72) + hairline (1) ⇄ 0.
                  // The overflow box keeps the rail's own width fixed so it
                  // wipes shut instead of squishing its icons, and hardEdge
                  // clips the overflow during the 250ms sweep.
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    curve: Curves.easeInOut,
                    width: _railCollapsed ? 0 : 73,
                    clipBehavior: Clip.hardEdge,
                    decoration: BoxDecoration(
                      color: AppColors.surface1,
                      border: _railCollapsed
                          ? null
                          : const Border(
                              right: BorderSide(
                                  color: AppColors.surface3, width: 1)),
                    ),
                    child: _railCollapsed
                        ? null
                        : OverflowBox(
                            maxWidth: 73,
                            alignment: Alignment.topLeft,
                            child: _buildSidebar(specs, currentPath),
                          ),
                  ),
                  Expanded(child: _sectionWidget(currentPath, isMobile: false)),
                ],
              ),
      ),
    );
  }

  // ─── Desktop: sidebar ─────────────────────────────────────────────────────

  Widget _buildSidebar(List<_SectionSpec> specs, String currentPath) {
    return Container(
      // Owner (2026-10-22): labels removed → the rail slims to 72px and
      // the freed width goes back to the product grid.
      width: 72,
      color: AppColors.surface1,
      child: Column(
        children: [
          const SizedBox(height: AppSpacing.space3),
          // The logo keeps the old hub's 5-taps → dev keypad secret.
          GestureDetector(
            key: const Key('app-shell-logo'),
            onTap: _onLogoTap,
            behavior: HitTestBehavior.opaque,
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.space2),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: Image.asset(
                  'lib/assets/easify (1).png',
                  width: 28,
                  height: 28,
                  fit: BoxFit.cover,
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.space2),
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                children: [
                  for (final spec in specs)
                    _buildNavItem(spec, spec.path == currentPath),
                ],
              ),
            ),
          ),
          Container(height: 1, color: AppColors.surface3),
          // Owner (2026-10-22): bottom keeps exactly two icons —
          // ⚙ Paramètres (full-screen) + the account icon that opens
          // the user picker (styled like Gestion's backup icon).
          Padding(
            padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.space2, vertical: AppSpacing.space2),
            child: Column(
              children: [
                IconButton(
                  key: const Key('app-shell-settings'),
                  onPressed: () => context.push(AppRoutes.settings),
                  icon: const Icon(Icons.settings_outlined,
                      size: 22, color: AppColors.ink3),
                  tooltip: 'Paramètres',
                  visualDensity: VisualDensity.compact,
                ),
                IconButton(
                  key: const Key('app-shell-account'),
                  onPressed: () => _showUserSelectionFlow(),
                  icon: Icon(
                    Icons.person_outline,
                    size: 22,
                    color: _selectedUser != null
                        ? AppColors.primary
                        : AppColors.ink3,
                  ),
                  tooltip: "Changer d'utilisateur",
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// One destination — icon only, dead-center in the rail (owner's
  /// call: text removed 2026-10-22). The tooltip keeps the name, same
  /// convention as Gestion's icons.
  Widget _buildNavItem(_SectionSpec spec, bool selected) {
    return Tooltip(
      message: spec.label,
      child: InkWell(
        onTap: () => _selectSection(spec.path),
        borderRadius: AppRadius.rMd,
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          height: 46,
          decoration: BoxDecoration(
            color: selected
                ? AppColors.primary.withValues(alpha: 0.12)
                : Colors.transparent,
            borderRadius: AppRadius.rMd,
          ),
          child: Center(
            child: Icon(
              selected ? spec.selectedIcon : spec.icon,
              size: 24,
              color: selected ? AppColors.primary : AppColors.ink4,
            ),
          ),
        ),
      ),
    );
  }

  // ─── Mobile (<600px): top tab row, like Paramètres ────────────────────────

  Widget _buildMobileBar(List<_SectionSpec> specs, String currentPath) {
    return SizedBox(
      height: 52,
      child: Row(
        children: [
          const SizedBox(width: AppSpacing.space2),
          GestureDetector(
            key: const Key('app-shell-logo'),
            onTap: _onLogoTap,
            behavior: HitTestBehavior.opaque,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: Image.asset(
                'lib/assets/easify (1).png',
                width: 22,
                height: 22,
                fit: BoxFit.cover,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.space2),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final spec in specs)
                    _buildMobileTab(spec, spec.path == currentPath),
                ],
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.settings_outlined,
                size: 20, color: AppColors.ink3),
            onPressed: () => context.push(AppRoutes.settings),
            tooltip: 'Paramètres',
          ),
          // Account icon always visible (opens the picker); teal when a
          // user is connected — same idea as the desktop footer.
          IconButton(
            key: const Key('app-shell-account'),
            onPressed: () => _showUserSelectionFlow(),
            icon: Icon(
              Icons.person_outline,
              size: 20,
              color: _selectedUser != null ? AppColors.primary : AppColors.ink3,
            ),
            tooltip: "Changer d'utilisateur",
          ),
        ],
      ),
    );
  }

  Widget _buildMobileTab(_SectionSpec spec, bool selected) {
    return Tooltip(
      message: spec.label,
      child: GestureDetector(
        onTap: () => _selectSection(spec.path),
        child: Container(
          padding: const EdgeInsets.all(10),
          margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
          decoration: BoxDecoration(
            color: selected
                ? AppColors.primary.withValues(alpha: 0.12)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Icon(
            selected ? spec.selectedIcon : spec.icon,
            size: 18,
            color: selected ? AppColors.primary : AppColors.ink3,
          ),
        ),
      ),
    );
  }
}

class _SectionSpec {
  final String path;
  final IconData icon;
  final IconData selectedIcon;
  final String label;

  const _SectionSpec({
    required this.path,
    required this.icon,
    required this.selectedIcon,
    required this.label,
  });
}
