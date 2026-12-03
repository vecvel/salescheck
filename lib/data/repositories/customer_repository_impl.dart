import 'package:drift/drift.dart';

import '../../core/utils/phone_utils.dart';
import '../../domain/entities/customer.dart';
import '../../domain/entities/payment.dart';
import '../../domain/entities/sale_entity.dart';
import '../../domain/repositories/customer_repository.dart';
import '../datasources/local/app_database.dart';
import 'ledger.dart';

class CustomerRepositoryImpl implements CustomerRepository {
  final AppDatabase db;

  CustomerRepositoryImpl(this.db);

  // ---------------------------------------------------------------- reads

  @override
  Future<List<CustomerSummary>> getCustomers({bool includeArchived = false}) async {
    final q = db.select(db.customers)..orderBy([(t) => OrderingTerm.asc(t.id)]);
    if (!includeArchived) q.where((t) => t.isArchived.equals(0));
    final customers = await q.get();
    if (customers.isEmpty) return const [];

    final sales = await (db.select(db.sales)..where((t) => t.customerId.isNotNull()))
        .get();
    final paid = await db.paidByAllSales();
    final openingRows = await db.customSelect(
      'SELECT customer_id, SUM(amount) AS paid FROM payments '
      'WHERE sale_id IS NULL AND customer_id IS NOT NULL GROUP BY customer_id',
      readsFrom: {db.payments},
    ).get();
    final opening = {
      for (final r in openingRows) r.read<int>('customer_id'): r.read<double>('paid'),
    };
    final byCustomer = <int, List<Sale>>{};
    for (final s in sales) {
      (byCustomer[s.customerId!] ??= []).add(s);
    }
    return [
      for (final c in customers)
        _summarize(c, byCustomer[c.id] ?? const [], paid, opening[c.id] ?? 0),
    ];
  }

  @override
  Stream<List<CustomerSummary>> watchCustomers() {
    return db
        .customSelect('SELECT 1', readsFrom: {db.customers, db.sales, db.payments})
        .watch()
        .asyncMap((_) => getCustomers());
  }

  @override
  Future<CustomerSummary?> getCustomer(int id) async {
    final row = await (db.select(db.customers)..where((t) => t.id.equals(id)))
        .getSingleOrNull();
    if (row == null) return null;
    final sales = await (db.select(db.sales)..where((t) => t.customerId.equals(id))).get();
    final paid = await db.paidBySale(sales.map((s) => s.id).toList());
    return _summarize(row, sales, paid, await openingPaid(db, id));
  }

  CustomerSummary _summarize(
    CustomerRow row,
    List<Sale> sales,
    Map<int, double> paidBySale,
    double openingPaidAmount,
  ) {
    var billed = 0.0;
    var due = 0.0;
    var profit = 0.0;
    var dueCount = 0;
    int? last;
    for (final s in sales) {
      billed += s.discountedPrice;
      profit += s.discountedPrice - s.buyingPrice;
      final d = SaleEntity.dueFor(s.status, s.discountedPrice, paidBySale[s.id] ?? 0);
      if (d > 0) {
        due += d;
        dueCount++;
      }
      if (last == null || s.timestamp > last) last = s.timestamp;
    }
    final openingLeft = row.openingBalance - openingPaidAmount;
    if (openingLeft > moneyEpsilon) due += openingLeft;
    return CustomerSummary(
      customer: customerFromRow(row),
      totalBilled: billed,
      totalDue: due,
      totalPaid: row.openingBalance + billed - due,
      totalProfit: profit,
      salesCount: sales.length,
      dueSalesCount: dueCount,
      lastSaleAt: last == null ? null : DateTime.fromMillisecondsSinceEpoch(last),
    );
  }

  @override
  Future<Customer?> findByPhone(String countryCode, String phone) async {
    final cc = normalizeCountryCode(countryCode);
    final p = normalizePhone(phone, countryCode: cc);
    if (p.isEmpty) return null;
    final row = await customerRowByPhone(db, cc, p);
    return row == null ? null : customerFromRow(row);
  }

  @override
  Future<List<SaleEntity>> getSalesForCustomer(int id) async {
    final rows = await (db.select(db.sales)
          ..where((t) => t.customerId.equals(id))
          ..orderBy([(t) => OrderingTerm.desc(t.timestamp), (t) => OrderingTerm.desc(t.id)]))
        .get();
    return loadSaleEntities(db, rows);
  }

  // ---------------------------------------------------------------- writes

  Customer _normalized(Customer c) {
    final cc = normalizeCountryCode(c.countryCode);
    final phone = normalizePhone(c.phone, countryCode: cc);
    final name = c.name.trim();
    if (name.isEmpty) throw ArgumentError.value(c.name, 'name', 'empty');
    if (phone.isEmpty) throw ArgumentError.value(c.phone, 'phone', 'empty');
    return c.copyWith(name: name, phone: phone, countryCode: cc);
  }

  Future<void> _ensureUniquePhone(Customer c, {int? exceptId}) async {
    final row = await customerRowByPhone(db, c.countryCode, c.phone);
    if (row != null && row.id != exceptId) {
      throw DuplicatePhoneException(customerFromRow(row));
    }
  }

