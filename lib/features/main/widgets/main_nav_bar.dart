import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../home/widgets/garda_ai_sphere.dart';
import 'nav_icon.dart';

/// Menu bawah halaman utama: dua menu di tiap sisi dan Garda AI di tengah.
class MainNavBar extends StatelessWidget {
  const MainNavBar({super.key, required this.currentIndex, required this.onSelect, required this.onOpenAi});

  /// Indeks halaman di `MainPage`; indeks 2 milik Garda AI yang bukan halaman.
  final int currentIndex;
  final ValueChanged<int> onSelect;
  final VoidCallback onOpenAi;

  /// Jarak dari tepi bawah layar. Garis gestur iPhone (34) dan Android (16–24) tipis,
  /// jadi menu boleh turun mendekatinya. Tiga tombol Android (48) dihindari sepenuhnya.
  static double bottomGap(double inset) => inset >= 40 ? inset : max(8, inset * 0.55);

  @override
  Widget build(BuildContext context) {
    Widget page(int index, NavGlyph glyph, String label) => Expanded(
          child: _NavItem(
            label: label,
            selected: currentIndex == index,
            onTap: () => onSelect(index),
            child: NavIcon(glyph, active: currentIndex == index),
          ),
        );

    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        boxShadow: [
          BoxShadow(color: AppColors.primary.withValues(alpha: 0.10), blurRadius: 18, offset: const Offset(0, -4)),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Padding(
          padding: EdgeInsets.only(bottom: bottomGap(MediaQuery.viewPaddingOf(context).bottom)),
          child: SafeArea(
            top: false,
            bottom: false,
            child: Center(
              heightFactor: 1,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560), // tablet dan layar mendatar
                child: MediaQuery.withClampedTextScaling(
                  maxScaleFactor: 1.3,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Row(
                      children: [
                        page(0, NavGlyph.home, 'Home'),
                        page(1, NavGlyph.performance, 'My KPI'),
                        Expanded(
                          child: _NavItem(
                            label: 'Garda AI',
                            onTap: onOpenAi,
                            child: OverflowBox(
                              maxWidth: 80,
                              maxHeight: 80,
                              child: Transform.translate(
                                offset: const Offset(0, -11),
                                child: const GardaAiSphere(size: 42),
                              ),
                            ),
                          ),
                        ),
                        page(3, NavGlyph.history, 'Riwayat'),
                        page(4, NavGlyph.profile, 'Profil'),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({required this.label, required this.onTap, required this.child, this.selected = false});

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: InkResponse(
        onTap: onTap,
        radius: 40,
        child: Padding(
          padding: const EdgeInsets.only(top: 9, bottom: 2),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOut,
                width: 54,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: selected ? 0.09 : 0),
                  borderRadius: BorderRadius.circular(17),
                ),
                child: child,
              ),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.2,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected ? AppColors.primary : AppColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
