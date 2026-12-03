import 'dart:io';

import 'package:flutter/material.dart';

import '../../../core/theme/app_icons.dart';
import '../../../core/theme/colors.dart';
import '../../../core/utils/currency_utils.dart';
import '../../../domain/entities/sale_entity.dart';
import 'sale_detail_sheet.dart';

/// One sale in a list (Home, a customer's sales): status or photo, name,
/// subtitle, amount and profit, and a reminder button for pay-later sales.
class SaleRow extends StatelessWidget {
  final SaleEntity sale;
  final String subtitle;
  final VoidCallback onTap;
  final VoidCallback onRemind;

  const SaleRow({
    super.key,
    required this.sale,
    required this.subtitle,
    required this.onTap,
    required this.onRemind,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final isPayLater = sale.status == 'pay later';
    final hasImage = sale.images != null && sale.images!.isNotEmpty;
    final statusColor = isPayLater ? palette.warning : palette.success;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
        child: Row(
          children: [
            // Leading tile shows payment status; a photo replaces it when attached.
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: palette.statusFill(statusColor, palette.card),
                borderRadius: BorderRadius.circular(10),
              ),
              clipBehavior: Clip.antiAlias,
              child: hasImage
                  ? Image.file(File(sale.images!.first), fit: BoxFit.cover)
                  : AppIcon(
                      isPayLater ? AppIcons.later : AppIcons.paid,
                      size: 20,
                      color: statusColor,
                    ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    saleLabel(context, sale),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: palette.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: isPayLater
                          ? palette.warning
                          : palette.textTertiary,
                      fontWeight: isPayLater
                          ? FontWeight.w500
                          : FontWeight.w400,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 110),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      CurrencyUtils.formatFull(sale.discountedPrice),
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: palette.textPrimary,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  const SizedBox(height: 2),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      CurrencyUtils.signed(sale.profit),
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: sale.profit < 0
                            ? palette.danger
                            : palette.success,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (sale.hasDue) ...[
              const SizedBox(width: 10),
              GestureDetector(
                onTap: onRemind,
                child: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: palette.fieldOnCard,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: AppIcon(
                    AppIcons.bell,
                    size: 19,
                    color: palette.warning,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