  @override
  Future<int> addCustomer(Customer customer) async {
    final c = _normalized(customer);
    return db.transaction(() async {
      await _ensureUniquePhone(c);
      final now = DateTime.now();
      return db
          .into(db.customers)
          .insert(customerToCompanion(c.copyWith(createdAt: now, updatedAt: now)));
    });
  }

  @override
  Future<void> updateCustomer(Customer customer) async {
    final id = customer.id;
    if (id == null) return;
    final c = _normalized(customer);
    await db.transaction(() async {
      await _ensureUniquePhone(c, exceptId: id);
      await (db.update(db.customers)..where((t) => t.id.equals(id))).write(
        customerToCompanion(c.copyWith(updatedAt: DateTime.now()))
            .copyWith(createdAt: const Value.absent()),
      );
    });
  }

  @override
  Future<bool> deleteOrArchiveCustomer(int id) {
    return db.transaction(() async {
      final sale = await (db.selectOnly(db.sales)
            ..addColumns([db.sales.id])
            ..where(db.sales.customerId.equals(id))
            ..limit(1))
          .getSingleOrNull();
      final payment = await (db.selectOnly(db.payments)
            ..addColumns([db.payments.id])
            ..where(db.payments.customerId.equals(id))
            ..limit(1))
          .getSingleOrNull();
      if (sale == null && payment == null) {
        await (db.delete(db.customers)..where((t) => t.id.equals(id))).go();
        return true;
      }
      await (db.update(db.customers)..where((t) => t.id.equals(id))).write(
        CustomersCompanion(
          isArchived: const Value(1),
          updatedAt: Value(DateTime.now().millisecondsSinceEpoch),
        ),
      );
      return false;
    });
  }

  // ---------------------------------------------------------------- statement

  @override
  Future<List<StatementEntry>> getStatement(int customerId,
      {DateTime? from, DateTime? to}) async {
    final row = await (db.select(db.customers)..where((t) => t.id.equals(customerId)))
        .getSingleOrNull();
    if (row == null) return const [];
    final sales = await getSalesForCustomer(customerId);
    final payments = await (db.select(db.payments)
          ..where((t) => t.customerId.equals(customerId)))
        .get();
    final invoiceBySale = {for (final s in sales) s.id!: s.invoiceNumber};

    // (date, order within a day, entry without balance)
    final raw = <(int, int, int, StatementEntry)>[];
    if (row.openingBalance.abs() > moneyEpsilon) {
      raw.add((
        row.createdAt,
        0,
        0,
        StatementEntry(
          date: DateTime.fromMillisecondsSinceEpoch(row.createdAt),
          kind: StatementEntryKind.opening,
          debit: row.openingBalance > 0 ? row.openingBalance : 0,
          credit: row.openingBalance < 0 ? -row.openingBalance : 0,
          balance: 0,
        ),
      ));
    }
    for (final s in sales) {
      // Settled without payment rows: recorded as paid, or marked paid.
      final implicit = s.isPayLater ? 0.0 : s.discountedPrice - s.amountPaid;
      raw.add((
        s.timestamp.millisecondsSinceEpoch,
        1,
        s.id!,
        StatementEntry(
          date: s.timestamp,
          kind: StatementEntryKind.sale,
          reference: s.invoiceNumber,
          debit: s.discountedPrice,
          credit: implicit > moneyEpsilon ? implicit : 0,
          balance: 0,
          sourceId: s.id,
        ),
      ));
    }
    for (final p in payments) {
      raw.add((
        p.timestamp,
        2,
        p.id,
        StatementEntry(
          date: DateTime.fromMillisecondsSinceEpoch(p.timestamp),
          kind: StatementEntryKind.payment,
          reference: p.saleId != null ? invoiceBySale[p.saleId] ?? p.note : p.note,
          credit: p.amount,
          balance: 0,
          sourceId: p.id,
        ),
      ));
    }
    raw.sort((a, b) {
      final c = a.$1.compareTo(b.$1);
      if (c != 0) return c;
      final k = a.$2.compareTo(b.$2);
      return k != 0 ? k : a.$3.compareTo(b.$3);
    });

    final fromMs = from == null ? null : dayStartMs(from);
    final toMs = to == null ? null : dayEndMs(to);
    var balance = 0.0;
    var carried = false;
    final out = <StatementEntry>[];
    for (final (ms, _, _, e) in raw) {
      if (toMs != null && ms > toMs) break;
      if (fromMs != null && ms < fromMs) {
        balance += e.debit - e.credit;
        continue;
      }
      if (fromMs != null && !carried) {
        carried = true;
        out.add(_carried(fromMs, balance));
      }
      balance += e.debit - e.credit;
      out.add(StatementEntry(
        date: e.date,
        kind: e.kind,
        reference: e.reference,
        debit: e.debit,
        credit: e.credit,
        balance: balance,
        sourceId: e.sourceId,
      ));
    }
    if (fromMs != null && !carried) out.add(_carried(fromMs, balance));
    return out;
  }

  static StatementEntry _carried(int fromMs, double balance) => StatementEntry(
        date: DateTime.fromMillisecondsSinceEpoch(fromMs),
        kind: StatementEntryKind.opening,
        debit: balance > 0 ? balance : 0,
        credit: balance < 0 ? -balance : 0,
        balance: balance,
      );
}
