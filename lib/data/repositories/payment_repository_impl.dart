import 'package:drift/drift.dart';

import '../../domain/entities/payment.dart';
import '../../domain/entities/sale_entity.dart';
import '../../domain/repositories/payment_repository.dart';
import '../datasources/local/app_database.dart';
import 'ledger.dart';

class PaymentRepositoryImpl implements PaymentRepository {
  final AppDatabase db;

  PaymentRepositoryImpl(this.db);

  @override
  Future<List<int>> recordPayment({
    required int customerId,
    required double amount,
    required String method,
    String? note,
    DateTime? at,
  }) async {
    if (!(amount > 0)) throw ArgumentError.value(amount, 'amount', 'must be > 0');
    return db.transaction(() async {
      final customer = await (db.select(db.customers)
            ..where((t) => t.id.equals(customerId)))
          .getSingleOrNull();
      if (customer == null) {
        throw ArgumentError.value(customerId, 'customerId', 'no such customer');
      }
      final dues = await customerDues(db, customer);
      if (amount > dues.total + moneyEpsilon) {
        throw ArgumentError.value(amount, 'amount', 'exceeds the amount due ${dues.total}');
      }
      final ts = (at ?? DateTime.now()).millisecondsSinceEpoch;
      final cleanNote = blankToNull(note);
      var left = amount;
      final ids = <int>[];

      Future<void> pay(int? saleId, double part) async {
        ids.add(await db.into(db.payments).insert(PaymentsCompanion.insert(
              customerId: Value(customerId),
              saleId: Value(saleId),
              amount: part,
              method: method,
              note: Value(cleanNote),
              timestamp: ts,
            )));
        left -= part;
      }

      if (dues.openingDue > 0 && left > moneyEpsilon) {
        await pay(null, left < dues.openingDue ? left : dues.openingDue);
      }
      for (final (saleId, due) in dues.sales) {
        if (left <= moneyEpsilon) break;
        await pay(saleId, left < due ? left : due);
        await settleSaleIfPaid(db, saleId);
      }
      return ids;
    });
  }

  @override
  Future<int> recordSalePayment(int saleId, double amount, String method,
      {String? note, DateTime? at}) async {
    if (!(amount > 0)) throw ArgumentError.value(amount, 'amount', 'must be > 0');
    return db.transaction(() async {
      final sale = await (db.select(db.sales)..where((t) => t.id.equals(saleId)))
          .getSingleOrNull();
      if (sale == null) throw ArgumentError.value(saleId, 'saleId', 'no such sale');
      final due = SaleEntity.dueFor(
          sale.status, sale.discountedPrice, await paidForSale(db, saleId));
      if (amount > due + moneyEpsilon) {
        throw ArgumentError.value(amount, 'amount', 'exceeds the amount due $due');
      }
      final id = await db.into(db.payments).insert(PaymentsCompanion.insert(
            customerId: Value(sale.customerId),
            saleId: Value(saleId),
            amount: amount < due ? amount : due,
            method: method,
            note: Value(blankToNull(note)),
            timestamp: (at ?? DateTime.now()).millisecondsSinceEpoch,
          ));
      await settleSaleIfPaid(db, saleId);
      return id;
    });
  }

  Future<List<Payment>> _withInvoices(List<PaymentRow> rows) async {
    final saleIds = rows.map((r) => r.saleId).whereType<int>().toSet().toList();
    final invoices = <int, String?>{};
    if (saleIds.isNotEmpty) {
      final sales = await (db.selectOnly(db.sales)
            ..addColumns([db.sales.id, db.sales.invoiceNumber])
            ..where(db.sales.id.isIn(saleIds)))
          .get();
      for (final s in sales) {
        invoices[s.read(db.sales.id)!] = s.read(db.sales.invoiceNumber);
      }
    }
    return [
      for (final r in rows)
        Payment(
          id: r.id,
          customerId: r.customerId,
          saleId: r.saleId,
          amount: r.amount,
          method: r.method,
          note: r.note,
          timestamp: DateTime.fromMillisecondsSinceEpoch(r.timestamp),
          saleInvoiceNumber: r.saleId == null ? null : invoices[r.saleId],
        ),
    ];
  }

  @override
  Future<List<Payment>> getPayments(int customerId) async => _withInvoices(
        await (db.select(db.payments)
              ..where((t) => t.customerId.equals(customerId))
              ..orderBy([
                (t) => OrderingTerm.desc(t.timestamp),
                (t) => OrderingTerm.desc(t.id),
              ]))
            .get(),
      );

  @override
  Future<List<Payment>> getSalePayments(int saleId) async => _withInvoices(
        await (db.select(db.payments)
              ..where((t) => t.saleId.equals(saleId))
              ..orderBy([
                (t) => OrderingTerm.desc(t.timestamp),
                (t) => OrderingTerm.desc(t.id),
              ]))
            .get(),
      );

  @override
  Future<void> deletePayment(int id) {
    return db.transaction(() async {
      final row = await (db.select(db.payments)..where((t) => t.id.equals(id)))
          .getSingleOrNull();
      if (row == null) return;
      await (db.delete(db.payments)..where((t) => t.id.equals(id))).go();
      if (row.saleId != null) await reopenSaleIfShort(db, row.saleId!);
    });
  }
}
