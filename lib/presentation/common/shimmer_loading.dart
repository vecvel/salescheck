import 'package:flutter/material.dart';
import 'package:shimmer/shimmer.dart';
import '../../core/theme/colors.dart';

/// A single shimmering placeholder block. Base and highlight come from the
/// palette so it follows light and dark mode.
class ShimmerLoading extends StatelessWidget {
  final double width;
  final double height;
  final double borderRadius;

  const ShimmerLoading({
    super.key,
    required this.width,
    required this.height,
    this.borderRadius = 8.0,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Shimmer.fromColors(
      baseColor: p.fieldOnPage,
      highlightColor: p.card,
      child: Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: p.fieldOnPage,
          borderRadius: BorderRadius.circular(borderRadius),
        ),
      ),
    );
  }
}

/// Loading placeholder shaped like the home page: a summary card, a row of
/// three filter chips and a grouped list card.
class SalesListShimmer extends StatelessWidget {
  const SalesListShimmer({super.key});

  static const int _rowCount = 5;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : MediaQuery.of(context).size.width;
        final inner = (width - 64).clamp(0.0, double.infinity);

        return ListView(
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          children: [
            // Summary card
            Container(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
              decoration: BoxDecoration(
                color: p.card,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ShimmerLoading(
                    width: inner * 0.35,
                    height: 12,
                    borderRadius: 6,
                  ),
                  const SizedBox(height: 8),
                  ShimmerLoading(
                    width: inner * 0.55,
                    height: 28,
                    borderRadius: 8,
                  ),
                  const SizedBox(height: 12),
                  Container(height: 1, color: p.separator),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      for (int i = 0; i < 3; i++)
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              ShimmerLoading(
                                width: inner * 0.16,
                                height: 10,
                                borderRadius: 5,
                              ),
                              const SizedBox(height: 6),
                              ShimmerLoading(
                                width: inner * 0.22,
                                height: 16,
                                borderRadius: 6,
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            // Filter chips
            Row(
              children: [
                for (int i = 0; i < 3; i++) ...[
                  const Expanded(
                    child: ShimmerLoading(
                      width: double.infinity,
                      height: 36,
                      borderRadius: 11,
                    ),
                  ),
                  if (i < 2) const SizedBox(width: 8),
                ],
              ],
            ),
            const SizedBox(height: 8),
            // Grouped list card
            Container(
              decoration: BoxDecoration(
                color: p.card,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Column(
                children: [
                  for (int i = 0; i < _rowCount; i++) ...[
                    _ShimmerRow(inner: inner),
                    if (i < _rowCount - 1)
                      Padding(
                        padding: EdgeInsets.zero,
                        child: Container(height: 1, color: p.separator),
                      ),
                  ],
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _ShimmerRow extends StatelessWidget {
  final double inner;

  const _ShimmerRow({required this.inner});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          const ShimmerLoading(width: 36, height: 36, borderRadius: 10),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ShimmerLoading(
                  width: inner * 0.45,
                  height: 14,
                  borderRadius: 6,
                ),
                const SizedBox(height: 6),
                ShimmerLoading(
                  width: inner * 0.28,
                  height: 11,
                  borderRadius: 5,
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          const Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              ShimmerLoading(width: 64, height: 14, borderRadius: 6),
              SizedBox(height: 6),
              ShimmerLoading(width: 40, height: 11, borderRadius: 5),
            ],
          ),
        ],
      ),
    );
  }
}
