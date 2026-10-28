import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../widgets/admin_pin_dialog.dart';
import '../models/order_item.dart';
import '../objectbox.g.dart';
import 'package:objectbox/objectbox.dart';
import '../models/order.dart' as order_model;
import '../service/printer_helper.dart';
import '../router.dart';
import '../service/business_day_helper.dart';
import 'package:intl/intl.dart';
import '../widgets/business_day_filter.dart';
import '../models/store_config.dart';
import '../models/game_session.dart';
import '../models/app_user.dart';
import '../providers/dashboard_provider.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_radius.dart';

class HistoryScreen extends ConsumerStatefulWidget {
  final AppUser? currentUser;
  // P68: false when embedded in AppShell; true (default) when pushed
  // through the router (Commande → receipt button → full-screen Histoire).
  final bool showBackButton;

  const HistoryScreen({
    super.key,
    this.currentUser,
    this.showBackButton = true,
  });

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  late final Box<order_model.Order> _orderBox;
  // P70: tiny invoice-number search. Not a big search bar — a compact
  // numeric input in the top bar; while it has text, the feed searches
  // ACROSS ALL DAYS (you know the number, not the day).
  final TextEditingController _searchController = TextEditingController();
  bool get _isSearching => _searchController.text.trim().isNotEmpty;
  bool _showDeletedOrders = false;
  DateTime _selectedBusinessDay = DateTime.now();
  StoreConfig _config = StoreConfig();
  // P63: remembers whether this screen was covered by another route, so
  // coming back to it snaps to today instead of keeping a stale day.
  bool _routeWasHidden = false;

