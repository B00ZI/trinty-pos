import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:reorderable_grid_view/reorderable_grid_view.dart';
import '../models/order.dart' as order_model;
import '../models/category.dart';
import '../models/order_item.dart';
import '../models/product.dart';
import '../models/app_user.dart';
import '../models/store_config.dart';
import '../objectbox.g.dart';
import '../service/printer_helper.dart';
import '../service/auth_service.dart';
import '../service/pricing_service.dart';
import '../widgets/product_card.dart';
import '../widgets/category_icons.dart';
import '../widgets/payment_dialog.dart';
import '../widgets/user_selection_dialog.dart';
import '../providers/order_provider.dart';
import '../providers/product_provider.dart';
import '../providers/dashboard_provider.dart';
import '../providers/settings_provider.dart';
import '../router.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_radius.dart';
import '../theme/app_shadows.dart';

class OrderScreen extends ConsumerStatefulWidget {
  final order_model.Order? orderToEdit;
  final String? initialCategory;
  final AppUser? assignedUser;
  // P68: false when embedded in AppShell (the sidebar is the navigation);
  // true (default) for router-pushed instances — Histoire → Modifier.
  final bool showBackButton;
  // P69 polish (owner, 2026-10-22): the shell hands the Commande page a
  // rail toggle — null callback (phones + pushed instances) = no button.
  final bool sidebarCollapsed;
  final VoidCallback? onToggleSidebar;

  const OrderScreen({
    super.key,
    this.orderToEdit,
    this.initialCategory,
    this.assignedUser,
    this.showBackButton = true,
    this.sidebarCollapsed = false,
    this.onToggleSidebar,
  });

  @override
  ConsumerState<OrderScreen> createState() => _OrderScreenState();
}

