import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:Easify/models/product.dart';
import 'package:Easify/models/category.dart';
import 'package:objectbox/objectbox.dart';
import 'package:Easify/widgets/category_card.dart';
import 'package:Easify/widgets/product_card.dart';
import 'package:Easify/widgets/category_icons.dart';
import 'package:image_picker/image_picker.dart';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as path;
import 'package:file_picker/file_picker.dart' as fp;
import 'package:share_plus/share_plus.dart';
import 'package:Easify/service/data_backup_service.dart';
import 'package:Easify/service/money_parser.dart';
import 'package:Easify/service/input_rules.dart';
import 'package:Easify/service/category_service.dart';
import 'package:Easify/providers/dashboard_provider.dart';
import 'package:Easify/providers/product_provider.dart';
import 'package:Easify/widgets/admin_pin_dialog.dart';
import 'package:Easify/theme/app_colors.dart';
import 'package:Easify/theme/app_spacing.dart';
import 'package:Easify/theme/app_radius.dart';
import 'package:Easify/theme/app_shadows.dart';

class ManagementScreen extends ConsumerStatefulWidget {
  // P68: false when embedded in AppShell; true (default) when pushed.
  final bool showBackButton;
  const ManagementScreen({super.key, this.showBackButton = true});

  @override
  ConsumerState<ManagementScreen> createState() => _ManagementScreenState();
}

class _ManagementScreenState extends ConsumerState<ManagementScreen> {
  int _currentIndex = 0;
  late final DataBackupService _backupService;

  @override
  void initState() {
    super.initState();
    _backupService = DataBackupService(ref.read(objectBoxProvider));
  }

  /// P26: which slices of the shop the owner can tick in the export dialog.
  static const Map<String, String> _sectionLabels = {
    'catalogue': 'Produits & catégories',
    'orders': 'Commandes & tickets',
    'users': 'Utilisateurs',
    'expenses': 'Dépenses',
    'funds': 'Fond de caisse',
    'games': 'Jeux & parties',
    'settings': 'Réglages boutique & imprimantes',
  };

  static const Map<String, String> _countLabels = {
    'orders': 'commandes',
    'products': 'produits',
    'categories': 'catégories',
    'users': 'utilisateurs',
    'expenses': 'dépenses',
    'funds': 'fonds de caisse',
    'gameSessions': 'parties de jeu',
    'gamePosts': 'postes de jeu',
    'partyTiers': 'paliers',
    'printerConfigs': 'configs imprimante',
    'settings': 'réglages boutique',
  };

