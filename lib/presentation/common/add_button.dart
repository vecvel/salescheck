import 'package:flutter/material.dart';

import '../../core/layout/adaptive.dart';
import '../../core/theme/app_icons.dart';
import '../../core/theme/colors.dart';

/// The round-cornered "+" that adds a sale, customer, product, purchase or
/// expense.
class AddButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const AddButton({super.key, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            color: p.accentDeep,
            borderRadius: BorderRadius.circular(18),
          ),
          child: AppIcon(AppIcons.plus, color: p.onAccent, size: 28),
        ),
      ),
    );
  }
}

/// Floats [child] (an [AddButton]) at the bottom right of the enclosing
/// [Stack]: 16 in on phones, 24 on tablets, and above the phone tab bar on
/// tab screens ([aboveTabBar]).
class AddButtonSlot extends StatelessWidget {
  final Widget child;
  final bool aboveTabBar;

  const AddButtonSlot({
    super.key,
    required this.child,
    this.aboveTabBar = false,
  });

  /// Height of the phone tab bar's buttons, which the slot stays above.
  static const double _tabBar = 74;

  @override
  Widget build(BuildContext context) {
    final tablet = Adaptive.isTablet(context);
    final margin = tablet ? 24.0 : 16.0;
    final bar = aboveTabBar && !tablet ? _tabBar : 0.0;
    return Positioned(
      right: margin,
      bottom: MediaQuery.paddingOf(context).bottom + margin + bar,
      child: child,
    );
  }
}
