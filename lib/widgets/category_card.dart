import 'package:flutter/material.dart';
import 'dart:io';
import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import '../theme/app_shadows.dart';

/// The gestion category card (owner, 2026-10-26, second pass): a BIG
/// image card — photo (or the P69 glyph) over name + « N produits » —
/// so the pictures are actually visible; the first compact row version
/// squashed them into an unreadable strip.
///
/// No delete icon on the card: hold = multi-select, and that selection
/// bar is the (only) delete path — the P21 guard lives there. Tap =
/// edit dialog (wired by the screen).
class CategoryCard extends StatelessWidget {
  final String title;
  final String imageUrl;

  /// The category's own glyph (P69) — shown when no photo is set.
  final IconData? icon;

  /// How many products carry this category (P21 name link).
  final int productCount;

  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  const CategoryCard({
    super.key,
    required this.title,
    required this.imageUrl,
    this.icon,
    this.productCount = 0,
    required this.onTap,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.surface0,
          borderRadius: AppRadius.rLg,
          border: Border.all(color: AppColors.surface3),
          boxShadow: AppShadows.sm,
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // The image gets every pixel the footer doesn't need.
            Expanded(
              child: imageUrl.isNotEmpty
                  ? Image.file(
                      File(imageUrl),
                      fit: BoxFit.cover,
                    )
                  : ColoredBox(
                      color: AppColors.surface2,
                      child: Icon(
                        icon ?? Icons.category,
                        size: 44,
                        color: AppColors.ink4,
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
                    title,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                      color: AppColors.ink0,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    productCount == 1
                        ? '1 produit'
                        : '$productCount produits',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.ink3,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
