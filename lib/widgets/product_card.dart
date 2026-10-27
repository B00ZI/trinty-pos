import 'package:flutter/material.dart';
import 'dart:io';
import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import '../theme/app_shadows.dart';

class ProductCard extends StatefulWidget {
  final String title;
  final double price;
  final String imageUrl;
  final VoidCallback onAdd;

  /// Already picked (product in the cart / extra on the line) — a 2px
  /// teal border so selection reads at a glance (2026-10-25).
  final bool selected;

  /// Suppléments grid: tuned padding/type for the 140×187 extra cards.
  final bool compact;

  /// `×N` badge on the corner; hidden when <= 1.
  final int badgeCount;

  /// Category name under the price — the gestion grid shows where a
  /// product lives (2026-10-26). Hidden when null/empty (Commande).
  final String? category;

  /// Long-press hook — gestion multi-select (2026-10-26); null elsewhere.
  final VoidCallback? onLongPress;

  const ProductCard({
    super.key,
    required this.title,
    required this.price,
    required this.imageUrl,
    required this.onAdd,
    this.selected = false,
    this.compact = false,
    this.badgeCount = 0,
    this.category,
    this.onLongPress,
  });

  @override
  State<ProductCard> createState() => _ProductCardState();
}

class _ProductCardState extends State<ProductCard> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final selected = widget.selected;
    return GestureDetector(
      onTap: widget.onAdd,
      onLongPress: widget.onLongPress,
      onTapDown: (_) => setState(() => _hovering = true),
      onTapUp: (_) => setState(() => _hovering = false),
      onTapCancel: () => setState(() => _hovering = false),
      child: Stack(
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            decoration: BoxDecoration(
              color: AppColors.surface0,
              borderRadius: AppRadius.rLg,
              // Selected = persistent 2px teal, hover = the old 1.5px.
              border: Border.all(
                color: selected || _hovering
                    ? AppColors.primary
                    : AppColors.surface3,
                width: selected ? 2 : (_hovering ? 1.5 : 1),
              ),
              boxShadow: _hovering ? AppShadows.md : AppShadows.sm,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
                    child: widget.imageUrl.isNotEmpty
                        ? Image.file(
                            File(widget.imageUrl),
                            fit: BoxFit.cover,
                          )
                        : Container(
                            color: AppColors.surface2,
                            child: Icon(Icons.image,
                                size: widget.compact ? 32 : 50,
                                color: AppColors.ink4),
                          ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(AppSpacing.space3),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.title,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: widget.compact ? 13 : 14,
                          color: AppColors.ink0,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (!widget.compact)
                        const SizedBox(height: AppSpacing.space1),
                      Text(
                        '${widget.price.toStringAsFixed(2)} DH',
                        style: TextStyle(
                          color: AppColors.primary,
                          fontWeight: FontWeight.w700,
                          fontSize: widget.compact ? 12 : 13,
                        ),
                      ),
                      // Gestion grid: where the product lives.
                      if (widget.category != null &&
                          widget.category!.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          widget.category!,
                          style: const TextStyle(
                            fontSize: 10,
                            color: AppColors.ink3,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          // ×N for extras taken more than once.
          if (widget.badgeCount > 1)
            Positioned(
              top: 6,
              right: 6,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  borderRadius: AppRadius.rFull,
                  border: Border.all(color: AppColors.surface0, width: 1.5),
                ),
                child: Text(
                  '×${widget.badgeCount}',
                  style: const TextStyle(
                    color: AppColors.surface0,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
