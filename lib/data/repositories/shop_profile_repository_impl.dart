import 'package:drift/drift.dart';

import '../../domain/entities/shop_profile.dart';
import '../../domain/repositories/shop_profile_repository.dart';
import '../datasources/local/app_database.dart';
import 'ledger.dart';

ShopProfile shopProfileFromRow(Setting? s) => s == null
    ? const ShopProfile()
    : ShopProfile(
        businessName: s.businessName,
        shopOwnerName: s.shopOwnerName,
        phone: s.shopPhone,
        email: s.shopEmail,
        address: s.shopAddress,
        state: s.shopState,
        gstin: s.shopGstin,
        upiId: s.upiId,
        invoicePrefix: s.invoicePrefix,
        nextInvoiceNumber: s.nextInvoiceNumber,
      );

class ShopProfileRepositoryImpl implements ShopProfileRepository {
  final AppDatabase db;

  ShopProfileRepositoryImpl(this.db);

  SimpleSelectStatement<$SettingsTable, Setting> get _row => db.select(db.settings)
    ..orderBy([(t) => OrderingTerm.asc(t.id)])
    ..limit(1);

  @override
  Future<ShopProfile> get() async => shopProfileFromRow(await _row.getSingleOrNull());

  @override
  Stream<ShopProfile> watch() => _row.watchSingleOrNull().map(shopProfileFromRow);

  @override
  Future<void> save(ShopProfile p) async {
    final current = await _row.getSingleOrNull();
    await db.into(db.settings).insertOnConflictUpdate(SettingsCompanion(
          id: Value(current?.id ?? 1),
          businessName: Value(blankToNull(p.businessName)),
          shopOwnerName: Value(blankToNull(p.shopOwnerName)),
          shopPhone: Value(blankToNull(p.phone)),
          shopEmail: Value(blankToNull(p.email)),
          shopAddress: Value(blankToNull(p.address)),
          shopState: Value(blankToNull(p.state)),
          shopGstin: Value(blankToNull(p.gstin)?.toUpperCase()),
          upiId: Value(blankToNull(p.upiId)),
          invoicePrefix: Value(p.invoicePrefix),
          nextInvoiceNumber: Value(p.nextInvoiceNumber < 1 ? 1 : p.nextInvoiceNumber),
        ));
  }
}
