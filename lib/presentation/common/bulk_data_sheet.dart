import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'page_header.dart';

import '../../core/di/injection.dart';
import '../../core/layout/adaptive.dart';
import '../../core/theme/app_icons.dart';
import '../../core/theme/app_toast.dart';
import '../../core/theme/colors.dart';
import '../../data/ai/export/csv_export.dart';
import '../../data/ai/export/export_table.dart';
import '../../data/bulk/bulk_common.dart';
import '../../data/bulk/customer_bulk.dart';
import '../../data/bulk/product_bulk.dart';
import '../../data/bulk/sale_bulk.dart';
import '../../domain/repositories/customer_repository.dart';
import '../../domain/repositories/product_repository.dart';
import '../../domain/repositories/sales_repository.dart';
import '../../l10n/gen_l10n/app_localizations.dart';

/// What a bulk sheet holds.
enum BulkKind { products, customers, sales }

/// The template, export and import of one [BulkKind].
class BulkFormat {
  final ExportTable Function() template;
  final Future<ExportTable> Function() export;
  final Future<BulkPlan> Function(String csv) plan;

  const BulkFormat({required this.template, required this.export, required this.plan});

  /// The app's format for [kind], on its repositories.
  factory BulkFormat.of(BulkKind kind) {
    switch (kind) {
      case BulkKind.products:
        final b = ProductBulk(sl<ProductRepository>());
        return BulkFormat(template: b.template, export: b.export, plan: b.plan);
      case BulkKind.customers:
        final b = CustomerBulk(sl<CustomerRepository>());
        return BulkFormat(template: b.template, export: b.export, plan: b.plan);
      case BulkKind.sales:
        final b = SaleBulk(sl<SalesRepository>());
        return BulkFormat(template: b.template, export: b.export, plan: b.plan);
    }
  }
}

/// Header button that opens [showBulkDataSheet].
Widget bulkDataTile(BuildContext context, BulkKind kind, {VoidCallback? onImported}) => HeaderTile(
  key: Key('bulk-${kind.name}'),
  icon: AppIcons.doc,
  label: AppLocalizations.of(context)?.bulkMenuLabel ?? 'Import and export',
  onTap: () => showBulkDataSheet(context, kind, onImported: onImported),
);

String _plural(BulkKind kind) => switch (kind) {
  BulkKind.products => 'products',
  BulkKind.customers => 'customers',
  BulkKind.sales => 'sales',
};

/// Import from a CSV file, download the template, or export everything.
/// [onImported] runs after an import saved something.
Future<void> showBulkDataSheet(
  BuildContext context,
  BulkKind kind, {
  BulkFormat? format,
  VoidCallback? onImported,
}) {
  final l10n = AppLocalizations.of(context);
  final palette = context.palette;
  final f = format ?? BulkFormat.of(kind);
  return showModalBottomSheet(
    useRootNavigator: true,
    context: context,
    backgroundColor: palette.card,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (ctx) {
      final content = Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 5,
                margin: const EdgeInsets.only(bottom: 20),
                decoration: BoxDecoration(color: palette.fieldOnPage, borderRadius: BorderRadius.circular(3)),
              ),
            ),
            Text(
              l10n?.bulkMenuLabel ?? 'Import and export',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: palette.textPrimary),
            ),
            const SizedBox(height: 16),
            _OptionTile(
              key: const Key('bulk-import'),
              icon: AppIcons.upload,
              title: l10n?.bulkImport ?? 'Import from a sheet',
              subtitle: kind == BulkKind.sales
                  ? (l10n?.bulkImportSalesHint ?? "Add past sales from a CSV file. Stock doesn't change.")
                  : (l10n?.bulkImportHint ?? 'Add or update from a CSV file (Excel or Google Sheets)'),
              onTap: () {
                Navigator.pop(ctx);
                _import(context, f, onImported);
              },
            ),
            const SizedBox(height: 10),
            _OptionTile(
              key: const Key('bulk-template'),
              icon: AppIcons.doc,
              title: l10n?.bulkTemplate ?? 'Download template',
              subtitle: l10n?.bulkTemplateHint ?? 'A CSV with the columns to fill in, and examples',
              onTap: () {
                Navigator.pop(ctx);
                _deliver(context, 'Salescheck ${_plural(kind)} template.csv', () async => f.template());
              },
            ),
            const SizedBox(height: 10),
            _OptionTile(
              key: const Key('bulk-export'),
              icon: AppIcons.download,
              title: l10n?.bulkExport ?? 'Export',
              subtitle: l10n?.bulkExportHint ?? 'Everything as a CSV file you can open in Excel',
              onTap: () {
                Navigator.pop(ctx);
                final today = DateTime.now();
                final stamp = '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
                _deliver(context, 'Salescheck ${_plural(kind)} $stamp.csv', f.export);
              },
            ),
          ],
        ),
      );
      return SafeArea(
        child: Adaptive.isTablet(ctx)
            ? Center(heightFactor: 1, child: SizedBox(width: 600, child: content))
            : content,
      );
    },
  );
}

