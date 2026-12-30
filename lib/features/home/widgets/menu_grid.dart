import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../absen/absen_page.dart';
import '../../absen/pages/attendance_request_page.dart';
import '../../absen/pages/titik_absen_page.dart';
import '../../dashboard/dashboard_page.dart';
import '../../pengajuan/cuti_list_page.dart';
import '../../pengajuan/ijin_list_page.dart';
import 'menu_icon.dart';

const _menuLabelFontSize = 12.0;

enum MenuCategory {
  attendance('Kehadiran'),
  permission('Perijinan'),
  performance('Kinerja');

  const MenuCategory(this.label);

  final String label;
}

enum HomeMenu {
  attendance(
    label: 'Absen',
    icon: MenuGlyph.attendance,
    category: MenuCategory.attendance,
    destination: AbsenPage(),
  ),
  attendanceLocations(
    label: 'Titik Absen',
    icon: MenuGlyph.location,
    category: MenuCategory.attendance,
    destination: TitikAbsenPage(),
  ),
  attendanceCorrection(
    label: 'Telat',
    icon: MenuGlyph.late,
    category: MenuCategory.permission,
    destination: AttendanceRequestPage(),
  ),
  permission(
    label: 'Ijin',
    icon: MenuGlyph.permission,
    category: MenuCategory.permission,
    destination: IjinListPage(),
  ),
  businessTrip(
    label: 'Dinas',
    icon: MenuGlyph.trip,
    category: MenuCategory.permission,
    destination: IjinListPage(
      title: 'Daftar Dinas',
      permissionType: 'dinas',
      excludeTypes: [],
      formType: 'Dinas',
    ),
  ),
  leave(
    label: 'Cuti',
    icon: MenuGlyph.leave,
    category: MenuCategory.permission,
    destination: CutiListPage(),
  ),
  performance(
    label: 'My KPI',
    icon: MenuGlyph.performance,
    category: MenuCategory.performance,
    destination: DashboardPage(),
  );

  const HomeMenu({
    required this.label,
    required this.icon,
    required this.category,
    required this.destination,
  });

  final String label;
  final MenuGlyph icon;
  final MenuCategory category;
  final Widget destination;
}

class MenuGrid extends StatelessWidget {
  const MenuGrid({super.key, required this.menus, this.onShowAll});

  final List<HomeMenu> menus;
  final VoidCallback? onShowAll;

  @override
  Widget build(BuildContext context) {
    const spacing = 8.0;
    final labelSize = MediaQuery.textScalerOf(
      context,
    ).scale(_menuLabelFontSize);

    return LayoutBuilder(
      builder: (context, constraints) {
        final minTileWidth = 40 + labelSize * 2;
        final columns =
            ((constraints.maxWidth + spacing) / (minTileWidth + spacing))
                .floor()
                .clamp(1, 4);

        return GridView.count(
          primary: false,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          crossAxisCount: columns,
          crossAxisSpacing: spacing,
          mainAxisSpacing: spacing,
          mainAxisExtent: 67 + labelSize * 2.6,
          children: [
            for (final menu in menus)
              _MenuTile(
                label: menu.label,
                icon: menu.icon,
                onTap: () => Navigator.of(context).push<void>(
                  MaterialPageRoute(builder: (_) => menu.destination),
                ),
              ),
            if (onShowAll case final showAll?)
              _MenuTile(label: 'Lainnya', icon: MenuGlyph.more, onTap: showAll),
          ],
        );
      },
    );
  }
}

class _MenuTile extends StatelessWidget {
  const _MenuTile({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final MenuGlyph icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Text(
      label,
      textAlign: TextAlign.center,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        color: AppColors.textPrimary,
        fontSize: _menuLabelFontSize,
        fontWeight: FontWeight.w600,
        height: 1.25,
      ),
    );
    return Semantics(
      button: true,
      child: Material(
        color: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: AppColors.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 8),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                MenuIcon(icon),
                const SizedBox(height: 6),
                // Satu kata tidak dipenggal di layar kecil atau huruf besar, tetapi mengecil.
                if (label.contains(' ')) text else FittedBox(fit: BoxFit.scaleDown, child: text),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