  @override
  void initState() {
    super.initState();
    final ob = ref.read(objectBoxProvider);
    _orderBox = ob.store.box<order_model.Order>();
    _snapToToday();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  /// The business day that "today" is right now (P63).
  DateTime _todayBusinessDay() =>
      BusinessDayHelper.getBusinessDayDate(DateTime.now(), _config);

  /// P63: Histoire always opens on today. The config is re-read as well, so
  /// the boundary stays honest if the working hours were changed in
  /// settings while this screen was away.
  void _snapToToday() {
    _config = ref.read(configRepositoryProvider).getStoreConfig();
    _selectedBusinessDay = _todayBusinessDay();
  }

  Future<void> _deleteOrder(order_model.Order order) async {
    final orderUserId = order.user.target?.id;
    final currentUserId = widget.currentUser?.id;
    final isOwnOrder = orderUserId == null || currentUserId == orderUserId;

    if (!isOwnOrder) {
      final isAdmin = await AdminPinDialog.verify(context, ref.read(objectBoxProvider));
      if (!isAdmin) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              behavior: SnackBarBehavior.floating,
              backgroundColor: AppColors.danger,
              content: const Row(
                children: [
                  Icon(Icons.lock_outline, color: AppColors.surface0, size: 18),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Seul un administrateur peut supprimer les commandes des autres',
                    ),
                  ),
                ],
              ),
            ),
          );
        }
        return;
      }
    }

    // P70: confirm before any deletion — the small icon in the corner can
    // no longer wipe an order on one misplaced tap.
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Supprimer la commande N° ${order.orderNumber} ?'),
        content: const Text('Voulez-vous vraiment supprimer cette commande ?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Annuler')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Supprimer',
                  style: TextStyle(color: AppColors.danger))),
        ],
      ),
    );
    if (confirm != true) return;

    order.isDeleted = true;
    _orderBox.put(order);
  }

  Stream<List<GameSession>> _getGameSessionsStream() {
    final ob = ref.read(objectBoxProvider);
    // P70: searching a number looks across ALL days — the day filter only
    // applies to normal browsing.
    if (_isSearching) {
      return ob.gameSessionBox
          .query()
          .watch(triggerImmediately: true)
          .map((q) => q.find());
    }
    final range =
        BusinessDayHelper.getBusinessDayRange(_selectedBusinessDay, _config);
    // P28: end-exclusive — between() is inclusive and would double-count
    // a session landing exactly on the day boundary into two days.
    return ob.gameSessionBox
        .query(GameSession_.startTime.between(
            range.$1.millisecondsSinceEpoch, range.$2.millisecondsSinceEpoch - 1))
        .watch(triggerImmediately: true)
        .map((q) => q.find());
  }

  Stream<List<order_model.Order>> _getOrdersStream() {
    // P70: searching a number looks across ALL days (see above).
    if (_isSearching) {
      return _orderBox
          .query()
          .watch(triggerImmediately: true)
          .map((q) => q.find());
    }
    final range =
        BusinessDayHelper.getBusinessDayRange(_selectedBusinessDay, _config);
    // P28: end-exclusive, same rule as above.
    return _orderBox
        .query(Order_.date.between(
            range.$1.millisecondsSinceEpoch, range.$2.millisecondsSinceEpoch - 1))
        .watch(triggerImmediately: true)
        .map((q) => q.find());
  }

  double calculateItemTotal(OrderItem item) {
    double itemTotal =
        (item.price ?? item.product.target?.price ?? 0.0) * item.quantity;
    final extrasMultiplier = item.isPerUnitExtras ? item.quantity : 1;
    for (final extra in item.resolveExtras()) {
      itemTotal += extra.price * extra.quantity * extrasMultiplier;
    }
    return itemTotal;
  }

  @override
  Widget build(BuildContext context) {
    // P63: whenever this screen is (back) in front — reopened from the hub,
    // or an older instance in the stack brought back by ← after editing an
    // order — snap to today's business day instead of keeping whatever day
    // the arrows were left on. While it is covered, the browsing position
    // is kept (that is continuation, not reopening).
    // ModalRoute.of() subscribes this build to the route, so popping the
    // route above triggers a rebuild here and the snap happens immediately.
    final isCurrent = ModalRoute.of(context)?.isCurrent ?? true;
    if (!isCurrent) {
      _routeWasHidden = true;
    } else if (_routeWasHidden) {
      _routeWasHidden = false;
      _snapToToday();
    }

    return Scaffold(
      backgroundColor: AppColors.surface1,
      body: Column(
        children: [
          Container(
            decoration: BoxDecoration(
              color: AppColors.surface0,
              boxShadow: [
                BoxShadow(
                  color: AppColors.ink5.withOpacity(0.3),
                  blurRadius: 4,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Row(
                  children: [
                    if (widget.showBackButton)
                      IconButton(
                        icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
                        color: AppColors.ink0,
                        onPressed: () => context.pop(),
                      ),
                    Expanded(
                      child: BusinessDayFilter(
                        selectedDate: _selectedBusinessDay,
                        onDateChanged: (date) {
                          setState(() {
                            _selectedBusinessDay = date;
                          });
                        },
                      ),
                    ),
                    // P70: tiny invoice-number input — NOT a big search bar.
                    // With text it searches across all days; cleared, the
                    // normal day feed is back.
                    Padding(
                      padding: const EdgeInsets.only(left: AppSpacing.space2),
                      child: SizedBox(
                        width: 150,
                        child: TextField(
                          controller: _searchController,
                          keyboardType: TextInputType.number,
                          onChanged: (_) => setState(() {}),
                          style: const TextStyle(
                              fontSize: 13, color: AppColors.ink0),
                          decoration: InputDecoration(
                            isDense: true,
                            hintText: 'N° facture',
                            hintStyle: const TextStyle(
                                fontSize: 12.5, color: AppColors.ink4),
                            prefixIcon: const Icon(Icons.search_rounded,
                                size: 16, color: AppColors.ink4),
                            suffixIcon: _isSearching
                                ? IconButton(
                                    icon: const Icon(Icons.close_rounded,
                                        size: 14, color: AppColors.ink3),
                                    tooltip: 'Effacer',
                                    onPressed: () {
                                      _searchController.clear();
                                      setState(() {});
                                    },
                                  )
                                : null,
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.space2,
                                vertical: AppSpacing.space2),
                            filled: true,
                            fillColor: AppColors.surface1,
                            enabledBorder: OutlineInputBorder(
                              borderRadius: AppRadius.rMd,
                              borderSide: const BorderSide(
                                  color: AppColors.surface3),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: AppRadius.rMd,
                              borderSide: const BorderSide(
                                  color: AppColors.primary, width: 1.5),
                            ),
                            border: OutlineInputBorder(
                                borderRadius: AppRadius.rMd),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            // P70: the "Aujourd'hui" pill floats OVER the feed instead of
            // living in the top bar, so the bar no longer changes shape
            // when you browse to an old day.
            child: Stack(
              children: [
                _buildUnifiedFeed(),
                if (_selectedBusinessDay != _todayBusinessDay())
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: AppSpacing.space4,
                    child: Center(child: _buildTodayPill()),
                  ),
              ],
            ),
          ),
        ],
      ),
      floatingActionButton: _SpeedDialFAB(
        onToggleDeleted: _toggleDeletedOrders,
        onPrintBrief: _printDayBrief,
        showDeleted: _showDeletedOrders,
      ),
    );
  }

  /// P70: clean one-tap way back to today's business day — a floating pill
  /// centered at the bottom of the feed (kept out of the top bar so the
  /// bar's layout never shifts).
  Widget _buildTodayPill() {
    return Material(
      color: AppColors.surface0,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.rFull,
        side: const BorderSide(color: AppColors.primary, width: 1.5),
      ),
      elevation: 4,
      shadowColor: AppColors.ink5.withOpacity(0.35),
      child: InkWell(
        borderRadius: AppRadius.rFull,
        onTap: () => setState(_snapToToday),
        child: const Padding(
          padding: EdgeInsets.symmetric(
              horizontal: AppSpacing.space5, vertical: AppSpacing.space3 - 2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.today_outlined, size: 16, color: AppColors.primary),
              SizedBox(width: AppSpacing.space2),
              Text(
                "Aujourd'hui",
                style: TextStyle(
                  color: AppColors.primary,
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                  letterSpacing: -0.2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _toggleDeletedOrders() async {
    if (!_showDeletedOrders) {
      final isAdmin = await AdminPinDialog.verify(context, ref.read(objectBoxProvider));
      if (isAdmin) {
        setState(() => _showDeletedOrders = true);
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              behavior: SnackBarBehavior.floating,
              backgroundColor: AppColors.danger,
              content: const Row(
                children: [
                  Icon(Icons.lock_outline, color: AppColors.surface0, size: 18),
                  SizedBox(width: 8),
                  Text('Accès refusé : Admin requis'),
                ],
              ),
            ),
          );
        }
      }
    } else {
      setState(() => _showDeletedOrders = false);
    }
  }

  void _printDayBrief() async {
    try {
      await PrinterHelper.printDayBrief(
        _selectedBusinessDay,
        ref.read(objectBoxProvider),
        _config,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: AppColors.success,
            content: const Row(
              children: [
                Icon(Icons.check_circle_outline, color: AppColors.surface0, size: 18),
                SizedBox(width: 8),
                Text('Rapport journalier imprimé'),
              ],
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: AppColors.danger,
            content: Row(
              children: [
                const Icon(Icons.error_outline, color: AppColors.surface0, size: 18),
                const SizedBox(width: 8),
                Text('Erreur: $e'),
              ],
            ),
          ),
        );
      }
    }
  }

  Widget _buildUnifiedFeed() {
    return StreamBuilder<List<order_model.Order>>(
      stream: _getOrdersStream(),
      builder: (context, orderSnapshot) {
        return StreamBuilder<List<GameSession>>(
          stream: _getGameSessionsStream(),
          builder: (context, sessionSnapshot) {
            if (!orderSnapshot.hasData || !sessionSnapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }

            final orders = orderSnapshot.data!;
            final sessions = sessionSnapshot.data!;

            final List<dynamic> combined = [];

            // P70: with a number typed, keep only the cards that match an
            // order number (or a party number).
            final String query = _searchController.text.trim();

            final filteredOrders = _showDeletedOrders
                ? orders
                : orders.where((o) => !o.isDeleted).toList();
            combined.addAll(query.isEmpty
                ? filteredOrders
                : filteredOrders
                    .where((o) => o.orderNumber.toString().contains(query))
                    .toList());

            final unlinkedSessions = sessions
                .where((s) => s.relatedOrderId == null || s.relatedOrderId == 0)
                .toList();
            combined.addAll(query.isEmpty
                ? unlinkedSessions
                : unlinkedSessions
                    .where((s) => s.partyNumber.toString().contains(query))
                    .toList());

            combined.sort((a, b) {
              final DateTime timeA = (a is order_model.Order)
                  ? a.date
                  : (a as GameSession).startTime;
              final DateTime timeB = (b is order_model.Order)
                  ? b.date
                  : (b as GameSession).startTime;
              return timeB.compareTo(timeA);
            });

            if (combined.isEmpty) {
              return Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                        query.isEmpty
                            ? Icons.inbox_outlined
                            : Icons.search_off_outlined,
                        size: 56,
                        color: AppColors.ink4),
                    const SizedBox(height: AppSpacing.space3),
                    Text(
                      query.isEmpty
                          ? 'Aucune activité pour cette journée'
                          : 'Aucun résultat pour « $query »',
                      style: const TextStyle(
                        color: AppColors.ink3,
                        fontSize: 15,
                      ),
                    ),
                  ],
                ),
              );
            }

            // P70: extra room at the bottom so the floating "Aujourd'hui"
            // pill never hides the last card.
            final bool pillVisible =
                _selectedBusinessDay != _todayBusinessDay();

            return ListView.builder(
              padding: EdgeInsets.only(
                top: AppSpacing.space2,
                bottom: pillVisible ? 64 : AppSpacing.space2,
                left: AppSpacing.space1,
                right: AppSpacing.space1,
              ),
              itemCount: combined.length,
              itemBuilder: (context, index) {
                final item = combined[index];
                if (item is order_model.Order) {
                  return _buildOrderCard(item);
                } else {
                  return _buildPartyCard(item as GameSession);
                }
              },
            );
          },
        );
      },
    );
  }

  Widget _buildPartyCard(GameSession session) {
    final ob = ref.read(objectBoxProvider);
    final user = session.attributedUserId != null
        ? ob.userBox.get(session.attributedUserId!)?.name ??
            'Inconnu'
        : 'Système';

    late final Color statusColor;
    late final String statusLabel;
    late final IconData statusIcon;
    if (session.status == 1) {
      statusColor = AppColors.success;
      statusLabel = 'Terminée';
      statusIcon = Icons.check_circle_outline;
    } else if (session.status == 2) {
      statusColor = AppColors.danger;
      statusLabel = 'Annulée';
      statusIcon = Icons.cancel_outlined;
    } else {
      statusColor = AppColors.info;
      statusLabel = 'En cours';
      statusIcon = Icons.play_circle_outline;
    }

    return Card(
      elevation: 0,
      margin: const EdgeInsets.symmetric(
          horizontal: AppSpacing.space2, vertical: AppSpacing.space1 + 2),
      color: AppColors.surface0,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.rLg,
        side: const BorderSide(color: AppColors.surface3),
      ),
      child: InkWell(
        borderRadius: AppRadius.rLg,
        onTap: () {
          showDialog(
            context: context,
            builder: (context) => AlertDialog(
              title: const Text('Options de la partie'),
              actions: [
                TextButton.icon(
                  onPressed: () {
                    Navigator.pop(context);
                    PrinterHelper.printGameTicket(
                        session, ref.read(objectBoxProvider));
                  },
                  icon: const Icon(Icons.print_outlined),
                  label: const Text('Réimprimer Ticket'),
                ),
                TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Fermer')),
              ],
            ),
          );
        },
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.space3 + 1),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(AppSpacing.space2 + 2),
                decoration: BoxDecoration(
                  color: AppColors.primaryLight,
                  borderRadius: AppRadius.rMd,
                ),
                child: const Icon(Icons.sports_esports_outlined,
                    color: AppColors.primary),
              ),
              const SizedBox(width: AppSpacing.space3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${session.postLabel} - Partie #${session.partyNumber}',
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 15),
                    ),
                    const SizedBox(height: AppSpacing.space1),
                    Text(
                      'Palier : ${session.tierLabel}  •  Staff : $user',
                      style: const TextStyle(
                          color: AppColors.ink2, fontSize: 12.5),
                    ),
                    const SizedBox(height: AppSpacing.space0 + 2),
                    Text(
                      'Début : ${DateFormat('HH:mm').format(session.startTime)}   Fin : ${session.endTime != null ? DateFormat('HH:mm').format(session.endTime!) : "Ouvert"}',
                      style: const TextStyle(
                          color: AppColors.ink3, fontSize: 12.5),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.space2),
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${session.currentCalculatedPrice.toStringAsFixed(2)} DH',
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                  const SizedBox(height: AppSpacing.space1),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.space2,
                        vertical: AppSpacing.space1 - 1),
                    decoration: BoxDecoration(
                      color: statusColor.withOpacity(0.1),
                      borderRadius: AppRadius.rFull,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(statusIcon, size: 12, color: statusColor),
                        const SizedBox(width: AppSpacing.space1),
                        Text(
                          statusLabel,
                          style: TextStyle(
                            color: statusColor,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildOrderCard(order_model.Order order) {
    // P70: compact card — actions (print = icon+text, edit/delete = icons)
    // in the TOP-right, one muted meta line, a tighter articles box, and the
    // total alone in the BOTTOM-right corner.
    final total = order.items
        .fold<double>(0, (sum, item) => sum + calculateItemTotal(item))
        .toStringAsFixed(2);
    return Card(
      elevation: 0,
      margin: const EdgeInsets.symmetric(
          horizontal: AppSpacing.space2, vertical: AppSpacing.space0 + 2),
      color: order.isDeleted ? AppColors.dangerLight : AppColors.surface0,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.rLg,
        side: BorderSide(
          color: order.isDeleted ? AppColors.danger : AppColors.surface3,
          width: order.isDeleted ? 1.5 : 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.space3),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Wrap(
                    spacing: AppSpacing.space2,
                    runSpacing: AppSpacing.space1,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text('Commande N° ${order.orderNumber}',
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 15)),
                      if (order.isEdited)
                        _buildBadge('MODIFIÉE', AppColors.warning),
                      if (order.isDeleted)
                        _buildBadge('SUPPRIMÉE', AppColors.danger),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.space2),
                // P70: the actions live in the TOP-right corner — print as
                // icon+text (the one people actually read), edit/delete as
                // plain icons.
                OutlinedButton.icon(
                  onPressed:
                      order.isDeleted ? null : () => _printOrder(order),
                  icon: const Icon(Icons.print_outlined, size: 15),
                  label: const Text('Imprimer',
                      style: TextStyle(
                          fontSize: 12.5, fontWeight: FontWeight.w600)),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.primary,
                    disabledForegroundColor: AppColors.ink4,
                    side: BorderSide(
                        color: order.isDeleted
                            ? AppColors.surface3
                            : AppColors.primary),
                    padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.space2 + 2),
                    minimumSize: const Size(0, 30),
                    visualDensity: VisualDensity.compact,
                    shape: RoundedRectangleBorder(
                        borderRadius: AppRadius.rMd),
                  ),
                ),
                const SizedBox(width: AppSpacing.space2),
                IconButton(
                  style: IconButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(30, 30),
                  ),
                  iconSize: 19,
                  color: AppColors.primary,
                  disabledColor: AppColors.ink4,
                  icon: const Icon(Icons.edit_outlined),
                  onPressed:
                      order.isDeleted ? null : () => _editOrder(order),
                  tooltip: 'Modifier',
                ),
                IconButton(
                  style: IconButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(30, 30),
                  ),
                  iconSize: 19,
                  color: AppColors.danger,
                  disabledColor: AppColors.ink4,
                  icon: const Icon(Icons.delete_outline),
                  onPressed:
                      order.isDeleted ? null : () => _deleteOrder(order),
                  tooltip: 'Supprimer',
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.space1),
            Row(
              children: [
                const Icon(Icons.schedule, size: 13, color: AppColors.ink3),
                const SizedBox(width: AppSpacing.space1 + 2),
                Flexible(
                  child: Text(
                    '${DateFormat('dd/MM HH:mm').format(order.date.toLocal())}  ·  Staff : ${order.user.target?.name ?? "Inconnu"}  ·  ${order.items.length} art.',
                    style:
                        const TextStyle(color: AppColors.ink3, fontSize: 12),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.space2),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(AppSpacing.space2),
              decoration: BoxDecoration(
                color: AppColors.surface2,
                borderRadius: AppRadius.rMd,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final item in order.items)
                    Padding(
                      padding: const EdgeInsets.only(
                          bottom: AppSpacing.space0 + 2),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                              '• ${item.productName ?? item.product.target?.name ?? 'Produit Supprimé'}  ${item.price ?? 'N/A'} x ${item.quantity}',
                              style: const TextStyle(fontSize: 12.5),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis),
                          if (item.resolveExtras().isNotEmpty)
                            ...item.resolveExtras().map((extra) {
                              final qty = extra.quantity *
                                  (item.isPerUnitExtras ? item.quantity : 1);
                              return Padding(
                                padding: const EdgeInsets.only(
                                    left: AppSpacing.space3,
                                    top: AppSpacing.space0 + 2),
                                child: Text(
                                  '+ ${extra.name} ${qty > 1 ? "x$qty" : ""} : ${(extra.price * qty).toStringAsFixed(2)} DH',
                                  style: const TextStyle(
                                      fontSize: 11, color: AppColors.ink3),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              );
                            }),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.space2),
            // P70: the total sits alone in the BOTTOM-right corner.
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Text(
                  '$total DH',
                  style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 17,
                      color: AppColors.success),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBadge(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.space2, vertical: AppSpacing.space1 - 1),
      decoration:
          BoxDecoration(color: color, borderRadius: AppRadius.rFull),
      child: Text(text,
          style: const TextStyle(
              color: AppColors.surface0,
              fontWeight: FontWeight.bold,
              fontSize: 10)),
    );
  }

  void _editOrder(order_model.Order order) async {
    final orderUserId = order.user.target?.id;
    final currentUserId = widget.currentUser?.id;
    final isOwnOrder = orderUserId == null || currentUserId == orderUserId;

    if (!isOwnOrder) {
      final isAdmin = await AdminPinDialog.verify(
          context, ref.read(objectBoxProvider));
      if (!isAdmin) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              behavior: SnackBarBehavior.floating,
              backgroundColor: AppColors.danger,
              content: const Row(
                children: [
                  Icon(Icons.lock_outline,
                      color: AppColors.surface0, size: 18),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Seul un administrateur peut modifier les commandes des autres',
                    ),
                  ),
                ],
              ),
            ),
          );
        }
        return;
      }
    }

    if (mounted) {
      // P56: through the router like everything else (was a direct
      // Navigator push). Coming back here still refreshes the list.
      context
          .push(AppRoutes.order,
              extra: OrderRouteExtras(orderToEdit: order))
          .then((_) {
        if (mounted) setState(() {});
      });
    }
  }

  void _printOrder(order_model.Order order) {
    final receiptData = ReceiptData.convertRuciToReceiptData(order);
    PrinterHelper.printReceipt(receiptData, ref.read(objectBoxProvider));
  }
}

