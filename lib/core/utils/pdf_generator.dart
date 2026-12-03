import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../../domain/entities/sale_entity.dart';
import 'package:intl/intl.dart';
import 'currency_utils.dart';

class PdfGenerator {
  /// With [expenses] the summary adds an Expenses and a Net Profit box.
  static Future<void> generateAndShareReport(List<SaleEntity> sales, String title,
      {double? expenses}) async {
    final pdf = pw.Document();

    final totalSales = sales.fold(0.0, (sum, item) => sum + item.discountedPrice);
    final totalProfit = sales.fold(0.0, (sum, item) => sum + item.profit);
    final symbol = CurrencyUtils.currencySymbol;

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        build: (pw.Context context) {
          return [
            pw.Header(
              level: 0,
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text('Vecvel Daily Sales Report', style: pw.TextStyle(fontSize: 24, fontWeight: pw.FontWeight.bold)),
                  pw.Text(DateFormat('yyyy-MM-dd').format(DateTime.now())),
                ],
              ),
            ),
            pw.SizedBox(height: 20),
            pw.Text('Report: $title', style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 10),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
              children: [
                _buildSummaryBox('Total Sales', '$symbol${totalSales.toStringAsFixed(2)}'),
                _buildSummaryBox('Total Profit', '$symbol${totalProfit.toStringAsFixed(2)}'),
                _buildSummaryBox('Transaction Count', '${sales.length}'),
              ],
            ),
            if (expenses != null) ...[
              pw.SizedBox(height: 10),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
                children: [
                  _buildSummaryBox('Expenses', '$symbol${expenses.toStringAsFixed(2)}'),
                  _buildSummaryBox('Net Profit',
                      '$symbol${(totalProfit - expenses).toStringAsFixed(2)}'),
                ],
              ),
            ],
            pw.SizedBox(height: 30),
            _buildSalesTable(sales, symbol),
          ];
        },
      ),
    );

    await Printing.sharePdf(bytes: await pdf.save(), filename: 'sales_report_${DateTime.now().millisecondsSinceEpoch}.pdf');
  }

  static const _headers = ['Date', 'Product', 'Price', 'Profit', 'Type', 'Status'];

  static const _alignments = <int, pw.Alignment>{
    0: pw.Alignment.centerLeft,
    1: pw.Alignment.centerLeft,
    2: pw.Alignment.centerRight,
    3: pw.Alignment.centerRight,
    4: pw.Alignment.center,
    5: pw.Alignment.center,
  };

  /// One row per sale; multi-line sales list their lines (name, qty, line
  /// total) in smaller grey rows right under the sale row.
  static pw.Widget _buildSalesTable(List<SaleEntity> sales, String symbol) {
    final headerStyle = pw.TextStyle(fontWeight: pw.FontWeight.bold);
    const itemStyle = pw.TextStyle(fontSize: 9, color: PdfColors.grey700);

    // [height] is a minimum (like the old TableHelper cellHeight): long
    // names wrap and the row grows instead of being clipped.
    pw.Widget cell(String text, int column, {pw.TextStyle? style, double height = 30}) {
      return pw.Container(
        constraints: pw.BoxConstraints(minHeight: height),
        padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 3),
        alignment: _alignments[column],
        child: pw.Text(text, style: style),
      );
    }

    final rows = <pw.TableRow>[
      pw.TableRow(
        decoration: const pw.BoxDecoration(color: PdfColors.grey300),
        children: [
          for (int i = 0; i < _headers.length; i++)
            cell(_headers[i], i, style: headerStyle),
        ],
      ),
    ];

    for (final s in sales) {
      final saleCells = [
        DateFormat('MM/dd HH:mm').format(s.timestamp),
        s.productName,
        '$symbol${s.discountedPrice.toStringAsFixed(2)}',
        '$symbol${s.profit.toStringAsFixed(2)}',
        s.paymentType.toUpperCase(),
        s.status.toUpperCase(),
      ];
      rows.add(
        pw.TableRow(
          children: [
            for (int i = 0; i < saleCells.length; i++) cell(saleCells[i], i),
          ],
        ),
      );
      if (s.items.length > 1) {
        for (final item in s.items) {
          final itemCells = [
            '',
            '   ${item.name} x ${_qty(item.quantity)}',
            '$symbol${item.lineTotal.toStringAsFixed(2)}',
            '',
            '',
            '',
          ];
          rows.add(
            pw.TableRow(
              children: [
                for (int i = 0; i < itemCells.length; i++)
                  cell(itemCells[i], i, style: itemStyle, height: 18),
              ],
            ),
          );
        }
      }
    }

    return pw.Table(
      border: pw.TableBorder.all(color: PdfColors.grey600, width: 0.5),
      columnWidths: const {
        0: pw.IntrinsicColumnWidth(),
        1: pw.FlexColumnWidth(3),
        2: pw.IntrinsicColumnWidth(),
        3: pw.IntrinsicColumnWidth(),
        4: pw.IntrinsicColumnWidth(),
        5: pw.IntrinsicColumnWidth(),
      },
      children: rows,
    );
  }

  /// Whole quantities without decimals, otherwise up to 2.
  static String _qty(double q) => NumberFormat('#,##0.##', 'en_US').format(q);

  static pw.Widget _buildSummaryBox(String label, String value) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(10),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: PdfColors.grey),
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(5)),
      ),
      child: pw.Column(
        children: [
          pw.Text(label, style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
          pw.SizedBox(height: 5),
          pw.Text(value, style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
        ],
      ),
    );
  }
}
