import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';

/// P69 (owner, 2026-10-23) — categories get their own identity.
///
/// Before this, every category without a photo fell back to the SAME
/// generic glyph (`Icons.category`), so the Commande pills all looked
/// alike and new categories could never be told apart without reading.
/// This palette is the single source of truth: a stable key (what
/// ObjectBox stores — icon renames can never corrupt old data), the
/// Material icon, and the French label shown under each chip in the
/// picker.
class CategoryIconOption {
  final String key;
  final IconData icon;
  final String label;

  const CategoryIconOption(this.key, this.icon, this.label);
}

/// Curated for a café/restaurant catalogue — every icon exists in the
/// standard Material set and reads well at 20–26px. Ordered by theme so
/// the picker grid is scannable: drinks → meals → bakery/sweets →
/// grocery → misc.
const List<CategoryIconOption> kCategoryIcons = [
  // ── Boissons ─────────────────────────────────────────────────────────
  CategoryIconOption('local_cafe', Icons.local_cafe, 'Café'),
  CategoryIconOption('coffee', Icons.coffee, 'Boisson chaude'),
  CategoryIconOption('tea', Icons.emoji_food_beverage, 'Thé / Tisane'),
  CategoryIconOption('local_drink', Icons.local_drink, 'Jus'),
  CategoryIconOption('water_drop', Icons.water_drop, 'Eau'),
  CategoryIconOption('wine_bar', Icons.wine_bar, 'Vin'),
  CategoryIconOption('local_bar', Icons.local_bar, 'Bar'),
  CategoryIconOption('ac_unit', Icons.ac_unit, 'Boisson glacée'),
  // ── Plats ────────────────────────────────────────────────────────────
  CategoryIconOption('restaurant', Icons.restaurant, 'Plat'),
  CategoryIconOption('fastfood', Icons.fastfood, 'Fast-food'),
  CategoryIconOption('local_pizza', Icons.local_pizza, 'Pizza'),
  CategoryIconOption('lunch_dining', Icons.lunch_dining, 'Déjeuner'),
  CategoryIconOption('dinner_dining', Icons.dinner_dining, 'Dîner'),
  CategoryIconOption('brunch_dining', Icons.brunch_dining, 'Brunch'),
  CategoryIconOption('takeout_dining', Icons.takeout_dining, 'À emporter'),
  CategoryIconOption('delivery_dining', Icons.delivery_dining, 'Livraison'),
  CategoryIconOption('ramen_dining', Icons.ramen_dining, 'Ramen'),
  CategoryIconOption('rice_bowl', Icons.rice_bowl, 'Riz & nouilles'),
  CategoryIconOption('set_meal', Icons.set_meal, 'Poisson & riz'),
  CategoryIconOption('soup_kitchen', Icons.soup_kitchen, 'Soupe'),
  CategoryIconOption('local_dining', Icons.local_dining, 'Couverts'),
  // ── Boulangerie & sucré ──────────────────────────────────────────────
  CategoryIconOption('bakery_dining', Icons.bakery_dining, 'Boulangerie'),
  CategoryIconOption('cake', Icons.cake, 'Gâteau'),
  CategoryIconOption('cookie', Icons.cookie, 'Biscuit'),
  CategoryIconOption('icecream', Icons.icecream, 'Glace'),
  // ── Épicerie & frais ─────────────────────────────────────────────────
  CategoryIconOption(
      'local_grocery_store', Icons.local_grocery_store, 'Épicerie'),
  CategoryIconOption('shopping_basket', Icons.shopping_basket, 'Panier'),
  CategoryIconOption('grain', Icons.grain, 'Céréales'),
  CategoryIconOption('egg', Icons.egg, 'Œufs'),
  CategoryIconOption('agriculture', Icons.agriculture, 'Fermier'),
  CategoryIconOption('eco', Icons.eco, 'Bio'),
  CategoryIconOption('grass', Icons.grass, 'Herbes fraîches'),
  // ── Divers ───────────────────────────────────────────────────────────
  CategoryIconOption('whatshot', Icons.whatshot, 'Épicé'),
  CategoryIconOption(
      'local_fire_department', Icons.local_fire_department, 'Grillé'),
  CategoryIconOption('restaurant_menu', Icons.restaurant_menu, 'Menu'),
  CategoryIconOption('menu_book', Icons.menu_book, 'Carte'),
  CategoryIconOption('star', Icons.star, 'Spécialité'),
  CategoryIconOption('percent', Icons.percent, 'Promotion'),
  CategoryIconOption('storefront', Icons.storefront, 'Boutique'),
  CategoryIconOption('category', Icons.category, 'Autre'),
];

final Map<String, IconData> _iconsByKey = {
  for (final option in kCategoryIcons) option.key: option.icon,
};

/// The icon for a stored key — unknown/missing keys (old data, a
/// deleted palette entry) fall back to the generic glyph so a pill can
/// never render empty.
IconData categoryIconForKey(String? key) =>
    (key != null ? _iconsByKey[key] : null) ?? Icons.category;

/// The picker grid used in the category dialog. A Wrap (not GridView)
/// so it lays out inside the dialog's own vertical scroll — as many
/// chips per row as the width allows, 3 on a phone, 6+ on a PC.
class CategoryIconPicker extends StatelessWidget {
  final String value;
  final ValueChanged<String> onSelected;

  const CategoryIconPicker({
    super.key,
    required this.value,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: AppSpacing.space2,
      runSpacing: AppSpacing.space2,
      children: [
        for (final option in kCategoryIcons)
          _IconChip(
            option: option,
            selected: value == option.key,
            onTap: () => onSelected(option.key),
          ),
      ],
    );
  }
}

class _IconChip extends StatelessWidget {
  final CategoryIconOption option;
  final bool selected;
  final VoidCallback onTap;

  const _IconChip({
    required this.option,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      key: Key('category-icon-${option.key}'),
      onTap: onTap,
      borderRadius: AppRadius.rMd,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        width: 64,
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.primary.withValues(alpha: 0.12)
              : AppColors.surface1,
          borderRadius: AppRadius.rMd,
          border: Border.all(
            color: selected ? AppColors.primary : AppColors.surface3,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              option.icon,
              size: 22,
              color: selected ? AppColors.primary : AppColors.ink3,
            ),
            const SizedBox(height: 4),
            Text(
              option.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 9,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? AppColors.primary : AppColors.ink3,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
