import '../../../domain/entities/payment.dart';
import '../../../domain/entities/sale_entity.dart';

/// Amounts closer than this are equal (rupees), as in the repositories.
const double creditEpsilon = 0.005;

/// Something the customer still owes: the unpaid opening balance
/// ([saleId] null) or a pay-later sale.
class DueItem {
  final int? saleId;
  final String? invoiceNumber;
  final DateTime? date;
  final double due;

  const DueItem({
    this.saleId,
    this.invoiceNumber,
    this.date,
    required this.due,
  });

  bool get isOpening => saleId == null;
}

/// The part of a payment that goes to one [DueItem].
class AllocationPart {
  final DueItem item;
  final double amount;

  const AllocationPart(this.item, this.amount);

  /// Whether this part clears the item completely.
  bool get clears => amount >= item.due - creditEpsilon;
}

/// What a customer owes, in the order `PaymentRepository.recordPayment`
/// settles it: the unpaid opening balance first, then pay-later sales by
/// timestamp (then id).
///
/// [totalDue] is `CustomerSummary.totalDue`; the opening part is what is
/// left after the sales' dues.
List<DueItem> duesOf({
  required double totalDue,
  required List<SaleEntity> sales,
}) {
  final open = sales.where((s) => s.hasDue).toList()
    ..sort((a, b) {
      final c = a.timestamp.compareTo(b.timestamp);
      return c != 0 ? c : (a.id ?? 0).compareTo(b.id ?? 0);
    });
  final salesDue = open.fold<double>(0, (s, e) => s + e.amountDue);
  final openingDue = totalDue - salesDue;
  return [
    if (openingDue > creditEpsilon) DueItem(due: openingDue),
    for (final s in open)
      DueItem(
        saleId: s.id,
        invoiceNumber: s.invoiceNumber,
        date: s.timestamp,
        due: s.amountDue,
      ),
  ];
}

/// How [amount] is spread over [dues], oldest first, the same way
/// `recordPayment` does. Anything beyond the total due is ignored.
List<AllocationPart> allocatePayment(double amount, List<DueItem> dues) {
  var left = amount;
  final parts = <AllocationPart>[];
  for (final d in dues) {
    if (left <= creditEpsilon) break;
    final part = left < d.due ? left : d.due;
    parts.add(AllocationPart(d, part));
    left -= part;
  }
  return parts;
}

/// Unpaid part of the opening balance: the opening balance less the
/// payments recorded against it (those without a sale).
double openingDueOf(double openingBalance, List<Payment> payments) {
  final paid = payments
      .where((p) => p.saleId == null)
      .fold<double>(0, (s, p) => s + p.amount);
  final left = openingBalance - paid;
  return left > creditEpsilon ? left : 0;
}

/// A pay-later sale that has received part of its amount and still owes the
/// rest.
bool isPartlyPaid(SaleEntity sale) =>
    sale.isPayLater && sale.amountPaid > creditEpsilon && sale.hasDue;

/// Checks a "Paid now" amount typed in the sale form for a pay-later sale.
/// Blank means nothing paid now.
enum PaidNowError { invalid, notLessThanTotal }

/// Parses [text]; returns the amount (0 when blank) or the problem.
(double, PaidNowError?) parsePaidNow(String text, double total) {
  final t = text.trim();
  if (t.isEmpty) return (0, null);
  final v = double.tryParse(t);
  if (v == null || v < 0 || v.isNaN || v.isInfinite) {
    return (0, PaidNowError.invalid);
  }
  if (v > creditEpsilon && v >= total - creditEpsilon) {
    return (v, PaidNowError.notLessThanTotal);
  }
  return (v, null);
}
