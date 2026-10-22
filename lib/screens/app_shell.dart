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
              content:
                  Text('Accès au tableau de bord restreint aux administrateurs')),
        );
        return;
      }
    }
    setState(() => _currentSection = path);
  }

  /// The destination list is rebuilt from this one function so the
  /// sidebar, the mobile tabs and the body can never disagree about
  /// which sections exist (Jeux follows show_games_tab).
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
          path: AppRoutes.dashboard,
          icon: Icons.analytics_outlined,
          selectedIcon: Icons.analytics,
          label: 'Tableau de bord',
        ),
        const _SectionSpec(
          path: AppRoutes.management,
          icon: Icons.inventory_2_outlined,
          selectedIcon: Icons.inventory_2,
          label: 'Gestion',
        ),
      ];

  Widget _sectionWidget(String path) {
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
                  Expanded(child: _sectionWidget(currentPath)),
                ],
              )
            : Row(
                children: [
                  _buildSidebar(specs, currentPath),
                  Container(width: 1, color: AppColors.surface3),
                  Expanded(child: _sectionWidget(currentPath)),
                ],
              ),
      ),
    );
  }

  // ─── Desktop: sidebar ─────────────────────────────────────────────────────

  Widget _buildSidebar(List<_SectionSpec> specs, String currentPath) {
    return Container(
      width: 104,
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
          Padding(
            padding: const EdgeInsets.all(AppSpacing.space2),
            child: Column(
              children: [
                // ⚙ Paramètres opens FULL-SCREEN (owner's choice) — the
                // sidebar never shows two rails at once.
                InkWell(
                  key: const Key('app-shell-settings'),
                  onTap: () => context.push(AppRoutes.settings),
                  borderRadius: AppRadius.rMd,
                  child: const Padding(
                    padding: EdgeInsets.symmetric(
                        horizontal: AppSpacing.space2,
                        vertical: AppSpacing.space2),
                    child: Row(
                      children: [
                        Icon(Icons.settings_outlined,
                            size: 20, color: AppColors.ink3),
                        SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Paramètres',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: AppColors.ink3,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (_selectedUser != null) ...[
                  const SizedBox(height: AppSpacing.space1),
                  Tooltip(
                    message: "Changer d'utilisateur",
                    child: InkWell(
                      onTap: () => _showUserSelectionFlow(),
                      borderRadius: AppRadius.rMd,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.space2,
                            vertical: AppSpacing.space1),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 13,
                              backgroundColor: AppColors.primaryLight,
                              child: Text(
                                _selectedUser!.name[0].toUpperCase(),
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.primary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                _selectedUser!.name,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: AppColors.ink1,
                                  fontWeight: FontWeight.w600,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const Icon(Icons.swap_horiz_rounded,
                                size: 16, color: AppColors.ink3),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// One destination, dressed like the Settings rail (P65): teal
  /// indicator + teal label when selected, quiet gray otherwise.
  Widget _buildNavItem(_SectionSpec spec, bool selected) {
    return InkWell(
      onTap: () => _selectSection(spec.path),
      borderRadius: AppRadius.rMd,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.primary.withValues(alpha: 0.12)
              : Colors.transparent,
          borderRadius: AppRadius.rMd,
        ),
        child: Column(
          children: [
            Icon(
              selected ? spec.selectedIcon : spec.icon,
              size: 22,
              color: selected ? AppColors.primary : AppColors.ink4,
            ),
            const SizedBox(height: 4),
            Text(
              spec.label,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                color: selected ? AppColors.primary : AppColors.ink4,
              ),
            ),
          ],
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
          if (_selectedUser != null)
            IconButton(
              icon: const Icon(Icons.swap_horiz_rounded,
                  size: 20, color: AppColors.ink3),
              onPressed: () => _showUserSelectionFlow(),
              tooltip: "Changer d'utilisateur",
            ),
        ],
      ),
    );
  }

  Widget _buildMobileTab(_SectionSpec spec, bool selected) {
    return GestureDetector(
      onTap: () => _selectSection(spec.path),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.primary.withValues(alpha: 0.12)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              selected ? spec.selectedIcon : spec.icon,
              size: 16,
              color: selected ? AppColors.primary : AppColors.ink3,
            ),
            const SizedBox(width: 6),
            Text(
              spec.label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                color: selected ? AppColors.primary : AppColors.ink3,
              ),
            ),
          ],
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