  /// One button (P26) → this dialog with the two actions.
  void _showBackupDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface0,
        shape: RoundedRectangleBorder(borderRadius: AppRadius.rLg),
        title: const Text('Sauvegarde'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Que voulez-vous faire ?',
              style: TextStyle(fontSize: 13, color: AppColors.ink3),
            ),
            SizedBox(height: AppSpacing.space4),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: AppColors.surface0,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
                icon: const Icon(Icons.file_upload_outlined, size: 20),
                label: const Text('Exporter'),
                onPressed: () {
                  Navigator.pop(ctx);
                  _showExportOptions();
                },
              ),
            ),
            SizedBox(height: AppSpacing.space3),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.primary,
                  side: const BorderSide(color: AppColors.primary),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
                icon: const Icon(Icons.file_download_outlined, size: 20),
                label: const Text('Importer'),
                onPressed: () {
                  Navigator.pop(ctx);
                  _importData();
                },
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Fermer'),
          ),
        ],
      ),
    );
  }

  /// "Que voulez-vous exporter ?" — everything (recommended) or a selection.
  void _showExportOptions() {
    final selected = <String, bool>{
      for (final key in _sectionLabels.keys) key: true,
    };

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) {
          final all = selected.values.every((v) => v);
          return AlertDialog(
            backgroundColor: AppColors.surface0,
            shape: RoundedRectangleBorder(borderRadius: AppRadius.rLg),
            title: const Text('Que voulez-vous exporter ?'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CheckboxListTile(
                    value: all,
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    title: const Text('Tout (recommandé)',
                        style: TextStyle(fontWeight: FontWeight.w700)),
                    onChanged: (v) => setDialogState(() {
                      for (final key in _sectionLabels.keys) {
                        selected[key] = v ?? true;
                      }
                    }),
                  ),
                  const Divider(),
                  for (final entry in _sectionLabels.entries)
                    CheckboxListTile(
                      value: selected[entry.key],
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      title: Text(entry.value,
                          style: const TextStyle(fontSize: 13)),
                      onChanged: all
                          ? null
                          : (v) => setDialogState(
                              () => selected[entry.key] = v ?? false),
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Annuler'),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: AppColors.surface0,
                ),
                onPressed: () {
                  Navigator.pop(ctx);
                  _exportData(BackupSections.fromMap(selected));
                },
                child: const Text('Exporter la sélection'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _exportData(BackupSections sections) async {
    try {
      final jsonString = _backupService.exportData(sections: sections);
      final tempDir = await getTemporaryDirectory();
      final file = File(
          '${tempDir.path}/easify_backup_${DateTime.now().millisecondsSinceEpoch}.json');
      await file.writeAsString(jsonString);

      await Share.shareXFiles(
        [XFile(file.path)],
        subject: 'Sauvegarde Easify',
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Erreur export: $e')));
      }
    }
  }

  Future<void> _importData() async {
    try {
      final result = await fp.FilePicker.pickFiles(
        type: fp.FileType.custom,
        allowedExtensions: ['json'],
      );

      if (result == null || result.files.single.path == null) return;
      final file = File(result.files.single.path!);
      final jsonString = await file.readAsString();

      // P26: ask "what will be replaced?" BEFORE writing anything.
      final preview = _backupService.previewImport(jsonString);
      if (!mounted) return;
      final confirmed = await _confirmImport(preview);
      if (confirmed != true || !mounted) return;

      final importResult = _backupService.importData(jsonString);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Import réussi : ${_summaryCounts(importResult)}'),
            backgroundColor: AppColors.success,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('Erreur import: $e'),
            backgroundColor: AppColors.danger));
      }
    }
  }

  Future<bool?> _confirmImport(Map<String, int> preview) {
    final legacy = preview['legacy'] == 1;
    final lines = <String>[
      for (final e in preview.entries)
        if (e.key != 'legacy' && e.value > 0)
          '• ${e.value} ${_countLabels[e.key] ?? e.key}',
    ];
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface0,
        shape: RoundedRectangleBorder(borderRadius: AppRadius.rLg),
        title: const Text('Importer cette sauvegarde ?'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                legacy
                    ? 'Ancienne sauvegarde : produits et catégories uniquement.'
                    : 'Ce fichier contient :',
                style: const TextStyle(fontSize: 13, color: AppColors.ink2),
              ),
              if (!legacy && lines.isNotEmpty) ...[
                SizedBox(height: AppSpacing.space2),
                Text(lines.join('\n'),
                    style:
                        const TextStyle(fontSize: 13, color: AppColors.ink0)),
              ],
              SizedBox(height: AppSpacing.space4),
              const Text(
                'Ces données seront ajoutées ou remplacées dans la base. '
                'Les commandes et dépenses déjà présentes ne sont jamais '
                'écrasées. Cette action est irréversible.',
                style: TextStyle(fontSize: 12, color: AppColors.ink3),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.danger,
              foregroundColor: AppColors.surface0,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Importer'),
          ),
        ],
      ),
    );
  }

  String _summaryCounts(Map<String, int> counts) {
    final parts = <String>[
      for (final e in counts.entries)
        if (e.key != 'legacy' && e.value > 0)
          '${e.value} ${_countLabels[e.key] ?? e.key}',
    ];
    return parts.isEmpty ? 'rien à importer' : parts.join(', ');
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final isMobile = screenWidth < 600;

    return Scaffold(
      backgroundColor: AppColors.surface1,
      body: SafeArea(
        child: Column(
          children: [
            Container(
              padding: EdgeInsets.symmetric(
                horizontal: isMobile ? AppSpacing.space2 : AppSpacing.space4,
              ),
              decoration: const BoxDecoration(
                color: AppColors.surface0,
                border: Border(
                    bottom: BorderSide(color: AppColors.surface3, width: 1)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Row 1 (owner, 2026-10-26): the nav pair sits dead-
                  // CENTER of the top bar like real tabs; back on the
                  // left, the bare export icon on the right. No search
                  // field; row 2 (category filter cards / selection bar)
                  // is rendered by the section.
                  SizedBox(
                    height: 64,
                    child: Stack(
                      children: [
                        Center(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _buildTab(
                                  0, Icons.inventory_2_rounded, 'Produits'),
                              const SizedBox(width: AppSpacing.space2),
                              _buildTab(
                                  1, Icons.category_rounded, 'Catégories'),
                            ],
                          ),
                        ),
                        if (widget.showBackButton)
                          Positioned(
                            left: 0,
                            top: 0,
                            bottom: 0,
                            child: Center(
                              child: IconButton(
                                icon: const Icon(
                                    Icons.arrow_back_ios_new_rounded,
                                    size: 18),
                                color: AppColors.ink0,
                                onPressed: () => context.pop(),
                              ),
                            ),
                          ),
                        // P26: bare export icon → dialog with Exporter /
                        // Importer (owner: just the icon, as it always was).
                        Positioned(
                          right: 0,
                          top: 0,
                          bottom: 0,
                          child: Center(
                            child: IconButton(
                              icon: Icon(Icons.import_export_rounded,
                                  color: AppColors.primary,
                                  size: isMobile ? 20 : 24),
                              tooltip: 'Sauvegarde',
                              onPressed: _showBackupDialog,
                              padding:
                                  EdgeInsets.all(isMobile ? 8 : 12),
                              constraints: const BoxConstraints(),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: IndexedStack(
                index: _currentIndex,
                children: const [
                  ProductsListSection(),
                  CategoriesListSection(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// One big header TAB — icon => text, generously padded (owner,
  /// 2026-10-26: "keep the buttons to navigate big … like tabs").
  /// Active tab = solid teal with white content.
  Widget _buildTab(int index, IconData icon, String label) {
    final isSelected = _currentIndex == index;
    return InkWell(
      onTap: () => setState(() => _currentIndex = index),
      borderRadius: AppRadius.rMd,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.space4, vertical: AppSpacing.space2),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primary : AppColors.surface0,
          borderRadius: AppRadius.rMd,
          border: Border.all(
              color: isSelected ? AppColors.primary : AppColors.surface3),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon,
                size: 20, color: isSelected ? AppColors.surface0 : AppColors.ink2),
            const SizedBox(width: AppSpacing.space2),
            Text(
              label,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: isSelected ? AppColors.surface0 : AppColors.ink2,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ProductsListSection extends ConsumerStatefulWidget {
  const ProductsListSection({super.key});

  @override
  ConsumerState<ProductsListSection> createState() =>
      _ProductsListSectionState();
}

class _ProductsListSectionState extends ConsumerState<ProductsListSection> {
  late final Box<Product> _productBox;
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _priceController = TextEditingController();
  final _categoryController = TextEditingController();
  String? _selectedImagePath;
  final ImagePicker _picker = ImagePicker();

  // 2026-10-26: the row-2 category pill (null = Tous) + multi-select.
  // Tap = edit dialog, hold = multi-select — the old "hold = AppBar with
  // edit/delete" single-select mode is gone.
  String? _categoryFilter;
  bool _selectMode = false;
  final Set<int> _selectedIds = {};

  @override
  void initState() {
    super.initState();
    _productBox = ref.read(objectBoxProvider).store.box<Product>();
  }

  @override
  void dispose() {
    // P44: the product dialog fields must not outlive this section.
    _nameController.dispose();
    _priceController.dispose();
    _categoryController.dispose();
    super.dispose();
  }

  void _showProductDialog([Product? product]) {
    // P30: name must be unique (a duplicate name broke the category dropdown
    // and made backup-by-name ambiguous) — snapshot taken when the dialog opens.
    final existingNames =
        _productBox.getAll().map((p) => p.name).toList(growable: false);
    if (product != null) {
      _nameController.text = product.name;
      _priceController.text = product.price.toString();
      _categoryController.text = product.category ?? '';
      _selectedImagePath = product.imageUrl;
    } else {
      _nameController.clear();
      _priceController.clear();
      _categoryController.clear();
      _selectedImagePath = null;
    }

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(product == null ? 'Ajouter Produit' : 'Modifier Produit'),
          content: Form(
            key: _formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                      controller: _nameController,
                      decoration: const InputDecoration(labelText: 'Nom'),
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) return 'Nom requis';
                        // P30: never two products with the same name.
                        return InputRules.uniqueName(v, existingNames,
                            excluding: product?.name);
                      }),
                  SizedBox(height: AppSpacing.space4),
                  TextFormField(
                      controller: _priceController,
                      decoration: const InputDecoration(labelText: 'Prix'),
                      keyboardType: TextInputType.number,
                      // P30: 0 is allowed (free product), negative never.
                      validator: (v) => InputRules.nonNegativePrice(v ?? '')),
                  SizedBox(height: AppSpacing.space4),
                  DropdownButtonFormField<String>(
                    value: () {
                      final selected = _categoryController.text;
                      if (selected.isEmpty) return null;
                      if (selected == 'Extra') return selected;
                      // P59: only show a category that still exists — a
                      // deleted (or duplicated) category used to crash this
                      // dialog with a red assertion screen.
                      final exists = ref
                          .read(objectBoxProvider)
                          .store
                          .box<Category>()
                          .getAll()
                          .any((cat) => cat.name == selected);
                      return exists ? selected : null;
                    }(),
                    decoration: const InputDecoration(labelText: 'Catégorie'),
                    items: [
                      const DropdownMenuItem(
                          value: 'Extra', child: Text('Supplément')),
                      ...(() {
                        final cats = ref
                            .read(objectBoxProvider)
                            .store
                            .box<Category>()
                            .getAll();
                        cats.sort(
                            (a, b) => a.displayOrder.compareTo(b.displayOrder));
                        // P59: collapse duplicate names to a single entry —
                        // two categories with the same name crashed the list.
                        final seenNames = <String>{};
                        return cats
                            .where((cat) => seenNames.add(cat.name))
                            .map((cat) => DropdownMenuItem(
                                value: cat.name,
                                // P69: the icon travels with the name —
                                // picking a category is a glance now.
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(categoryIconForKey(cat.iconName),
                                        size: 16, color: AppColors.ink3),
                                    const SizedBox(width: 8),
                                    Text(cat.name),
                                  ],
                                )));
                      })(),
                    ],
                    onChanged: (v) => setDialogState(
                        () => _categoryController.text = v ?? ''),
                  ),
                  SizedBox(height: AppSpacing.space4),
                  _buildImagePicker(setDialogState),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Annuler')),
            ElevatedButton(
                onPressed: () {
                  if (_formKey.currentState!.validate()) {
                    final p = product ?? Product(name: '', price: 0);
                    p.name = _nameController.text.trim();
                    p.price = MoneyParser.parse(_priceController.text)!;
                    p.category = _categoryController.text.isNotEmpty
                        ? _categoryController.text
                        : null;
                    p.imageUrl = _selectedImagePath;
                    _productBox.put(p);
                    Navigator.pop(ctx);
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: AppColors.surface0,
                ),
                child: Text(product == null ? 'Ajouter' : 'Mettre à jour')),
          ],
        ),
      ),
    );
  }

  Widget _buildImagePicker(StateSetter setDialogState) {
    return GestureDetector(
      onTap: () async {
        final XFile? image =
            await _picker.pickImage(source: ImageSource.gallery);
        if (image != null) {
          final appDir = await getApplicationDocumentsDirectory();
          final fileName = path.basename(image.path);
          final localFile =
              await File(image.path).copy('${appDir.path}/$fileName');
          setDialogState(() => _selectedImagePath = localFile.path);
        }
      },
      child: Container(
        height: 100,
        width: double.infinity,
        decoration: BoxDecoration(
            border: Border.all(color: AppColors.ink5),
            borderRadius: AppRadius.rMd),
        child: _selectedImagePath != null
            ? Image.file(File(_selectedImagePath!), fit: BoxFit.cover)
            : const Icon(Icons.add_a_photo),
      ),
    );
  }

  /// Hold = enter multi-select with the held card already ticked
  /// (2026-10-26 — the old hold-to-edit AppBar mode is gone).
  void _enterSelect(Product product) {
    setState(() {
      _selectMode = true;
      _selectedIds
        ..clear()
        ..add(product.id);
    });
  }

  void _toggleSelect(Product product) {
    setState(() {
      if (!_selectedIds.remove(product.id)) _selectedIds.add(product.id);
      if (_selectedIds.isEmpty) _selectMode = false;
    });
  }

  /// Bulk delete — the P06 gate of the single delete, once for all.
  Future<void> _deleteSelected() async {
    final count = _selectedIds.length;
    if (count == 0) return;
    final isAdmin =
        await AdminPinDialog.verify(context, ref.read(objectBoxProvider));
    if (!mounted) return;
    if (!isAdmin) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content:
                Text('Suppression annulée : code administrateur requis')),
      );
      return;
    }
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Supprimer $count produit${count > 1 ? 's' : ''} ?'),
        content: Text(count == 1
            ? 'Voulez-vous vraiment supprimer ce produit ?'
            : 'Voulez-vous vraiment supprimer ces $count produits ?'),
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
    if (confirm == true) {
      _productBox.removeMany(_selectedIds.toList());
      if (mounted) {
        setState(() {
          _selectMode = false;
          _selectedIds.clear();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: StreamBuilder<List<Product>>(
        stream: _productBox
            .query()
            .watch(triggerImmediately: true)
            .map((q) => q.find()),
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final allProducts = snapshot.data!;

          // Commande-style sort: category order, then the product's own
          // displayOrder inside it (displayOrder alone collides across
          // categories).
          final categories =
              ref.watch(categoriesStreamProvider).valueOrNull ??
                  const <Category>[];
          final catOrder = <String, int>{
            for (var i = 0; i < categories.length; i++) categories[i].name: i,
          };
          final counts = <String, int>{};
          for (final p in allProducts) {
            final c = p.category;
            if (c != null) counts[c] = (counts[c] ?? 0) + 1;
          }

          var products = allProducts.toList()
            ..sort((a, b) {
              final ca = catOrder[a.category] ?? 9999;
              final cb = catOrder[b.category] ?? 9999;
              if (ca != cb) return ca.compareTo(cb);
              return a.displayOrder.compareTo(b.displayOrder);
            });
          if (_categoryFilter != null) {
            products =
                products.where((p) => p.category == _categoryFilter).toList();
          }

          return Column(
            children: [
              // Row 2: the selection bar while multi-select is open, the
              // category filter cards otherwise (owner, 2026-10-26: pills
              // squished the images too much to be useful).
              if (_selectMode)
                _SelectActionBar(
                  count: _selectedIds.length,
                  noun: 'produit',
                  onCancel: () => setState(() {
                    _selectMode = false;
                    _selectedIds.clear();
                  }),
                  onDelete: _deleteSelected,
                )
              else
                _buildCategoryFilters(categories, counts),
              Expanded(
                child: products.isEmpty
                    ? _buildEmptyState()
                    : LayoutBuilder(
                        builder: (context, constraints) {
                          var crossAxisCount =
                              (constraints.maxWidth / 150).floor();
                          if (crossAxisCount < 1) crossAxisCount = 1;
                          return GridView.builder(
                            padding: const EdgeInsets.all(AppSpacing.space3),
                            gridDelegate:
                                SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: crossAxisCount,
                              // 150-wide (owner, 2026-10-26: "a bit
                              // bigger" than the first 125 pass) — the
                              // photo, price and category line breathe.
                              childAspectRatio: 0.78,
                              crossAxisSpacing: AppSpacing.space2,
                              mainAxisSpacing: AppSpacing.space2,
                            ),
                            itemCount: products.length,
                            itemBuilder: (ctx, i) {
                              final product = products[i];
                              final selected =
                                  _selectedIds.contains(product.id);
                              return Stack(
                                key: ValueKey(product.id),
                                children: [
                                  ProductCard(
                                    title: product.name,
                                    price: product.price,
                                    imageUrl: product.imageUrl ?? '',
                                    category: product.category ?? '',
                                    selected: selected,
                                    compact: true,
                                    onAdd: () => _selectMode
                                        ? _toggleSelect(product)
                                        : _showProductDialog(product),
                                    onLongPress: () => _enterSelect(product),
                                  ),
                                  // The teal tick: the border alone is
                                  // hard to spot among many cards.
                                  if (selected)
                                    const Positioned(
                                      top: 6,
                                      left: 6,
                                      child: Icon(Icons.check_circle,
                                          size: 18,
                                          color: AppColors.primary),
                                    ),
                                ],
                              );
                            },
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
      // No FAB while ticking cards — it would sit on the selection bar.
      floatingActionButton: _selectMode
          ? null
          : FloatingActionButton(
              onPressed: () => _showProductDialog(),
              backgroundColor: AppColors.primary,
              child: const Icon(Icons.add, color: AppColors.surface0),
            ),
    );
  }

  /// Row 2 — category filter CARDS (owner, 2026-10-26: pills squished
  /// the images too much): [image] name + « N produits », teal when
  /// active. The strip sits TRANSPARENT on the main background — no
  /// white "row" — scrolls with mouse drag and draws no scrollbar.
  Widget _buildCategoryFilters(
      List<Category> categories, Map<String, int> counts) {
    final total = counts.values.fold<int>(0, (sum, c) => sum + c);
    return Padding(
      key: const Key('gestion-category-filters'),
      padding: const EdgeInsets.fromLTRB(AppSpacing.space3, AppSpacing.space2,
          AppSpacing.space3, AppSpacing.space3),
      child: ScrollConfiguration(
        behavior: _GestionPillScrollBehavior(),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _buildFilterCard(
                label: 'Tous',
                count: total,
                selected: _categoryFilter == null,
                imageUrl: '',
                icon: Icons.apps_rounded,
                onTap: () => setState(() => _categoryFilter = null),
              ),
              for (final cat in categories)
                _buildFilterCard(
                  label: cat.name,
                  count: counts[cat.name] ?? 0,
                  selected: _categoryFilter == cat.name,
                  imageUrl: cat.imageUrl ?? '',
                  icon: categoryIconForKey(cat.iconName),
                  onTap: () => setState(() => _categoryFilter = cat.name),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// One filter card: a 48px image, the name and the live count — big
  /// enough that a category photo is actually recognizable.
  Widget _buildFilterCard({
    required String label,
    required int count,
    required bool selected,
    required String imageUrl,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.only(right: AppSpacing.space2),
      child: GestureDetector(
        onTap: onTap,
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
                      style:
                          const TextStyle(fontSize: 11, color: AppColors.ink3),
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

  Widget _filterIconFallback(IconData icon, bool selected) {
    return ColoredBox(
      color: selected
          ? AppColors.primary.withValues(alpha: 0.15)
          : AppColors.surface2,
      child: Icon(icon,
          size: 24,
          color: selected ? AppColors.primary : AppColors.ink3),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.inventory_2_outlined,
              size: 40, color: AppColors.ink4),
          const SizedBox(height: AppSpacing.space2),
          Text(
            _categoryFilter != null
                ? 'Aucun produit dans cette catégorie'
                : 'Aucun produit. Ajoutez-en avec le +.',
            style: const TextStyle(fontSize: 13, color: AppColors.ink3),
          ),
        ],
      ),
    );
  }
}

class CategoriesListSection extends ConsumerStatefulWidget {
  const CategoriesListSection({super.key});

  @override
  ConsumerState<CategoriesListSection> createState() =>
      _CategoriesListSectionState();
}

class _CategoriesListSectionState extends ConsumerState<CategoriesListSection> {
  late final Box<Category> _categoryBox;
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  String? _selectedImagePath;
  // P69: the icon chosen in the dialog (defaults to the generic glyph).
  String _selectedIconKey = 'category';
  final ImagePicker _picker = ImagePicker();

  // 2026-10-26: tap = edit dialog, hold = multi-select → delete (the
  // card carries no delete icon anymore; selection IS the delete path).
  bool _selectMode = false;
  final Set<int> _selectedIds = {};

  @override
  void initState() {
    super.initState();
    _categoryBox = ref.read(objectBoxProvider).store.box<Category>();
  }

  @override
  void dispose() {
    // P44: the category dialog field must not outlive this section.
    _nameController.dispose();
    super.dispose();
  }

  void _showCategoryDialog([Category? cat]) {
    // P30: duplicate category names were the seed of the old red-screen
    // crash (P59) — never two categories with the same name.
    final existingNames =
        _categoryBox.getAll().map((c) => c.name).toList(growable: false);
    _nameController.text = cat?.name ?? '';
    _selectedImagePath = cat?.imageUrl;
    _selectedIconKey = cat?.iconName ?? 'category';
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title:
              Text(cat == null ? 'Nouvelle Catégorie' : 'Modifier Catégorie'),
          content: Form(
            key: _formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                      controller: _nameController,
                      decoration: const InputDecoration(labelText: 'Nom'),
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) return 'Requis';
                        return InputRules.uniqueName(v, existingNames,
                            excluding: cat?.name);
                      }),
                  SizedBox(height: AppSpacing.space4),
                  // P69: the category's own glyph — every category can
                  // look different now (the pills and the management
                  // grid both show it).
                  const Text(
                    'Icône',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.ink3,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.space2),
                  CategoryIconPicker(
                    value: _selectedIconKey,
                    onSelected: (key) =>
                        setDialogState(() => _selectedIconKey = key),
                  ),
                  SizedBox(height: AppSpacing.space4),
                  _buildImagePicker(setDialogState),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Annuler')),
            ElevatedButton(
                onPressed: () {
                  if (_formKey.currentState!.validate()) {
                    final store = ref.read(objectBoxProvider).store;
                    final newCat = Category(
                        id: cat?.id ?? 0,
                        name: _nameController.text.trim(),
                        imageUrl: _selectedImagePath,
                        iconName: _selectedIconKey,
                        // P21: editing keeps its place in the grid — the
                        // old dialog rebuilt the entity without
                        // displayOrder, so every edited category silently
                        // reset to 0 and jumped to the front.
                        displayOrder: cat?.displayOrder ??
                            CategoryService.nextDisplayOrder(store));
                    // P21: a rename carries its products along, or they
                    // stay tagged with the old name and become
                    // unreachable on the order screen.
                    CategoryService.putKeepingProducts(store, newCat,
                        oldName: cat?.name);
                    Navigator.pop(ctx);
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: AppColors.surface0,
                ),
                child: const Text('Enregistrer')),
          ],
        ),
      ),
    );
  }

  Widget _buildImagePicker(StateSetter setDialogState) {
    return GestureDetector(
      onTap: () async {
        final XFile? image =
            await _picker.pickImage(source: ImageSource.gallery);
        if (image != null) {
          final appDir = await getApplicationDocumentsDirectory();
          final fileName = path.basename(image.path);
          final localFile =
              await File(image.path).copy('${appDir.path}/$fileName');
          setDialogState(() => _selectedImagePath = localFile.path);
        }
      },
      child: Container(
        height: 100,
        width: double.infinity,
        decoration: BoxDecoration(
            border: Border.all(color: AppColors.ink5),
            borderRadius: AppRadius.rMd),
        child: _selectedImagePath != null
            ? Image.file(File(_selectedImagePath!), fit: BoxFit.cover)
            : const Icon(Icons.add_a_photo),
      ),
    );
  }

  /// Hold = enter multi-select with the held card already ticked
  /// (2026-10-26 — tap opens the edit dialog instead).
  void _enterSelect(Category c) {
    setState(() {
      _selectMode = true;
      _selectedIds
        ..clear()
        ..add(c.id);
    });
  }

  void _toggleSelect(Category c) {
    setState(() {
      if (!_selectedIds.remove(c.id)) _selectedIds.add(c.id);
      if (_selectedIds.isEmpty) _selectMode = false;
    });
  }

  /// Bulk delete — the P21 guard runs FIRST (a used category is refused
  /// before any PIN prompt, exactly like the old single-card delete did),
  /// then one PIN + one confirm for all the empty ones.
  Future<void> _deleteSelected() async {
    final store = ref.read(objectBoxProvider).store;
    final chosen =
        _categoryBox.getAll().where((c) => _selectedIds.contains(c.id));
    final messages = <String>[];
    for (final c in chosen) {
      final used = CategoryService.usageCount(store, c.name);
      if (used > 0) {
        messages.add(used == 1
            ? '« ${c.name} » : 1 produit l\'utilise encore — changez sa catégorie d\'abord.'
            : '« ${c.name} » : $used produits l\'utilisent encore — changez-leur de catégorie d\'abord.');
      }
    }
    if (messages.isNotEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(messages.join('\n'))));
      return;
    }
    final count = _selectedIds.length;
    if (count == 0) return;
    final isAdmin =
        await AdminPinDialog.verify(context, ref.read(objectBoxProvider));
    if (!mounted) return;
    if (!isAdmin) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content:
                Text('Suppression annulée : code administrateur requis')),
      );
      return;
    }
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Supprimer $count catégorie${count > 1 ? 's' : ''} ?'),
        content: Text(count == 1
            ? 'Voulez-vous vraiment supprimer cette catégorie ?'
            : 'Voulez-vous vraiment supprimer ces $count catégories vides ?'),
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
    if (confirm == true) {
      _categoryBox.removeMany(_selectedIds.toList());
      if (mounted) {
        setState(() {
          _selectMode = false;
          _selectedIds.clear();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // Live « N produits » per category (P21 name link) — the counts
    // follow the product grid (owner, 2026-10-26).
    final products =
        ref.watch(productsStreamProvider).valueOrNull ?? const <Product>[];
    final counts = <String, int>{};
    for (final p in products) {
      final c = p.category;
      if (c != null) counts[c] = (counts[c] ?? 0) + 1;
    }

    return Scaffold(
      body: StreamBuilder<List<Category>>(
        stream: _categoryBox
            .query()
            .watch(triggerImmediately: true)
            .map((q) => q.find()),
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final categories = snapshot.data!.toList()
            ..sort((a, b) => a.displayOrder.compareTo(b.displayOrder));

          return Column(
            children: [
              if (_selectMode)
                _SelectActionBar(
                  count: _selectedIds.length,
                  noun: 'catégorie',
                  feminine: true,
                  onCancel: () => setState(() {
                    _selectMode = false;
                    _selectedIds.clear();
                  }),
                  onDelete: _deleteSelected,
                ),
              Expanded(
                child: categories.isEmpty
                    ? _buildEmptyState()
                    : LayoutBuilder(
                        builder: (context, constraints) {
                          var crossAxisCount =
                              (constraints.maxWidth / 160).floor();
                          if (crossAxisCount < 1) crossAxisCount = 1;
                          return GridView.builder(
                            padding: const EdgeInsets.all(AppSpacing.space3),
                            gridDelegate:
                                SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: crossAxisCount,
                              // Big image cards, trimmed a notch (owner,
                              // 2026-10-26, third pass: "slightly
                              // smaller") — the photo stays readable.
                              childAspectRatio: 0.75,
                              crossAxisSpacing: AppSpacing.space2,
                              mainAxisSpacing: AppSpacing.space2,
                            ),
                            itemCount: categories.length,
                            itemBuilder: (ctx, i) {
                              final c = categories[i];
                              final selected = _selectedIds.contains(c.id);
                              return Stack(
                                key: ValueKey(c.id),
                                children: [
                                  CategoryCard(
                                    title: c.name,
                                    imageUrl: c.imageUrl ?? '',
                                    icon: categoryIconForKey(c.iconName),
                                    productCount: counts[c.name] ?? 0,
                                    onTap: () => _selectMode
                                        ? _toggleSelect(c)
                                        : _showCategoryDialog(c),
                                    onLongPress: () => _enterSelect(c),
                                  ),
                                  // The teal tick: the selection needs a
                                  // signal beyond the bar counter.
                                  if (selected)
                                    const Positioned(
                                      top: 6,
                                      left: 6,
                                      child: Icon(Icons.check_circle,
                                          size: 18,
                                          color: AppColors.primary),
                                    ),
                                ],
                              );
                            },
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
      floatingActionButton: _selectMode
          ? null
          : FloatingActionButton(
              onPressed: () => _showCategoryDialog(),
              backgroundColor: AppColors.primary,
              child: const Icon(Icons.add, color: AppColors.surface0),
            ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.category_outlined, size: 40, color: AppColors.ink4),
          const SizedBox(height: AppSpacing.space2),
          const Text(
            'Aucune catégorie. Ajoutez-en avec le +.',
            style: TextStyle(fontSize: 13, color: AppColors.ink3),
          ),
        ],
      ),
    );
  }
}

/// Row 2 while multi-select is open (owner, 2026-10-26): [✕] count …
/// [Supprimer] — it replaces the pills / reorder row in both sections.
class _SelectActionBar extends StatelessWidget {
  final int count;

  /// 'produit' / 'catégorie' — [feminine] shapes the adjectives.
  final String noun;
  final bool feminine;

  final VoidCallback onCancel;
  final VoidCallback onDelete;

  const _SelectActionBar({
    required this.count,
    required this.noun,
    this.feminine = false,
    required this.onCancel,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final plural = count > 1;
    return Container(
      padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.space3, vertical: AppSpacing.space2),
      decoration: const BoxDecoration(
        color: AppColors.primaryLight,
        border: Border(bottom: BorderSide(color: AppColors.surface3)),
      ),
      child: Row(
        children: [
          GestureDetector(
            key: const Key('gestion-select-cancel'),
            onTap: onCancel,
            child: const Padding(
              padding: EdgeInsets.all(6),
              child:
                  Icon(Icons.close_rounded, size: 18, color: AppColors.ink2),
            ),
          ),
          const SizedBox(width: AppSpacing.space2),
          Expanded(
            child: Text(
              '$count $noun${plural ? 's' : ''} '
                  'sélectionné${feminine && plural ? 'es' : feminine ? 'e' : plural ? 's' : ''}',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.ink0,
              ),
            ),
          ),
          GestureDetector(
            key: const Key('gestion-select-delete'),
            onTap: onDelete,
            child: Container(
              padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.space3, vertical: AppSpacing.space2),
              decoration: BoxDecoration(
                color: AppColors.danger,
                borderRadius: AppRadius.rMd,
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.delete_outline_rounded,
                      size: 16, color: AppColors.surface0),
                  SizedBox(width: 6),
                  Text(
                    'Supprimer',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppColors.surface0,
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
}

/// The gestion pill rows: a mouse drag pans them (the stock behavior
/// leaves mice out of dragDevices) and no scrollbar is drawn — the same
/// behaviour as the Commande pill row (owner, 2026-10-26).
class _GestionPillScrollBehavior extends ScrollBehavior {
  @override
  Set<PointerDeviceKind> get dragDevices => <PointerDeviceKind>{
        ...super.dragDevices,
        PointerDeviceKind.mouse,
      };

  @override
  Widget buildScrollbar(
      BuildContext context, Widget child, ScrollableDetails details) {
    return child;
  }
}
