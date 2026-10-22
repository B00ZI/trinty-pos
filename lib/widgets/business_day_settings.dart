import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/store_config.dart';
import '../objectbox.dart';
import '../service/business_day_helper.dart';
import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import 'settings_shell.dart';

/// Business-day settings (P19/P27).
///
/// Instead of asking the owner for a raw "reset time" (plus an "end
/// time" that nothing ever read — P27), ask the two questions every
/// shop can answer: when do you OPEN and when do you CLOSE? The app
/// calculates the reset itself — the middle of the closed hours — so
/// a day's work always lands in one business day, even when the
/// opening hour is random ("some days 16h, some days 20h").
///
/// "Standard" (reset at midnight) stays the default: shops that never
/// open this screen behave exactly like before (StoreConfig defaults).
/// The boundary is stored in the existing dayStart fields — no schema
/// change. The owner's two answers live in SharedPreferences (UI
/// memory only); the dead dayEnd fields are never touched again.
///
/// P66: the two hours are asked as plain whole-hour dropdown lists
/// (07:00, 08:00 … 23:00) instead of the Material clock picker — the
/// owner found the clock "complicated" and these two numbers only feed
/// the reset calculation, so half-hours bought nothing. A stored
/// minute from the old picker is simply rounded down to the hour.
class BusinessDaySettingsWidget extends StatefulWidget {
  final ObjectBox objectbox;

  const BusinessDaySettingsWidget({super.key, required this.objectbox});

  @override
  State<BusinessDaySettingsWidget> createState() =>
      _BusinessDaySettingsWidgetState();
}

class _BusinessDaySettingsWidgetState extends State<BusinessDaySettingsWidget> {
  static const _modeKey = 'biz_day_mode';
  static const _openHKey = 'biz_open_h';
  static const _openMKey = 'biz_open_m';
  static const _closeHKey = 'biz_close_h';
  static const _closeMKey = 'biz_close_m';

  late StoreConfig _config;
  bool _basedOnHours = false;
  // P66: whole hours only (a dropdown list), no clock widget.
  int _openHour = 8;
  int _closeHour = 20;

  @override
  void initState() {
    super.initState();
    _loadConfig();
  }

  Future<void> _loadConfig() async {
    final configs = widget.objectbox.storeConfigBox.getAll();
    _config = configs.isNotEmpty ? configs.first : StoreConfig();

    final prefs = await SharedPreferences.getInstance();
    final mode = prefs.getString(_modeKey);
    if (mode == null) {
      // First run after the upgrade: infer from the stored boundary —
      // anything other than midnight was set on the old start picker.
      _basedOnHours = _config.dayStartHour != 0 || _config.dayStartMinute != 0;
    } else {
      _basedOnHours = mode == 'hours';
    }
    // P66: minutes are dropped on purpose — a value saved by the old
    // clock picker (e.g. 09:30) is rounded down to 09:00.
    _openHour = prefs.getInt(_openHKey) ??
        (_basedOnHours ? _config.dayStartHour : 8);
    _closeHour = prefs.getInt(_closeHKey) ?? 20;
    if (_openHour < 0 || _openHour > 23) _openHour = 8;
    if (_closeHour < 0 || _closeHour > 23) _closeHour = 20;
    if (mounted) setState(() {});
  }

  /// The reset we would store for the current answers (middle of the
  /// closed hours).
  (int, int) get _reset => BusinessDayHelper.resetFromHours(
        openHour: _openHour,
        openMinute: 0,
        closeHour: _closeHour,
        closeMinute: 0,
      );

  String _format(int h, int m) =>
      '${h.toString().padLeft(2, '0')}h${m.toString().padLeft(2, '0')}';

  String _hourLabel(int hour) => '${hour.toString().padLeft(2, '0')}:00';

