import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';

/// P65 — the one layout kit every Settings section shares.
///
/// Before this, the 7 sections had 5 different title styles, 4 different
/// paddings and each section invented its own header row. The kit makes
/// every section look like the same family: one header (title +
/// optional subtitle + optional trailing action), one card, one padding.
class SettingsSectionHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? trailing;

  const SettingsSectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final titleStyle = Theme.of(context).textTheme.titleLarge?.copyWith(
          fontWeight: FontWeight.w700,
          color: AppColors.ink0,
        );
    final subtitleStyle = Theme.of(context).textTheme.bodySmall?.copyWith(
          color: AppColors.ink3,
        );

    final texts = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(title, style: titleStyle, overflow: TextOverflow.ellipsis),
        if (subtitle != null) ...[
          const SizedBox(height: 2),
          Text(subtitle!, style: subtitleStyle, overflow: TextOverflow.ellipsis),
        ],
      ],
    );

    if (trailing == null) return texts;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: texts),
        SizedBox(width: AppSpacing.space4),
        trailing!,
      ],
    );
  }
}

/// P65 — the one card style of Settings (white, thin border, rLg).
class SettingsCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;

  const SettingsCard({super.key, required this.child, this.padding});

  @override
  Widget build(BuildContext context) {
    return Card(
      color: AppColors.surface0,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.rLg,
        side: const BorderSide(color: AppColors.surface3),
      ),
      child: Padding(
        padding: padding ?? const EdgeInsets.all(AppSpacing.space5),
        child: child,
      ),
    );
  }
}

/// P65 — the one primary button style (teal, the app's main color).
/// Anything that used to be yellow now uses this.
class PrimaryActionButton extends StatelessWidget {
  final VoidCallback? onPressed;
  final IconData? icon;
  final String label;
  final bool expanded;

  const PrimaryActionButton({
    super.key,
    required this.onPressed,
    required this.label,
    this.icon,
    this.expanded = false,
  });

  @override
  Widget build(BuildContext context) {
    final button = ElevatedButton.icon(
      onPressed: onPressed,
      icon: Icon(icon ?? Icons.check, size: 18),
      label: Text(label),
      style: ElevatedButton.styleFrom(
        backgroundColor: AppColors.primary,
        foregroundColor: AppColors.surface0,
      ),
    );
    if (expanded) {
      return SizedBox(width: double.infinity, child: button);
    }
    return button;
  }
}

/// P65 — standard outer padding of a section (tighter on phones).
EdgeInsetsGeometry settingsPadding(BuildContext context) {
  final isMobile = MediaQuery.of(context).size.width < 600;
  return EdgeInsets.all(isMobile ? AppSpacing.space3 : AppSpacing.space6);
}