bool get _desktop => !kIsWeb && (Platform.isMacOS || Platform.isWindows || Platform.isLinux);

const _csvGroup = XTypeGroup(
  label: 'CSV',
  extensions: ['csv', 'txt'],
  uniformTypeIdentifiers: ['public.comma-separated-values-text', 'public.plain-text'],
  mimeTypes: ['text/csv', 'text/comma-separated-values', 'text/plain', 'application/vnd.ms-excel', 'application/octet-stream'],
);

/// Saves a CSV: a save dialog on computers, the share sheet on phones
/// (Files, WhatsApp, Drive…).
Future<void> _deliver(BuildContext context, String name, Future<ExportTable> Function() table) async {
  final l10n = AppLocalizations.of(context);
  final box = context.findRenderObject() as RenderBox?;
  final origin = box == null || !box.hasSize ? null : box.localToGlobal(Offset.zero) & box.size;
  try {
    final bytes = buildCsv(await table());
    if (_desktop) {
      final at = await getSaveLocation(suggestedName: name, acceptedTypeGroups: const [_csvGroup]);
      if (at == null) return;
      await File(at.path).writeAsBytes(bytes, flush: true);
      if (context.mounted) AppToast.showSuccess(context, title: l10n?.bulkSaved ?? 'Saved.');
      return;
    }
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/${safeFileName(name.replaceAll('.csv', ''))}.csv');
    await file.writeAsBytes(bytes, flush: true);
    await Share.shareXFiles([XFile(file.path, mimeType: 'text/csv', name: name)], sharePositionOrigin: origin);
  } catch (_) {
    if (context.mounted) {
      AppToast.showError(context, title: l10n?.bulkSaveFailed ?? "Couldn't save the file.");
    }
  }
}

Future<void> _import(BuildContext context, BulkFormat format, VoidCallback? onImported) async {
  final l10n = AppLocalizations.of(context);
  final picked = await openFile(acceptedTypeGroups: const [_csvGroup]);
  if (picked == null || !context.mounted) return;
  BulkPlan plan;
  try {
    final text = utf8.decode(await picked.readAsBytes(), allowMalformed: true);
    plan = await format.plan(text);
  } catch (_) {
    if (context.mounted) {
      AppToast.showError(
        context,
        title: l10n?.bulkReadFailed ?? "Couldn't read this file. Save it as CSV and try again.",
      );
    }
    return;
  }
  if (!context.mounted) return;
  final go = await showModalBottomSheet<bool>(
    useRootNavigator: true,
    context: context,
    isScrollControlled: true,
    backgroundColor: context.palette.card,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (ctx) => _PreviewSheet(plan: plan),
  );
  if (go != true || !context.mounted) return;
  final result = await plan.apply();
  if (!context.mounted) return;
  if (result.saved > 0) onImported?.call();
  if (result.failed.isEmpty) {
    AppToast.showSuccess(context, title: l10n?.bulkImported(result.saved) ?? 'Imported ${result.saved}.');
  } else {
    AppToast.showInfo(
      context,
      title: l10n?.bulkImported(result.saved) ?? 'Imported ${result.saved}.',
      description: [
        l10n?.bulkSomeFailed(result.failed.length) ?? "${result.failed.length} rows couldn't be saved.",
        for (final i in result.failed.take(3)) bulkIssueText(l10n, i),
      ].join('\n'),
      duration: const Duration(seconds: 6),
    );
  }
}