  Future<void> _saveConfig() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_modeKey, _basedOnHours ? 'hours' : 'standard');
    await prefs.setInt(_openHKey, _openHour);
    await prefs.setInt(_openMKey, 0);
    await prefs.setInt(_closeHKey, _closeHour);
    await prefs.setInt(_closeMKey, 0);

    if (_basedOnHours) {
      final reset = _reset;
      _config.dayStartHour = reset.$1;
      _config.dayStartMinute = reset.$2;
    } else {
      _config.dayStartHour = 0;
      _config.dayStartMinute = 0;
    }
    // P27: the old "end time" fields are intentionally left untouched —
    // nothing reads them, and no schema change (no codegen) is needed.
    widget.objectbox.storeConfigBox.put(_config);

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Horaires enregistrés avec succès')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final isMobile = screenWidth < 600;
    final pad = isMobile ? 12.0 : 24.0;
    final reset = _reset;

    return SingleChildScrollView(
      padding: EdgeInsets.all(pad),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SettingsSectionHeader(
            title: 'Horaires',
            subtitle: 'Quand ouvrez-vous et fermez-vous ?',
          ),
          const SizedBox(height: 16),
          SettingsCard(
            padding: EdgeInsets.all(isMobile ? 12 : 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
              _ModeTile(
                selected: !_basedOnHours,
                title: 'Jour standard',
                subtitle: 'La journée démarre à minuit (00h00)',
                onTap: () => setState(() => _basedOnHours = false),
              ),
              _ModeTile(
                selected: _basedOnHours,
                title: 'Basé sur mes horaires',
                subtitle: 'Le jour se réinitialise quand vous êtes fermé',
                onTap: () => setState(() => _basedOnHours = true),
              ),
              if (_basedOnHours) ...[
                // P66c (owner): breathe — the fields must not touch the
                // radio rows, and the labels read like small titles.
                const SizedBox(height: 16),
                const Divider(),
                const SizedBox(height: 20),
                // P66: two plain hour dropdowns (no clock widget).
                _HourField(
                  label: 'Heure d\'ouverture',
                  value: _openHour,
                  hourLabel: _hourLabel,
                  onChanged: (h) => setState(() => _openHour = h),
                ),
                const SizedBox(height: 24),
                _HourField(
                  label: 'Heure de fermeture',
                  value: _closeHour,
                  hourLabel: _hourLabel,
                  onChanged: (h) => setState(() => _closeHour = h),
                ),
                const SizedBox(height: 20),
                Container(
                  width: double.infinity,
                  padding: EdgeInsets.all(isMobile ? 12 : 16),
                  decoration: BoxDecoration(
                    color: AppColors.primaryLight,
                    borderRadius: AppRadius.rLg,
                    border: Border.all(
                        color: AppColors.primary.withValues(alpha: 0.3)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Votre journée démarre à '
                        '${_format(reset.$1, reset.$2)}',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Vos ventes de la journée restent toujours ensemble.',
                        style: TextStyle(color: AppColors.ink3, fontSize: 13),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'À régler une seule fois.',
                  style: TextStyle(color: AppColors.ink3, fontStyle: FontStyle.italic),
                ),
              ],
              SizedBox(height: isMobile ? 24 : 40),
              PrimaryActionButton(
                onPressed: _saveConfig,
                icon: Icons.save,
                label: 'Enregistrer les horaires',
                expanded: true,
              ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// P66 — one whole-hour dropdown (00:00 … 23:00): the "clear list of
/// times" the owner asked for, replacing the Material clock picker.
class _HourField extends StatelessWidget {
  final String label;
  final int value;
  final String Function(int) hourLabel;
  final ValueChanged<int> onChanged;

  const _HourField({
    required this.label,
    required this.value,
    required this.hourLabel,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<int>(
      initialValue: value,
      // P66b: teal everywhere — the chosen hour is the value, so it
      // wears the app's main colour like every other active element.
      style: const TextStyle(
        color: AppColors.primary,
        fontSize: 20,
        fontWeight: FontWeight.w700,
      ),
      icon: const Icon(Icons.keyboard_arrow_down_rounded,
          color: AppColors.primary),
      dropdownColor: AppColors.surface0,
      borderRadius: AppRadius.rLg,
      // P66c: no small fixed menu height — the list may use the whole
      // screen, so on a tablet a finger scrolls through all 24 hours in
      // one or two swipes instead of ten (touch scroll works by itself,
      // DropdownButtonFormField's menu is a normal scrollable list).
      menuMaxHeight: 560,
      decoration: InputDecoration(
        labelText: label,
        // P66c (owner): "make the title of the input begger" — the label
        // reads like a small section title, floated above the value.
        labelStyle: const TextStyle(
          color: AppColors.ink1,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
        floatingLabelStyle: const TextStyle(
          color: AppColors.primary,
          fontSize: 17,
          fontWeight: FontWeight.w700,
        ),
        prefixIcon: const Icon(Icons.schedule, color: AppColors.primary, size: 26),
        prefixIconConstraints: const BoxConstraints(minWidth: 52),
        // P66c: one clear touch target, well separated from its label.
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 22),
        filled: true,
        fillColor: AppColors.surface1,
        border: OutlineInputBorder(
          borderRadius: AppRadius.rLg,
          borderSide: const BorderSide(color: AppColors.surface3),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: AppRadius.rLg,
          borderSide: const BorderSide(color: AppColors.surface3),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: AppRadius.rLg,
          borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
        ),
      ),
      items: [
        for (var h = 0; h <= 23; h++)
          DropdownMenuItem(
            value: h,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  hourLabel(h),
                  style: TextStyle(
                    // The current choice stands out in teal; the rest
                    // stay plain so the list reads like a menu.
                    color: h == value ? AppColors.primary : AppColors.ink1,
                    fontWeight:
                        h == value ? FontWeight.w700 : FontWeight.w400,
                  ),
                ),
                if (h == value) ...[
                  const SizedBox(width: 8),
                  const Icon(Icons.check_circle, size: 18,
                      color: AppColors.primary),
                ],
              ],
            ),
          ),
      ],
      onChanged: (h) {
        if (h != null) onChanged(h);
      },
    );
  }
}

/// One selectable mode row (radio-style, no deprecated Radio API).
class _ModeTile extends StatelessWidget {
  final bool selected;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _ModeTile({
    required this.selected,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        selected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
        color: selected ? AppColors.primary : AppColors.ink3,
      ),
      title: Text(title),
      subtitle: Text(
        subtitle,
        style: Theme.of(context)
            .textTheme
            .bodySmall
            ?.copyWith(color: AppColors.ink3),
      ),
      onTap: onTap,
    );
  }
}
