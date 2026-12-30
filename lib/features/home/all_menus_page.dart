import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import 'widgets/menu_grid.dart';

class AllMenusPage extends StatefulWidget {
  const AllMenusPage({super.key});

  @override
  State<AllMenusPage> createState() => _AllMenusPageState();
}

class _AllMenusPageState extends State<AllMenusPage> {
  final _searchController = TextEditingController();
  MenuCategory? _selectedCategory;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _searchController.text.trim().toLowerCase();
    final menus = HomeMenu.values.where((menu) {
      return (_selectedCategory == null ||
              menu.category == _selectedCategory) &&
          menu.label.toLowerCase().contains(query);
    }).toList();

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        centerTitle: false,
        titleSpacing: 0,
        leading: BackButton(onPressed: () => Navigator.pop(context)),
        title: const Text(
          'Semua Menu',
          style: TextStyle(
            color: AppColors.textPrimary,
            fontSize: 20,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              padding: const EdgeInsets.symmetric(vertical: 16),
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: _buildSearchField(),
                ),
                const SizedBox(height: 8),
                _buildFilters(),
                const SizedBox(height: 12),
                if (menus.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16, vertical: 36),
                    child: Column(
                      children: [
                        CircleAvatar(
                          radius: 26,
                          backgroundColor: Color(0xFFEDF1F8),
                          foregroundColor: AppColors.primaryLight,
                          child: Icon(Icons.search_off_rounded, size: 25),
                        ),
                        SizedBox(height: 12),
                        Text(
                          'Menu tidak ditemukan',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: MenuGrid(menus: menus),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSearchField() {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(15),
      borderSide: const BorderSide(color: AppColors.border),
    );

    return TextField(
      controller: _searchController,
      onChanged: (_) => setState(() {}),
      textInputAction: TextInputAction.search,
      style: const TextStyle(fontSize: 14, color: AppColors.textPrimary),
      decoration: InputDecoration(
        hintText: 'Cari menu...',
        hintStyle: const TextStyle(
          fontSize: 14,
          color: AppColors.textSecondary,
        ),
        prefixIcon: const Icon(
          Icons.search_rounded,
          size: 22,
          color: AppColors.textSecondary,
        ),
        suffixIcon: _searchController.text.isEmpty
            ? null
            : IconButton(
                tooltip: 'Hapus pencarian',
                onPressed: () => setState(_searchController.clear),
                icon: const Icon(Icons.close_rounded, size: 20),
              ),
        contentPadding: const EdgeInsets.symmetric(vertical: 15),
        border: border,
        enabledBorder: border,
        focusedBorder: border.copyWith(
          borderSide: const BorderSide(color: AppColors.accent, width: 1.5),
        ),
        filled: true,
        fillColor: AppColors.surface,
      ),
    );
  }

  Widget _buildFilters() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        spacing: 8,
        children: [
          for (final category in [null, ...MenuCategory.values])
            ChoiceChip(
              label: Text(category?.label ?? 'Semua'),
              selected: _selectedCategory == category,
              onSelected: (_) => setState(() => _selectedCategory = category),
              showCheckmark: false,
              backgroundColor: AppColors.surface,
              selectedColor: AppColors.primary,
              labelStyle: TextStyle(
                color: _selectedCategory == category
                    ? Colors.white
                    : AppColors.textSecondary,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
              side: BorderSide(
                color: _selectedCategory == category
                    ? AppColors.primary
                    : AppColors.border,
              ),
              shape: const StadiumBorder(),
            ),
        ],
      ),
    );
  }
}