/// One problem row in words, e.g. "Row 7: phone is missing".
String bulkIssueText(AppLocalizations? l10n, BulkRowIssue i) {
  final column = i.column ?? '';
  final what = switch (i.issue) {
    BulkIssue.noHeader =>
      l10n?.bulkIssueNoHeader ?? 'The first row needs the column names from the template.',
    BulkIssue.missingName => l10n?.bulkIssueMissingName ?? 'name is empty',
    BulkIssue.missingPhone => l10n?.bulkIssueMissingPhone ?? 'phone is missing',
    BulkIssue.missingItem => l10n?.bulkIssueMissingItem ?? 'item is empty',
    BulkIssue.badNumber => l10n?.bulkIssueBadNumber(column) ?? "$column isn't a number",
    BulkIssue.badDate => l10n?.bulkIssueBadDate ?? 'date not understood (write it as 2026-11-13)',
    BulkIssue.payLaterNeedsPhone => l10n?.bulkIssuePayLaterPhone ?? 'pay later needs the customer’s phone',
    BulkIssue.duplicateInSheet => l10n?.bulkIssueDuplicate ?? 'repeats an earlier row or an existing name',
    BulkIssue.barcodeTaken => l10n?.bulkIssueBarcode ?? 'barcode belongs to another product',
    BulkIssue.failed => l10n?.bulkIssueFailed ?? "couldn't be saved",
  };
  if (i.issue == BulkIssue.noHeader) return what;
  return l10n?.bulkIssueRow(i.line, what) ?? 'Row ${i.line}: $what';
}

class _PreviewSheet extends StatelessWidget {
  final BulkPlan plan;
  const _PreviewSheet({required this.plan});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final p = context.palette;
    final counts = [
      if (plan.toAdd > 0) l10n?.bulkWillAdd(plan.toAdd) ?? '${plan.toAdd} new',
      if (plan.toUpdate > 0) l10n?.bulkWillUpdate(plan.toUpdate) ?? '${plan.toUpdate} updated',
      if (plan.unchanged > 0) l10n?.bulkUnchanged(plan.unchanged) ?? '${plan.unchanged} already in the app',
      if (plan.issues.isNotEmpty) l10n?.bulkSkipped(plan.issues.length) ?? '${plan.issues.length} rows skipped',
    ];
    final content = Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            plan.hasWork ? (l10n?.bulkPreviewTitle ?? 'Ready to import') : (l10n?.bulkNothing ?? 'Nothing to import from this file.'),
            key: const Key('bulk-preview-title'),
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: p.textPrimary),
          ),
          if (counts.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(counts.join(' · '), key: const Key('bulk-preview-counts'), style: TextStyle(fontSize: 15, color: p.textSecondary)),
          ],
          if (plan.issues.isNotEmpty) ...[
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: p.fieldOnCard, borderRadius: BorderRadius.circular(12)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final i in plan.issues.take(6))
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Text(bulkIssueText(l10n, i), style: TextStyle(fontSize: 13, color: p.textSecondary)),
                    ),
                  if (plan.issues.length > 6)
                    Text('…', style: TextStyle(fontSize: 13, color: p.textTertiary)),
                ],
              ),
            ),
          ],
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: _SheetButton(
                  label: l10n?.cancel ?? 'Cancel',
                  primary: false,
                  onTap: () => Navigator.pop(context, false),
                ),
              ),
              if (plan.hasWork) ...[
                const SizedBox(width: 10),
                Expanded(
                  child: _SheetButton(
                    key: const Key('bulk-import-confirm'),
                    label: l10n?.bulkImportButton ?? 'Import',
                    primary: true,
                    onTap: () => Navigator.pop(context, true),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
    return SafeArea(
      child: Adaptive.isTablet(context)
          ? Center(heightFactor: 1, child: SizedBox(width: 600, child: content))
          : content,
    );
  }
}

class _SheetButton extends StatelessWidget {
  final String label;
  final bool primary;
  final VoidCallback onTap;
  const _SheetButton({super.key, required this.label, required this.primary, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          height: 50,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: primary ? p.accentDeep : p.fieldOnCard,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Text(
            label,
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: primary ? p.onAccent : p.textPrimary),
          ),
        ),
      ),
    );
  }
}

class _OptionTile extends StatelessWidget {
  final AppIconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _OptionTile({super.key, required this.icon, required this.title, required this.subtitle, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(color: p.fieldOnCard, borderRadius: BorderRadius.circular(14)),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(color: p.accentInk.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(10)),
              child: Center(child: AppIcon(icon, size: 20, color: p.accentInk)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: p.textPrimary)),
                  const SizedBox(height: 2),
                  Text(subtitle, style: TextStyle(fontSize: 12, color: p.textTertiary)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