class _OrderScreenState extends ConsumerState<OrderScreen>
    with SingleTickerProviderStateMixin {
  AppUser? _currentAuthUser;
  // P35: while a confirm/print action runs, both action buttons are dead —
  // a double-tap used to create an empty order and parallel printer links.
  bool _isHandlingAction = false;
  // Batch 15: name filter typed in the Commande search field (applies to
  // the current view — all products or the selected category).
  String _searchQuery = '';

  // P69: the pill row is wheel-scrollable on a PC (touch/mouse drag work
  // natively) — the Listener above needs the position.
  final ScrollController _pillsController = ScrollController();

  // Hide-on-scroll (owner, 2026-10-26): the category card row collapses
  // once the product grid scrolls down a little and slides back at the
  // top — the grid gains the vertical space while browsing.
  final ScrollController _gridScrollController = ScrollController();
  bool _filtersHidden = false;

  // Cart cards expand/collapse on tap (2026-10-25) — tracked by line
  // identity, so inserting/removing lines never opens the wrong card.
  final Set<CartLine> _expandedLines = {};

  // One size drives BOTH the card thumbnail and the right column's
  // min-height, so the pinned total always bottom-aligns with the image
  // (2026-10-26: 96 → 80 — the card read too tall with dead air).
  static const double _thumbSize = 80;

  // The inline order-note row under the filter bar (both modes).
  bool _noteOpen = false;
  final TextEditingController _noteController = TextEditingController();

  late AnimationController _shakeController;
  int? _shakingCartIndex;

  @override
  void initState() {
    super.initState();

    _gridScrollController.addListener(_handleGridScroll);

    _shakeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed) {
          setState(() => _shakingCartIndex = null);
          _shakeController.reset();
        }
      });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (widget.initialCategory != null) {
        ref
            .read(cartProvider.notifier)
            .setCategoryFilter(widget.initialCategory);
      }

      if (widget.orderToEdit != null) {
        ref
            .read(cartProvider.notifier)
            .loadOrderForEditing(widget.orderToEdit!);
      } else if (ref.read(cartProvider.notifier).prepareNewOrder() && mounted) {
        // P23: the cart still held an old order's lines (Modifier → ← →
        // Nouvelle Commande) — they were dropped so they can't be charged
        // twice as a new sale.
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Panier de la commande précédente vidé')),
        );
      }
    });
  }

  @override
  void dispose() {
    _gridScrollController.removeListener(_handleGridScroll);
    _gridScrollController.dispose();
    _shakeController.dispose();
    _pillsController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  /// Hide-on-scroll: the card row collapses once the grid has scrolled
  /// down past a small threshold and returns at the top. The state is
  /// re-derived defensively — with no scrollable grid attached (empty,
  /// loading, error) the row must never stay hidden.
  void _handleGridScroll() {
    if (!_gridScrollController.hasClients) {
      if (_filtersHidden) setState(() => _filtersHidden = false);
      return;
    }
    final pos = _gridScrollController.position;
    final hidden = pos.maxScrollExtent > 0 && pos.pixels > 24;
    if (hidden != _filtersHidden) setState(() => _filtersHidden = hidden);
  }

  /// Un-hide on the next frame — called where the grid disappears or the
  /// result set changes (empty state, a new search), so the filter cards
  /// can always come back without a scroll.
  void _ensureFiltersVisible() {
    if (!_filtersHidden) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _filtersHidden) setState(() => _filtersHidden = false);
    });
  }

  void _addToCart(Product product) {
    ref.read(cartProvider.notifier).addToCart(product);
  }

  @override
  Widget build(BuildContext context) {
    final cartState = ref.watch(cartProvider);
    final isEditing = widget.orderToEdit != null;
    final itemCount = cartState.lines.fold<int>(0, (s, l) => s + l.quantity);

    return Scaffold(
      backgroundColor: AppColors.surface1,
      body: SafeArea(
        child: Column(
          children: [
            // Slim header bar — PUSHED instances only (owner, 2026-10-22):
            // inside the shell the whole bar was dead weight (back arrow
            // gone, Histoire lives in the sidebar, the cart header already
            // counts articles), so embedded mode drops it and the 56px go
            // to the product grid + cart. Edit mode (Histoire → Modifier)
            // keeps it: back arrow + "Modifier N°X" live here.
            if (widget.showBackButton)
              Container(
                height: 56,
                padding:
                    const EdgeInsets.symmetric(horizontal: AppSpacing.space4),
                decoration: const BoxDecoration(
                  color: AppColors.surface0,
                  border: Border(
                      bottom: BorderSide(color: AppColors.surface3, width: 1)),
                ),
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.arrow_back_ios_new_rounded,
                          size: 18),
                      color: AppColors.ink0,
                      onPressed: () => context.pop(),
                    ),
                    const SizedBox(width: AppSpacing.space2),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isEditing
                                ? 'Modifier N°${widget.orderToEdit!.orderNumber}'
                                : 'Nouvelle Commande',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: AppColors.ink0,
                              letterSpacing: -0.3,
                            ),
                          ),
                          if (isEditing)
                            const Text(
                              'Modifiez les articles puis confirmez',
                              style: TextStyle(
                                fontSize: 11,
                                color: AppColors.ink3,
                                fontWeight: FontWeight.w400,
                              ),
                            ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.receipt_long_rounded, size: 20),
                      color: AppColors.ink3,
                      onPressed: () => context.push(AppRoutes.history),
                      tooltip: 'Historique',
                    ),
                    if (itemCount > 0)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: AppColors.primaryLight,
                          borderRadius: AppRadius.rFull,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.shopping_bag_outlined,
                                size: 14, color: AppColors.primary),
                            const SizedBox(width: 4),
                            Text(
                              '$itemCount',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: AppColors.primary,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),

            // Main content
            Expanded(
              child: OrientationBuilder(
                builder: (context, orientation) {
                  final isLandscape = orientation == Orientation.landscape;
                  final isTablet =
                      MediaQuery.of(context).size.shortestSide >= 600;

                  if (isLandscape || isTablet) {
                    return _buildLandscapeLayout(cartState);
                  }
                  return _buildPortraitLayout(cartState);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLandscapeLayout(CartState cartState) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final cartWidth = constraints.maxWidth < 500
            ? (constraints.maxWidth * 0.45).clamp(200.0, 340.0)
            : 340.0;
        // Batch 15 (owner): the cart moved from the left edge to the
        // right — pick products first, the summary waits at the end
        // like a checkout counter.
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: _buildProductArea(cartState)),
            Container(width: 1, color: AppColors.surface3),
            SizedBox(
              width: cartWidth,
              child: _buildCartPanel(cartState, isDrawer: false),
            ),
          ],
        );
      },
    );
  }

  Widget _buildPortraitLayout(CartState cartState) {
    final lines = cartState.lines;
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxCartHeight =
            (constraints.maxHeight * 0.45).clamp(120.0, 320.0);
        // 84px when empty: handle (18) + header (60) + a little air —
        // the old 72px clipped the header by 6px on phones.
        final cartHeight = lines.isEmpty ? 84.0 : maxCartHeight;
        return Column(
          children: [
            Expanded(
              child: _buildProductArea(cartState),
            ),
            AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOut,
              height: cartHeight,
              // Phone: still a bottom sheet (no width for a right rail).
              child: _buildCartPanel(cartState, isDrawer: true),
            ),
          ],
        );
      },
    );
  }

  Widget _buildProductArea(CartState cartState) {
    // Suppléments view (2026-10-25): same place as products — header rows
    // stay put, only row 2, the canvas, the cards and the footer change.
    final extrasLine = cartState.activeParentForExtras;
    if (extrasLine != null) return _buildExtrasArea(extrasLine);

    // Batch 15 (owner, 2026-10-22): the category drill-down is gone —
    // pills filter at the top, the product grid is always below.
    return Column(
      children: [
        _buildFilterBar(),
        Expanded(
            child: _buildProductGrid(categoryFilter: cartState.categoryFilter)),
      ],
    );
  }

  /// The product area, Suppléments flavour: rail toggle + search exactly
  /// where products have them, the pill row becomes a bold title so nobody
  /// mistakes this for the product grid, a slightly tinted canvas with
  /// smaller cards, and a sticky Terminer — always visible, even scrolled —
  /// that takes you back to products.
  Widget _buildExtrasArea(CartLine line) {
    return Column(
      children: [
        _buildFilterBar(extrasFor: line),
        Expanded(
          child: Container(
            key: const Key('extras-canvas'),
            // Soft mint tint — "you're somewhere else" without shouting.
            color: AppColors.primaryLight.withValues(alpha: 0.45),
            child: _buildExtrasGrid(line),
          ),
        ),
        _buildExtrasFooter(),
      ],
    );
  }

  /// P69 polish (owner, 2026-10-23): no more bar chrome — the block is
  /// transparent so it melts into the page. Two rows:
  /// 1. [rail toggle (shell only)] + the search field filling the rest;
  /// 2. the category pills — bigger, each showing its item count.
  /// In the Suppléments view row 2 becomes the title instead (same rail
  /// toggle + search, so the header never jumps between modes).
  Widget _buildFilterBar({CartLine? extrasFor}) {
    final categories = (ref.watch(categoriesStreamProvider).valueOrNull ??
            const <Category>[])
        .toList()
      ..sort((a, b) => a.displayOrder.compareTo(b.displayOrder));
    final selected = ref.watch(cartProvider.select((s) => s.categoryFilter));
    // Item counts straight from the same stream the grid renders — the
    // pills can never promise more than the grid can show. (Products
    // without a category belong to "Tous" only, exactly like the grid.)
    final products =
        ref.watch(productsStreamProvider).valueOrNull ?? const <Product>[];
    final counts = <String, int>{};
    for (final p in products) {
      final cat = p.category;
      if (cat != null) counts[cat] = (counts[cat] ?? 0) + 1;
    }
    final totalCount = products.length;

    return Padding(
      key: const Key('commande-filter-bar'),
      padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.space4, vertical: AppSpacing.space2),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Row 1 — rail toggle + search.
          Row(
            children: [
              if (widget.onToggleSidebar != null) ...[
                IconButton(
                  key: const Key('commande-rail-toggle'),
                  tooltip: widget.sidebarCollapsed
                      ? 'Afficher la navigation'
                      : 'Masquer la navigation',
                  icon: Icon(
                    widget.sidebarCollapsed ? Icons.menu : Icons.menu_open,
                    size: 20,
                    color: AppColors.ink3,
                  ),
                  onPressed: widget.onToggleSidebar,
                  visualDensity: VisualDensity.compact,
                ),
                const SizedBox(width: AppSpacing.space2),
              ],
              Expanded(child: _buildSearchField(extras: extrasFor != null)),
            ],
          ),
          const SizedBox(height: AppSpacing.space3),
          // Row 2 — [category filter cards | Suppléments title] with the
          // order-note button pinned at the far right of BOTH modes
          // (owner, 2026-10-25). The cards are horizontally scrollable:
          // Flutter's stock scroll behavior deliberately leaves mice out
          // of dragDevices (so a mouse drag can't fight text selection) —
          // this row opts in via _PillDragBehavior so a PC mouse drag
          // pans the row exactly like touch (P69). The Listener still
          // translates a wheel's vertical delta into horizontal travel
          // (Flutter ignores plain wheel scroll on a horizontal axis).
          //
          // Hide-on-scroll (owner, 2026-10-26): scrolling the grid down
          // collapses this row with a smooth AnimatedSize — the grid
          // moves up into the freed space — and scrolling back to the
          // top brings it back. Never hides in the Suppléments view or
          // while the note field is open.
          AnimatedSize(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: (extrasFor == null && _filtersHidden && !_noteOpen)
                ? const SizedBox(width: double.infinity)
                : Row(
                    children: [
                      Expanded(
                        child: extrasFor == null
                            ? ScrollConfiguration(
                                behavior: _PillDragBehavior(),
                                child: Listener(
                                  onPointerSignal: (event) {
                                    if (event is! PointerScrollEvent) return;
                                    final position = _pillsController.position;
                                    if (!position.hasPixels) return;
                                    position.jumpTo(
                                      (position.pixels + event.scrollDelta.dy)
                                          .clamp(
                                        position.minScrollExtent,
                                        position.maxScrollExtent,
                                      ),
                                    );
                                  },
                                  child: SingleChildScrollView(
                                    controller: _pillsController,
                                    scrollDirection: Axis.horizontal,
                                    child: Row(
                                      children: [
                                        _buildFilterCard(
                                          label: 'Tous',
                                          count: totalCount,
                                          selected: selected == null,
                                          imageUrl: '',
                                          icon: Icons.apps_rounded,
                                          onTap: () => ref
                                              .read(cartProvider.notifier)
                                              .setCategoryFilter(null),
                                        ),
                                        for (final cat in categories)
                                          _buildFilterCard(
                                            label: cat.name,
                                            count: counts[cat.name] ?? 0,
                                            selected: selected == cat.name,
                                            imageUrl: cat.imageUrl ?? '',
                                            icon: categoryIconForKey(
                                                cat.iconName),
                                            onTap: () => ref
                                                .read(cartProvider.notifier)
                                                .setCategoryFilter(cat.name),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                              )
                            : _buildExtrasTitle(extrasFor),
                      ),
                      const SizedBox(width: AppSpacing.space2),
                      _buildNoteButton(),
                    ],
                  ),
          ),
          if (_noteOpen) ...[
            const SizedBox(height: AppSpacing.space2),
            _buildNoteField(),
          ],
        ],
      ),
    );
  }

  /// Row 2 replacement in the Suppléments view: a clear "you're not in
  /// products" heading, with the target line named next to it.
  Widget _buildExtrasTitle(CartLine line) {
    final name = line.product?.name;
    return Padding(
      key: const Key('extras-title-row'),
      padding: const EdgeInsets.only(top: AppSpacing.space1),
      child: Row(
        children: [
          const Text(
            'Suppléments',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: AppColors.ink0,
              letterSpacing: -0.3,
            ),
          ),
          if (name != null) ...[
            const SizedBox(width: AppSpacing.space2),
            Expanded(
              child: Text(
                '· $name',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: AppColors.ink3,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// One filter CARD (owner, 2026-10-26 — same design as the Gestion
  /// filters): a 48px category photo, the name and the live item count,
  /// big enough that the image is actually recognizable. Quiet white;
  /// active = teal tint + 2px teal border. The InkWell root keeps
  /// hoverColor off (no grey smear) and matches the card radius — the
  /// test finders anchor on it too.
  Widget _buildFilterCard({
    required String label,
    required int count,
    required bool selected,
    required String imageUrl,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    // The 8px gap between cards lives OUTSIDE the InkWell (same lesson
    // as the old pills): with the margin inside, the ink hover highlight
    // covered the whole InkWell and only the uncovered margin strip
    // showed past the card.
    return Padding(
      padding: const EdgeInsets.only(right: AppSpacing.space2),
      child: InkWell(
        onTap: onTap,
        hoverColor: Colors.transparent,
        borderRadius: AppRadius.rMd,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: 150,
          padding: const EdgeInsets.all(AppSpacing.space2),
          decoration: BoxDecoration(
            color: selected ? AppColors.primaryLight : AppColors.surface0,
            borderRadius: AppRadius.rMd,
            border: Border.all(
              color: selected ? AppColors.primary : AppColors.surface3,
              width: selected ? 2 : 1,
            ),
            boxShadow: AppShadows.sm,
          ),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: AppRadius.rSm,
                child: SizedBox(
                  width: 48,
                  height: 48,
                  child: imageUrl.isNotEmpty
                      ? Image.file(File(imageUrl),
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) =>
                              _filterIconFallback(icon, selected))
                      : _filterIconFallback(icon, selected),
                ),
              ),
              const SizedBox(width: AppSpacing.space2),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: selected ? AppColors.primary : AppColors.ink0,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      '$count produit${count > 1 ? 's' : ''}',
                      style: const TextStyle(
                          fontSize: 11, color: AppColors.ink3),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// The card's square thumbnail fallback: the category's own glyph
  /// (P69) on a soft tile — never a red error box in the cashier's face.
  Widget _filterIconFallback(IconData icon, bool selected) {
    return ColoredBox(
      color: selected
          ? AppColors.primary.withValues(alpha: 0.15)
          : AppColors.surface2,
      child: Icon(icon,
          size: 24, color: selected ? AppColors.primary : AppColors.ink3),
    );
  }

  /// The order-note button pinned at the right end of row 2 (both modes,
  /// owner, 2026-10-25). Outline while there's no note, teal-filled once
  /// one is written. Tapping it toggles the inline input below the row —
  /// a normal field, no popup.
  Widget _buildNoteButton() {
    final hasNote =
        ref.watch(cartProvider.select((s) => s.comment.trim().isNotEmpty));
    return GestureDetector(
      key: const Key('order-note-button'),
      onTap: () {
        if (!_noteOpen) _noteController.text = ref.read(cartProvider).comment;
        setState(() => _noteOpen = !_noteOpen);
      },
      child: Container(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.space3),
        decoration: BoxDecoration(
          color: hasNote ? AppColors.primaryLight : AppColors.surface0,
          borderRadius: AppRadius.rMd,
          border: Border.all(
            color: hasNote ? AppColors.primary : AppColors.surface3,
            width: hasNote ? 2 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.edit_note_rounded,
              size: 18,
              color: hasNote ? AppColors.primary : AppColors.ink3,
            ),
            const SizedBox(width: AppSpacing.space1),
            Text(
              'Note',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: hasNote ? AppColors.primary : AppColors.ink3,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The inline note input under row 2. Every keystroke lands in the cart
  /// comment — the receipt already prints it and P13 already clears it at
  /// the right moment, so no extra plumbing.
  Widget _buildNoteField() {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface0,
        borderRadius: AppRadius.rMd,
        border: Border.all(color: AppColors.surface3),
      ),
      child: TextField(
        key: const Key('order-note-field'),
        controller: _noteController,
        autofocus: true,
        minLines: 1,
        maxLines: 2,
        style: const TextStyle(fontSize: 13, color: AppColors.ink0),
        onChanged: (value) => ref.read(cartProvider.notifier).setComment(value),
        decoration: InputDecoration(
          isDense: true,
          hintText: 'Note pour la commande… (imprimée sur le ticket)',
          hintStyle: const TextStyle(fontSize: 13, color: AppColors.ink4),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(
              vertical: AppSpacing.space3, horizontal: AppSpacing.space3),
          suffixIcon: IconButton(
            key: const Key('order-note-clear'),
            tooltip: 'Effacer la note',
            icon: const Icon(Icons.close_rounded,
                size: 16, color: AppColors.ink3),
            onPressed: () {
              _noteController.clear();
              ref.read(cartProvider.notifier).setComment('');
              setState(() => _noteOpen = false);
            },
          ),
        ),
      ),
    );
  }

  /// Fills whatever width the row offers (the rail toggle sits before it).
  /// One field, two scopes: products while the grid shows products,
  /// extras-only while the Suppléments view is open — the hint says which.
  Widget _buildSearchField({required bool extras}) {
    return TextField(
      key: const Key('order-search-field'),
      onChanged: (value) {
        setState(() => _searchQuery = value);
        // A new result set → the cards may come back (they may be the
        // only way to pick a category after searching).
        _ensureFiltersVisible();
      },
      style: const TextStyle(fontSize: 13, color: AppColors.ink0),
      decoration: InputDecoration(
        isDense: true,
        hintText: extras ? 'Rechercher un supplément…' : 'Rechercher un produit…',
        hintStyle: const TextStyle(fontSize: 13, color: AppColors.ink4),
        prefixIcon:
            const Icon(Icons.search_rounded, size: 18, color: AppColors.ink4),
        suffixIcon: _searchQuery.isEmpty
            ? null
            : IconButton(
                icon: const Icon(Icons.close_rounded,
                    size: 16, color: AppColors.ink3),
                tooltip: 'Effacer',
                onPressed: () => setState(() => _searchQuery = ''),
              ),
        filled: true,
        fillColor: AppColors.surface2,
        contentPadding:
            const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
        border: OutlineInputBorder(
          borderRadius: AppRadius.rMd,
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: AppRadius.rMd,
          borderSide: const BorderSide(color: AppColors.primary),
        ),
      ),
    );
  }

  Widget _buildProductGrid({String? categoryFilter}) {
    final productsAsync = ref.watch(productsStreamProvider);
    final query = _searchQuery.trim().toLowerCase();
    // Products already in the cart get the teal "picked" border.
    final inCartIds = ref
        .watch(cartProvider)
        .lines
        .map((l) => l.product?.id)
        .whereType<int>()
        .toSet();

    return productsAsync.when(
      loading: () => const Center(
        child: CircularProgressIndicator(color: AppColors.primary),
      ),
      error: (err, _) => _buildErrorState('$err'),
      data: (allProducts) {
        var products = allProducts
            .where(
                (p) => categoryFilter == null || p.category == categoryFilter)
            .toList();

        // Batch 15: name filter from the search field.
        if (query.isNotEmpty) {
          products = products
              .where((p) => p.name.toLowerCase().contains(query))
              .toList();
        }

        if (categoryFilter == null) {
          // "Tous" view: group by category order, then the order inside
          // each category (displayOrder alone collides across categories).
          final categories =
              ref.watch(categoriesStreamProvider).valueOrNull ?? const [];
          final catOrder = <String, int>{
            for (var i = 0; i < categories.length; i++) categories[i].name: i,
          };
          products.sort((a, b) {
            final ca = catOrder[a.category] ?? 9999;
            final cb = catOrder[b.category] ?? 9999;
            if (ca != cb) return ca.compareTo(cb);
            return a.displayOrder.compareTo(b.displayOrder);
          });
        } else {
          products.sort((a, b) => a.displayOrder.compareTo(b.displayOrder));
        }

        if (products.isEmpty) {
          // No grid to scroll → the hidden row must come back.
          _ensureFiltersVisible();
          return _buildEmptyState(
            icon: Icons.inventory_2_outlined,
            message: query.isNotEmpty
                ? 'Aucun produit trouvé pour « $_searchQuery »'
                : categoryFilter == null
                    ? 'Aucun produit.\nAjoutez-en dans Gestion.'
                    : 'Aucun produit dans cette catégorie',
          );
        }

        // Drag-to-reorder stays a single-category action: displayOrder is
        // per-category, so reordering the "Tous" (or a searched) view
        // would write nonsense across categories. The Suppléments view
        // has its own grid (see _buildExtrasGrid) and doesn't reorder.
        final canReorder = categoryFilter != null && query.isEmpty;

        return LayoutBuilder(
          builder: (context, constraints) {
            int crossAxisCount = (constraints.maxWidth / 140).floor();
            if (crossAxisCount < 1) crossAxisCount = 1;

            final gridDelegate = SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: crossAxisCount,
              childAspectRatio: 0.65,
              crossAxisSpacing: AppSpacing.space4,
              mainAxisSpacing: AppSpacing.space4,
            );
            const gridPadding = EdgeInsets.all(AppSpacing.space4);

            if (!canReorder) {
              return GridView.builder(
                padding: gridPadding,
                controller: _gridScrollController,
                itemCount: products.length,
                gridDelegate: gridDelegate,
                itemBuilder: (context, index) {
                  final product = products[index];
                  return ProductCard(
                    key: ValueKey(product.id),
                    title: product.name,
                    price: product.price,
                    imageUrl: product.imageUrl ?? '',
                    selected: inCartIds.contains(product.id),
                    onAdd: () => _addToCart(product),
                  );
                },
              );
            }

            return ReorderableGridView.builder(
              padding: gridPadding,
              controller: _gridScrollController,
              itemCount: products.length,
              gridDelegate: gridDelegate,
              onReorder: (oldIndex, newIndex) {
                final p = products.removeAt(oldIndex);
                products.insert(newIndex, p);
                for (int i = 0; i < products.length; i++) {
                  products[i].displayOrder = i;
                }
                ref.read(productRepositoryProvider).putMany(products);
              },
              itemBuilder: (context, index) {
                final product = products[index];
                return ProductCard(
                  key: ValueKey(product.id),
                  title: product.name,
                  price: product.price,
                  imageUrl: product.imageUrl ?? '',
                  selected: inCartIds.contains(product.id),
                  onAdd: () => _addToCart(product),
                );
              },
            );
          },
        );
      },
    );
  }

  /// The Suppléments grid: only `Extra` products, filtered by the SAME
  /// search field (which searches extras while this view is open). Same
  /// 140px columns as the product grid (owner, 2026-10-25: "cards were
  /// too small"), slightly squarer since extra names are short. Selected
  /// extras — those already on [line] — carry the teal border + `×N`
  /// badge. No drag-reorder here: this view builds a line, it doesn't
  /// manage the catalogue.
  Widget _buildExtrasGrid(CartLine line) {
    final productsAsync = ref.watch(productsStreamProvider);
    final query = _searchQuery.trim().toLowerCase();

    return productsAsync.when(
      loading: () => const Center(
        child: CircularProgressIndicator(color: AppColors.primary),
      ),
      error: (err, _) => _buildErrorState('$err'),
      data: (allProducts) {
        final extras = allProducts
            .where((p) => p.category == 'Extra')
            .where((p) => query.isEmpty || p.name.toLowerCase().contains(query))
            .toList()
          ..sort((a, b) => a.displayOrder.compareTo(b.displayOrder));

        // Selection = "already on THIS line".
        final selectedQty = <int, int>{
          for (final e in line.orderItem.resolveExtras())
            e.productId: e.quantity,
        };

        if (extras.isEmpty) {
          return _buildEmptyState(
            icon: Icons.tune_rounded,
            message: query.isNotEmpty
                ? 'Aucun supplément trouvé pour « $_searchQuery »'
                : 'Aucun supplément disponible.\nAjoutez-en dans Gestion.',
          );
        }

        return LayoutBuilder(
          builder: (context, constraints) {
            // Same width as the product cards (140), squarer box — extras
            // are short-named (owner, 2026-10-25: the 110×0.9 cards read
            // as too small).
            int crossAxisCount = (constraints.maxWidth / 140).floor();
            if (crossAxisCount < 1) crossAxisCount = 1;
            return GridView.builder(
              padding: const EdgeInsets.all(AppSpacing.space4),
              itemCount: extras.length,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: crossAxisCount,
                childAspectRatio: 0.75,
                crossAxisSpacing: AppSpacing.space4,
                mainAxisSpacing: AppSpacing.space4,
              ),
              itemBuilder: (context, index) {
                final product = extras[index];
                return ProductCard(
                  key: ValueKey(product.id),
                  title: product.name,
                  price: product.price,
                  imageUrl: product.imageUrl ?? '',
                  compact: true,
                  selected: selectedQty.containsKey(product.id),
                  badgeCount: selectedQty[product.id] ?? 0,
                  onAdd: () => ref
                      .read(cartProvider.notifier)
                      .addExtraToLine(line, product),
                );
              },
            );
          },
        );
      },
    );
  }

  /// Sticky Terminer — sits OUTSIDE the scroll view, so it stays reachable
  /// even after scrolling to the last row of extras. The only exit back
  /// to products (swiping a line away also closes the view if it was the
  /// target line — handled in the provider).
  Widget _buildExtrasFooter() {
    return Container(
      key: const Key('extras-footer'),
      padding: const EdgeInsets.fromLTRB(AppSpacing.space4, AppSpacing.space3,
          AppSpacing.space4, AppSpacing.space3),
      decoration: const BoxDecoration(
        color: AppColors.surface0,
        border: Border(top: BorderSide(color: AppColors.surface3)),
      ),
      child: SizedBox(
        width: double.infinity,
        height: 48,
        child: ElevatedButton.icon(
          onPressed: _closeExtras,
          icon: const Icon(Icons.check_rounded, size: 18),
          label: const Text('Terminer'),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: AppColors.surface0,
            elevation: 0,
            shape: RoundedRectangleBorder(borderRadius: AppRadius.rMd),
            textStyle:
                const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
        ),
      ),
    );
  }

  Widget _buildCartPanel(CartState cartState, {required bool isDrawer}) {
    final config = ref.watch(storeConfigProvider);
    final printerConfigs =
        ref.watch(printerConfigStreamProvider).valueOrNull ?? [];
    final singleTicketMode = printerConfigs.isNotEmpty
        ? printerConfigs.first.singleTicketMode
        : false;
    final lines = cartState.lines;
    final grandTotal = cartState.grandTotal(config);

    // Batch 15 (owner): white panel, gray small cards, teal accents —
    // the old dark-teal wall is gone. Rounded top + handle only when it
    // really is a bottom drawer (phone); the side panel is flat.
    return Container(
      key: const Key('cart-panel'),
      decoration: BoxDecoration(
        color: AppColors.surface0,
        borderRadius: isDrawer
            ? const BorderRadius.vertical(top: Radius.circular(20))
            : null,
        border: isDrawer
            ? null
            : const Border(left: BorderSide(color: AppColors.surface3)),
      ),
      child: Column(
        children: [
          // Handle bar (drawer only)
          if (isDrawer)
            Center(
              child: Container(
                margin: const EdgeInsets.only(top: 10, bottom: 4),
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.surface3,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),

          // Cart Header
          Padding(
            padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.space4, vertical: AppSpacing.space3),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.surface2,
                    borderRadius: AppRadius.rMd,
                  ),
                  child: const Icon(Icons.receipt_long_rounded,
                      size: 20, color: AppColors.primary),
                ),
                const SizedBox(width: AppSpacing.space3),
                Flexible(
                  child: Text(
                    lines.isEmpty
                        ? 'Panier vide'
                        : '${lines.length} article${lines.length > 1 ? 's' : ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.ink0,
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                ),
                const Spacer(),
                if (lines.isNotEmpty)
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          '${grandTotal.toStringAsFixed(2)} DH',
                          style: const TextStyle(
                            color: AppColors.ink0,
                            fontWeight: FontWeight.w800,
                            fontSize: 20,
                            letterSpacing: -0.3,
                          ),
                        ),
                        const Text(
                          'Total',
                          style: TextStyle(
                            color: AppColors.ink3,
                            fontSize: 10,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),

          if (lines.isNotEmpty) ...[
            const Divider(
              height: 1,
              color: AppColors.surface3,
            ),

            // Items list
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.space3, vertical: AppSpacing.space2),
                itemCount: lines.length,
                itemBuilder: (context, index) {
                  return _buildCartItem(lines[index], index, config);
                },
              ),
            ),

            // Action buttons
            _buildCartActions(singleTicketMode),
          ] else if (!isDrawer)
            // Phone drawer: no room for the big empty block — the
            // header's "Panier vide" already says it all there.
            const Expanded(
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.shopping_cart_outlined,
                      size: 32,
                      color: AppColors.ink5,
                    ),
                    SizedBox(height: AppSpacing.space2),
                    Text(
                      'Ajoutez des articles',
                      style: TextStyle(
                        color: AppColors.ink3,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// One cart card (owner redesign, 2026-10-25, slimmed 2026-10-26): an
  /// 80×80 thumbnail with the [−][Qty][+] overlay, title + ⚙ Suppléments
  /// button, a collapsed extras summary / expanded itemized list (150ms
  /// height animation) and the total pinned bottom-right in BOTH states.
  /// Tap anywhere else on the card to expand/collapse — the overlay, the
  /// ⚙ button and the ✕ rows carry their own detectors, so they never
  /// toggle the card (the gesture arena picks the innermost one).
  Widget _buildCartItem(CartLine line, int index, StoreConfig? config) {
    final expanded = _expandedLines.contains(line);
    final extras = line.orderItem.resolveExtras();

    return Dismissible(
      key: Key('cart_${line.product?.id}_$index'),
      direction: DismissDirection.horizontal,
      onDismissed: (_) => ref.read(cartProvider.notifier).removeLineAt(index),
      background: Container(
        margin: const EdgeInsets.symmetric(vertical: AppSpacing.space1),
        decoration: BoxDecoration(
          color: AppColors.dangerLight,
          borderRadius: AppRadius.rMd,
        ),
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.only(left: AppSpacing.space4),
        child: const Icon(Icons.delete_outline_rounded,
            color: AppColors.danger, size: 18),
      ),
      secondaryBackground: Container(
        margin: const EdgeInsets.symmetric(vertical: AppSpacing.space1),
        decoration: BoxDecoration(
          color: AppColors.dangerLight,
          borderRadius: AppRadius.rMd,
        ),
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: AppSpacing.space4),
        child: const Icon(Icons.delete_outline_rounded,
            color: AppColors.danger, size: 18),
      ),
      child: AnimatedBuilder(
        animation: _shakeController,
        builder: (context, child) {
          double offset = 0;
          if (_shakingCartIndex == index) {
            offset = math.sin(_shakeController.value * math.pi * 6) * 8;
          }
          return Transform.translate(
            offset: Offset(offset, 0),
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: () => setState(() {
                if (!_expandedLines.remove(line)) _expandedLines.add(line);
              }),
              child: Container(
                key: const Key('cart-card'),
                margin: const EdgeInsets.symmetric(vertical: AppSpacing.space1),
                padding: const EdgeInsets.all(AppSpacing.space3),
                decoration: BoxDecoration(
                  color: AppColors.surface0,
                  borderRadius: AppRadius.rMd,
                  // Hairline card on the white panel — teal while open.
                  border: Border.all(
                    color: expanded ? AppColors.primary : AppColors.surface3,
                    width: expanded ? 2 : 1,
                  ),
                  boxShadow: AppShadows.sm,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildThumbQty(index, line),
                        const SizedBox(width: AppSpacing.space3),
                        Expanded(
                          // Min height = the image (_thumbSize) so the
                          // total can bottom-align with the image's
                          // bottom edge — the card's 12px padding then
                          // reads the SAME on top, left and bottom
                          // (owner, 2026-10-25: the full-width total row
                          // used to leave a big dead gap under the image).
                          child: ConstrainedBox(
                            constraints:
                                const BoxConstraints(minHeight: _thumbSize),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment:
                                  MainAxisAlignment.spaceBetween,
                              children: [
                                // Top group: title + summary/details hug,
                                // whatever the state.
                                Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            line.product?.name ??
                                                'Produit Inconnu',
                                            style: const TextStyle(
                                              color: AppColors.ink0,
                                              fontWeight: FontWeight.w700,
                                              fontSize: 14,
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        const SizedBox(
                                            width: AppSpacing.space2),
                                        _buildExtrasChip(line),
                                      ],
                                    ),
                                    // Collapsed: one truncated extras
                                    // summary line.
                                    if (!expanded && extras.isNotEmpty) ...[
                                      const SizedBox(height: 2),
                                      Text(
                                        extras.map((e) => e.name).join(', '),
                                        style: const TextStyle(
                                          fontSize: 11,
                                          color: AppColors.ink3,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                    // Expanded ⇄ collapsed: 150ms height.
                                    AnimatedSize(
                                      duration:
                                          const Duration(milliseconds: 150),
                                      curve: Curves.easeOut,
                                      alignment: Alignment.topCenter,
                                      child: expanded
                                          ? _buildExpandedDetails(line)
                                          : const SizedBox(
                                              width: double.infinity),
                                    ),
                                  ],
                                ),
                                // Pinned total — bottom-right in BOTH
                                // states, flush with the image's bottom.
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.end,
                                  children: [
                                    Text(
                                      '${line.total(config).toStringAsFixed(2)} DH',
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.primary,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  /// The _thumbSize (80×80) thumbnail with the semi-transparent qty bar
  /// over its bottom: [−][Qty][+], three 26/28/26 zones (the bar is
  /// 44 tall). The bar's own detector absorbs the taps — quantity
  /// changes never expand/collapse the card.
  Widget _buildThumbQty(int index, CartLine line) {
    final url = line.product?.imageUrl ?? '';
    return SizedBox(
      width: _thumbSize,
      height: _thumbSize,
      child: ClipRRect(
        borderRadius: AppRadius.rMd,
        child: Stack(
          fit: StackFit.expand,
          children: [
            url.isNotEmpty
                ? Image.file(
                    File(url),
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => _thumbFallback(),
                  )
                : _thumbFallback(),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 44,
              child: DecoratedBox(
                // A fade instead of a hard black strip: the photo shows
                // through the top while the counter sits on the dark
                // part — the component blends into the image (2026-10-25).
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withValues(alpha: 0.0),
                      Colors.black.withValues(alpha: 0.55),
                      Colors.black.withValues(alpha: 0.8),
                    ],
                  ),
                ),
                child: Row(
                  children: [
                    _buildOverlayBtn(
                      icon: Icons.remove_rounded,
                      onTap: () =>
                          ref.read(cartProvider.notifier).removeItem(index),
                    ),
                    Expanded(
                      child: Center(
                        child: Text(
                          line.quantity.toString(),
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                            shadows: [
                              Shadow(color: Colors.black54, blurRadius: 3),
                            ],
                          ),
                        ),
                      ),
                    ),
                    _buildOverlayBtn(
                      icon: Icons.add_rounded,
                      onTap: () =>
                          ref.read(cartProvider.notifier).incrementItem(index),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _thumbFallback() {
    return Container(
      color: AppColors.surface2,
      alignment: Alignment.center,
      child: const Icon(Icons.inventory_2_outlined,
          size: 30, color: AppColors.ink4),
    );
  }

  /// One 26×44 touch zone of the thumbnail's qty bar (80px thumb →
  /// 26 + 28 (qty) + 26).
  Widget _buildOverlayBtn(
      {required IconData icon, required VoidCallback onTap}) {
    return SizedBox(
      width: 26,
      height: 44,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Icon(icon, size: 16, color: Colors.white),
      ),
    );
  }

  /// The expanded body: itemized extras, each with a 32×32 ✕ that removes
  /// one count WITHOUT collapsing the card — or a muted hint when empty.
  Widget _buildExpandedDetails(CartLine line) {
    final extras = line.orderItem.resolveExtras();
    if (extras.isEmpty) {
      return const Padding(
        padding: EdgeInsets.only(top: AppSpacing.space2),
        child: Text(
          'Aucun supplément — ajoutez-en via ⚙',
          style: TextStyle(fontSize: 11, color: AppColors.ink4),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.space2),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final entry in extras) _buildExtraRow(line, entry),
        ],
      ),
    );
  }

  /// One itemized extra row: name … +price … [✕ 32×32].
  /// (2026-10-26: 40 → 32 — the rows read too airy when expanded.)
  Widget _buildExtraRow(CartLine line, ExtraEntry entry) {
    final qty =
        entry.quantity * (line.orderItem.isPerUnitExtras ? line.quantity : 1);
    final linked = line.orderItem.extras
        .cast<Product?>()
        .firstWhere((e) => e!.id == entry.productId, orElse: () => null);
    return Row(
      children: [
        Expanded(
          child: Text(
            '${entry.name}${qty > 1 ? " ×$qty" : ""}',
            style: const TextStyle(fontSize: 12, color: AppColors.ink2),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: AppSpacing.space2),
        Text(
          '+${(entry.price * qty).toStringAsFixed(2)} DH',
          style: const TextStyle(fontSize: 11, color: AppColors.ink3),
        ),
        SizedBox(
          width: 32,
          height: 32,
          child: IconButton(
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.expand(),
            tooltip: 'Retirer',
            icon: const Icon(Icons.close_rounded,
                size: 15, color: AppColors.ink4),
            onPressed: linked == null
                ? null
                : () => ref
                    .read(cartProvider.notifier)
                    .decrementExtra(line, linked),
          ),
        ),
      ],
    );
  }

  /// Switch the product area to the Suppléments view for [line] — the ⚙
  /// button on the card lands here (2026-10-25: a tap on the card body
  /// now expands/collapses it instead). The search query is cleared on
  /// the way in so an extras query never filters products.
  void _openExtras(CartLine line) {
    ref.read(cartProvider.notifier).enterExtrasMode(line);
    setState(() => _searchQuery = '');
  }

  /// The sticky Terminer button: back to products, previous pill intact.
  void _closeExtras() {
    ref.read(cartProvider.notifier).exitExtrasMode();
    setState(() => _searchQuery = '');
  }

  /// The ⚙ Suppléments button (top-right of a cart card): opens the
  /// in-place extras view WITHOUT toggling the card. Icon-only so the
  /// title keeps its width (tooltip carries the name), with the count
  /// badge when the line has extras — same key as the old chip.
  Widget _buildExtrasChip(CartLine line) {
    final extraCount = line.orderItem.resolveExtras().fold<int>(
          0,
          (sum, e) => sum + e.quantity,
        );
    final hasExtras = extraCount > 0;
    return GestureDetector(
      key: const Key('cart-extras-chip'),
      behavior: HitTestBehavior.opaque,
      onTap: () => _openExtras(line),
      child: Tooltip(
        message: 'Suppléments',
        child: Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: hasExtras ? AppColors.primaryLight : AppColors.surface0,
            borderRadius: AppRadius.rMd,
            border: Border.all(
              color: hasExtras ? AppColors.primary : AppColors.surface3,
              width: hasExtras ? 1.5 : 1,
            ),
          ),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Center(
                child: Icon(
                  Icons.tune_rounded,
                  size: 16,
                  color: hasExtras ? AppColors.primary : AppColors.ink3,
                ),
              ),
              if (hasExtras)
                Positioned(
                  top: -6,
                  right: -6,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 5, vertical: 1),
                    decoration: BoxDecoration(
                      // Teal, not green — the badge sits on the mint
                      // button; keep the count in the accent family
                      // (owner, 2026-10-26).
                      color: AppColors.primary,
                      borderRadius: AppRadius.rFull,
                      border:
                          Border.all(color: AppColors.surface0, width: 1.5),
                    ),
                    child: Text(
                      '$extraCount',
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCartActions(bool singleTicketMode) {
    return Container(
      padding: const EdgeInsets.fromLTRB(AppSpacing.space3, AppSpacing.space2,
          AppSpacing.space3, AppSpacing.space4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton(
              onPressed: _isHandlingAction
                  ? null
                  : () => _handleCartAction('save-print'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: AppColors.surface0,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.check_circle_outline_rounded, size: 18),
                  const SizedBox(width: AppSpacing.space2),
                  Flexible(
                    child: Text(
                      widget.orderToEdit != null
                          ? 'Mettre à jour'
                          : 'Confirmer la Commande',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (!singleTicketMode) ...[
            const SizedBox(height: AppSpacing.space2),
            SizedBox(
              width: double.infinity,
              height: 44,
              child: OutlinedButton(
                onPressed: _isHandlingAction
                    ? null
                    : () => _handleCartAction('single-print'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.ink2,
                  side: const BorderSide(color: AppColors.surface4),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadius.lg),
                  ),
                ),
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.print_outlined, size: 15),
                    SizedBox(width: AppSpacing.space2),
                    Flexible(
                      child: Text(
                        'Ticket Simple',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildEmptyState({required IconData icon, required String message}) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 48, color: AppColors.ink4),
          const SizedBox(height: AppSpacing.space3),
          Text(
            message,
            style: const TextStyle(
              color: AppColors.ink3,
              fontSize: 14,
              height: 1.5,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildErrorState(String message) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.error_outline_rounded,
              size: 40, color: AppColors.danger),
          const SizedBox(height: AppSpacing.space3),
          Text(
            'Erreur : $message',
            style: const TextStyle(
              color: AppColors.danger,
              fontSize: 13,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Future<void> _handleCartAction(String actionType) async {
    // P35: ignore double-taps while an action is already running — a second
    // tap used to spawn a second dialog/order/printer connection.
    if (_isHandlingAction) return;
    setState(() => _isHandlingAction = true);
    try {
      await _handleCartActionInner(actionType);
    } finally {
      if (mounted) setState(() => _isHandlingAction = false);
    }
  }

  Future<void> _handleCartActionInner(String actionType) async {
    final cartState = ref.read(cartProvider);
    final config = ref.read(storeConfigProvider);

    final authMode = await AuthService.getAuthMode();
    if (!mounted) return; // P43: the screen may be gone while we waited
    if (authMode == AuthMode.perOrder) {
      final selected = await showDialog<AppUser>(
        context: context,
        builder: (context) =>
            UserSelectionDialog(objectbox: ref.read(objectBoxProvider)),
      );
      if (selected == null) return;
      _currentAuthUser = selected;
    }

    final total = cartState.grandTotal(config);

    final printerConfigs =
        ref.read(printerConfigStreamProvider).valueOrNull ?? [];
    final enableChangeWindow = printerConfigs.isNotEmpty
        ? printerConfigs.first.enableChangeWindow
        : true;

    if (enableChangeWindow) {
      final paymentConfirmed = await showDialog<bool>(
            context: context,
            barrierDismissible: false,
            builder: (context) => PaymentDialog(totalAmount: total),
          ) ??
          false;

      if (!paymentConfirmed) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Commande annulée')),
          );
        }
        return;
      }
    }

    ref.read(cartProvider.notifier).persistPrices(config);

    if (actionType == 'save-print') {
      await _saveOrder();
    } else if (actionType == 'single-print') {
      await _printSingleTicket();
    }
  }

  Future<void> _saveOrder() async {
    try {
      final cartState = ref.read(cartProvider);
      final orderRepo = ref.read(orderRepositoryProvider);
      order_model.Order order;

      if (widget.orderToEdit != null) {
        order = widget.orderToEdit!;
        // P12: clear → delete old → re-add must commit as ONE sealed save —
        // a crash in between used to leave the order with zero items.
        ref.read(objectBoxProvider).store.runInTransaction(TxMode.write, () {
          final itemsToRemove = order.items.toList();
          order.items.clear();
          orderRepo.putOrder(order);
          for (final id in itemsToRemove.map((i) => i.id)) {
            orderRepo.removeOrderItem(id);
          }

          for (final line in cartState.lines) {
            order.items.add(line.orderItem);
          }
          order.isEdited = true;
          orderRepo.putOrder(order);
        });

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Commande mise à jour avec succès !')),
          );
          // P68: embedded (shell) instances never pop the shell.
          if (widget.showBackButton) Navigator.of(context).pop();
        }
      } else {
        final orderNumber = orderRepo.getNextOrderNumber();
        order = order_model.Order(
          date: DateTime.now(),
          orderNumber: orderNumber,
        );
        if (widget.assignedUser != null) {
          order.user.target = widget.assignedUser;
        } else if (_currentAuthUser != null) {
          order.user.target = _currentAuthUser;
        }
        for (final line in cartState.lines) {
          order.items.add(line.orderItem);
        }
        // P12: number bump + order save commit together — all or nothing.
        ref.read(objectBoxProvider).store.runInTransaction(TxMode.write, () {
          orderRepo.incrementOrderNumber();
          orderRepo.putOrder(order);
        });
      }

      // P13: print while the cart still holds the takeaway flag and the
      // kitchen comment — clear it only after the receipt is built.
      _printReceipt(order);
      if (widget.orderToEdit == null) {
        ref.read(cartProvider.notifier).clearCart();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur lors de la sauvegarde : $e')),
        );
      }
    }
  }

  Future<void> _printSingleTicket() async {
    final cartState = ref.read(cartProvider);
    final orderRepo = ref.read(orderRepositoryProvider);
    order_model.Order order;

    if (widget.orderToEdit != null) {
      order = widget.orderToEdit!;
      // P12: same sealed save as _saveOrder — crash-safe rewrite.
      ref.read(objectBoxProvider).store.runInTransaction(TxMode.write, () {
        final itemsToRemove = order.items.toList();
        order.items.clear();
        orderRepo.putOrder(order);
        for (final id in itemsToRemove.map((i) => i.id)) {
          orderRepo.removeOrderItem(id);
        }

        for (final line in cartState.lines) {
          order.items.add(line.orderItem);
        }
        orderRepo.putOrder(order);
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Commande mise à jour avec succès !')),
      );
      // P68: only pop when pushed (Histoire → Modifier). The shell's
      // embedded instance must stay put.
      if (mounted && widget.showBackButton) Navigator.of(context).pop();
    } else {
      final orderNumber = orderRepo.getNextOrderNumber();
      order = order_model.Order(
        date: DateTime.now(),
        orderNumber: orderNumber,
      );
      // P13: "Ticket Simple" orders were saved WITHOUT a seller — attach
      // the same user the normal confirm flow uses.
      if (widget.assignedUser != null) {
        order.user.target = widget.assignedUser;
      } else if (_currentAuthUser != null) {
        order.user.target = _currentAuthUser;
      }
      for (final line in cartState.lines) {
        order.items.add(line.orderItem);
      }
      // P12: number bump + order save commit together — all or nothing.
      ref.read(objectBoxProvider).store.runInTransaction(TxMode.write, () {
        orderRepo.incrementOrderNumber();
        orderRepo.putOrder(order);
      });
    }

    await Future.delayed(const Duration(milliseconds: 1000));
    _printReceipt(order, singleTicket: true);
    if (widget.orderToEdit == null) {
      // P13: clear only after the receipt read the cart's takeaway/comment.
      ref.read(cartProvider.notifier).clearCart();
    }
  }

  void _printReceipt(order_model.Order order, {bool singleTicket = false}) {
    final cartState = ref.read(cartProvider);
    final pricing = PricingService();

    final orderPayload = {
      'id': order.id,
      'dailyNumber': order.orderNumber,
      'createdat': order.date.toIso8601String(),
      // P14: one money formula everywhere — stored price + extras.
      'total': order.items.fold<double>(
          0, (sum, item) => sum + pricing.calculateItemTotal(item)),
      'items': order.items
          .map((item) => {
                'id': item.product.target?.id,
                // P14: name/price as sold — survive deleted & edited products.
                'title':
                    item.productName ?? item.product.target?.name ?? 'Article',
                'quantity': item.quantity,
                'price': item.price ?? item.product.target?.price ?? 0,
                'extras': item
                    .resolveExtras()
                    .map((extra) => {
                          'id': extra.productId,
                          'title': extra.name,
                          'quantity': extra.quantity *
                              (item.isPerUnitExtras ? item.quantity : 1),
                          'price': extra.price,
                        })
                    .toList(),
              })
          .toList(),
      'paymentMethod': 'cash',
    };

    final receiptData = ReceiptData.fromJson(orderPayload);
    final ob = ref.read(objectBoxProvider);

    // P13: the two copies are BY DESIGN (owner confirmed) — first for the
    // client, second for the kitchen/saving. The old bug: the cart was
    // already cleared when this ran, so takeaway & comment never printed.
    // Both copies now carry the real options, captured before clearing.
    final comment = cartState.comment.isNotEmpty ? cartState.comment : '';
    final takeAway = cartState.isTakeAway;

    PrinterHelper.printReceipt(
      receiptData,
      ob,
      comment: comment,
      isTakeAway: takeAway,
    );
    if (!singleTicket) {
      // Kitchen/saving copy, one second later (single ticket = one copy).
      Future.delayed(const Duration(milliseconds: 1000), () {
        PrinterHelper.printReceipt(
          receiptData,
          ob,
          comment: comment,
          isTakeAway: takeAway,
        );
      });
    }
  }
}

/// P69 (owner, 2026-10-23): the Commande pill row must pan with a PC
/// mouse drag too. Flutter's stock [ScrollBehavior] keeps
/// [PointerDeviceKind.mouse] out of [ScrollBehavior.dragDevices] on
/// purpose (so mouse-dragging never fights text selection), which would
/// leave the pills touch-only on a desktop. This behavior opts that one
/// row back in — the wheel is handled by the row's own Listener.
class _PillDragBehavior extends ScrollBehavior {
  @override
  Set<PointerDeviceKind> get dragDevices => <PointerDeviceKind>{
        ...super.dragDevices,
        PointerDeviceKind.mouse,
      };

  @override
  Widget buildScrollbar(
      BuildContext context, Widget child, ScrollableDetails details) {
    // No scrollbar on the category pills (owner, 2026-10-26): the row is
    // short and always visible — the bar only adds noise. Drag (touch +
    // mouse) and the wheel Listener above keep working unchanged.
    return child;
  }
}