class _SpeedDialFAB extends StatefulWidget {
  final VoidCallback onToggleDeleted;
  final VoidCallback onPrintBrief;
  final bool showDeleted;

  const _SpeedDialFAB({
    required this.onToggleDeleted,
    required this.onPrintBrief,
    required this.showDeleted,
  });

  @override
  State<_SpeedDialFAB> createState() => _SpeedDialFABState();
}

class _SpeedDialFABState extends State<_SpeedDialFAB>
    with SingleTickerProviderStateMixin {
  bool _isOpen = false;
  late AnimationController _controller;
  late Animation<double> _expandAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 200),
      vsync: this,
    );
    _expandAnimation = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _toggle() {
    setState(() {
      _isOpen = !_isOpen;
      if (_isOpen) {
        _controller.forward();
      } else {
        _controller.reverse();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedBuilder(
          animation: _expandAnimation,
          builder: (context, child) {
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Transform.scale(
                  scale: _expandAnimation.value,
                  child: Opacity(
                    opacity: _expandAnimation.value,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: FloatingActionButton.small(
                        heroTag: 'print_brief',
                        backgroundColor: AppColors.ink0,
                        onPressed: () {
                          _toggle();
                          widget.onPrintBrief();
                        },
                        child: const Icon(Icons.print, color: AppColors.surface0, size: 20),
                      ),
                    ),
                  ),
                ),
                Transform.scale(
                  scale: _expandAnimation.value,
                  child: Opacity(
                    opacity: _expandAnimation.value,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: FloatingActionButton.small(
                        heroTag: 'deleted_orders',
                        backgroundColor: widget.showDeleted
                            ? AppColors.danger
                            : AppColors.ink1,
                        onPressed: () {
                          _toggle();
                          widget.onToggleDeleted();
                        },
                        child: Icon(
                          widget.showDeleted
                              ? Icons.visibility_off
                              : Icons.delete_outline,
                          color: AppColors.surface0,
                          size: 20,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
        FloatingActionButton(
          heroTag: 'main_speed_dial',
          backgroundColor: AppColors.primary,
          onPressed: _toggle,
          child: AnimatedRotation(
            turns: _isOpen ? 0.125 : 0,
            duration: const Duration(milliseconds: 200),
            child: const Icon(Icons.add, color: AppColors.surface0, size: 28),
          ),
        ),
      ],
    );
  }
}
