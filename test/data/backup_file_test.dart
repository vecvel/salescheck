import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vecvel_daily_sales/core/network/preference_service.dart';
import 'package:vecvel_daily_sales/data/backup/backup_service.dart';
import 'package:vecvel_daily_sales/data/datasources/local/app_database.dart';
import 'package:vecvel_daily_sales/data/repositories/customer_repository_impl.dart';
import 'package:vecvel_daily_sales/data/repositories/expense_repository_impl.dart';
import 'package:vecvel_daily_sales/data/repositories/payment_repository_impl.dart';
import 'package:vecvel_daily_sales/data/repositories/product_repository_impl.dart';
import 'package:vecvel_daily_sales/data/repositories/purchase_repository_impl.dart';
import 'package:vecvel_daily_sales/data/repositories/sales_repository_impl.dart';
import 'package:vecvel_daily_sales/data/repositories/shop_profile_repository_impl.dart';
import 'package:vecvel_daily_sales/domain/entities/customer.dart';
import 'package:vecvel_daily_sales/domain/entities/expense.dart';
import 'package:vecvel_daily_sales/domain/entities/purchase.dart';
import 'package:vecvel_daily_sales/domain/entities/sale_entity.dart';
import 'package:vecvel_daily_sales/domain/entities/stock_settings.dart';
import 'package:vecvel_daily_sales/domain/repositories/sales_repository.dart';

import 'test_helpers.dart';

/// Every row of every table, by table name (sale photo paths left out: they
/// are rewritten for the device they are restored on).
Future<Map<String, List<Map<String, Object?>>>> dump(AppDatabase db) async {
  final out = <String, List<Map<String, Object?>>>{};
  for (final table in db.allTables) {
    final rows = await db
        .customSelect('SELECT * FROM "${table.actualTableName}" ORDER BY rowid')
        .get();
    out[table.actualTableName] = [
      for (final r in rows)
        {
          for (final e in r.data.entries)
            if (!(table.actualTableName == 'sales' && e.key == 'images')) e.key: e.value,
        },
    ];
  }
  return out;
}

void main() {
  late Directory root;
  late PreferenceService prefs;
  late AppDatabase source;
  late AppDatabase target;

  BackupService serviceFor(AppDatabase db, String docs, {Future<void> Function()? onRestored}) =>
      BackupService(
        db: db,
        sales: SalesRepositoryImpl(db),
        preferences: prefs,
        documentsDir: () async => Directory(p.join(root.path, docs))..createSync(recursive: true),
        tempDir: () async => Directory(p.join(root.path, 'tmp'))..createSync(recursive: true),
        appVersion: '1.3.0',
        onRestored: onRestored,
      );

  setUp(() async {
    root = await Directory.systemTemp.createTemp('backup-file-test-');
    SharedPreferences.setMockInitialValues({});
    prefs = PreferenceService(await SharedPreferences.getInstance());
    source = memoryDb();
    target = memoryDb();
  });
  tearDown(() async {
    await source.close();
    await target.close();
    await root.delete(recursive: true);
  });

  /// A shop with a row in every table and one sale photo.
  Future<void> fillShop(AppDatabase db, String docs) async {
    final products = ProductRepositoryImpl(db);
    final sales = SalesRepositoryImpl(db);
    final shirtId = await products.addProduct(product('Shirt', qty: 10, low: 2));
    final shirt = (await products.getProduct(shirtId))!;

    final photo = File(p.join(root.path, docs, BackupService.photosFolder, '17_receipt.jpg'))
      ..createSync(recursive: true)
      ..writeAsBytesSync([1, 2, 3, 4]);
    await sales.addSale(saleOf([line(shirt, shirtId, 2)], status: 'pay later').copyWith(
      customerName: 'Asha',
      customerPhone: '9876543210',
      images: [photo.path],
    ));
    await sales.addSale(saleOf([SaleItemEntity.manual(name: 'Tea', cost: 5, price: 10)]));

    final asha = (await CustomerRepositoryImpl(db).getCustomers())
        .firstWhere((c) => c.phone == '9876543210');
    await CustomerRepositoryImpl(db).addCustomer(Customer(
      name: 'Ravi',
      phone: '9000000001',
      type: CustomerType.business,
      gstin: '27AAPFU0939F1ZV',
      createdAt: t0,
      updatedAt: t0,
    ));
    await PaymentRepositoryImpl(db)
        .recordPayment(customerId: asha.id, amount: 10, method: 'online');
    await PurchaseRepositoryImpl(db).addPurchase(Purchase(
      supplierName: 'Ram',
      timestamp: t0,
      items: [PurchaseItem(productId: shirtId, name: 'Shirt', quantity: 4, unitCost: 9)],
    ));
    await ExpenseRepositoryImpl(db)
        .addExpense(Expense(category: 'rent', amount: 3000, timestamp: t0));
    final shop = ShopProfileRepositoryImpl(db);
    await shop.save((await shop.get()).copyWith(businessName: 'Asha Stores'));
    await db.into(db.assistantChats).insert(AssistantChatsCompanion.insert(
          title: 'Stock check',
          preview: 'How many shirts?',
          createdAt: 1,
          updatedAt: 2,
          entriesJson: '[]',
          historyJson: '[]',
        ));
  }

  test('a backup file restores every table, the photos and the settings', () async {
    await fillShop(source, 'phone-a');
    await prefs.setCurrency('USD');
    await prefs.setNumberFormat('international');
    final file = await serviceFor(source, 'phone-a').create();
    expect(p.extension(file.path), '.zip');

    // The other phone has its own data and settings, all to be replaced.
    await ProductRepositoryImpl(target).addProduct(product('Junk'));
    await prefs.setCurrency('INR');
    // Left at its default when backed up, so it goes back to the default.
    await prefs.setStockSettings(
        prefs.getStockSettings().copyWith(defaultLowThreshold: 9));
    var restored = false;
    final service = serviceFor(target, 'phone-b', onRestored: () async => restored = true);

    final opened = await service.open(file);
    expect(opened.summary.sales, 2);
    expect(opened.summary.products, 1);
    expect(opened.summary.customers, 2);
    expect(opened.summary.purchases, 1);
    expect(opened.summary.expenses, 1);
    expect(opened.summary.createdAt, isNotNull);

    await service.restore(opened);

    expect(await dump(target), await dump(source));
    expect(restored, isTrue);
    expect(prefs.getCurrency(), 'USD');
    expect(prefs.getNumberFormat(), 'international');
    expect(prefs.getStockSettings().defaultLowThreshold,
        const StockSettings().defaultLowThreshold);

    // The photo is on this phone and the sale points at it.
    final sale = (await SalesRepositoryImpl(target).getAllSales())
        .firstWhere((s) => s.images?.isNotEmpty == true);
    final photo = File(sale.images!.single);
    expect(p.isWithin(p.join(root.path, 'phone-b'), photo.path), isTrue);
    expect(photo.readAsBytesSync(), [1, 2, 3, 4]);

    // The data from before the restore was kept aside.
    expect(File(p.join(root.path, 'phone-b', 'backups', 'before-restore.zip')).existsSync(),
        isTrue);
  });

  test('an older backup is brought up to date before it is restored', () async {
    await fillShop(source, 'phone-a');
    final file = await serviceFor(source, 'phone-a').create();

    // Rewrite it as a version-3 backup: no Assistant chats table yet.
    final work = Directory(p.join(root.path, 'old'))..createSync();
    final archive = ZipDecoder().decodeBytes(file.readAsBytesSync());
    final dbFile = File(p.join(work.path, 'data.sqlite'))
      ..writeAsBytesSync(archive.findFile('data.sqlite')!.content);
    final old = AppDatabase.file(dbFile);
    await old.customSelect('SELECT 1').get();
    await old.customStatement('DROP TABLE assistant_chats');
    await old.customStatement('PRAGMA user_version = 3');
    await old.close();
    final manifest = Map<String, dynamic>.from(
        jsonDecode(utf8.decode(archive.findFile('manifest.json')!.content)) as Map)
      ..['schemaVersion'] = 3;
    final oldZip = File(p.join(root.path, 'old.zip'));
    final zip = ZipFileEncoder()..create(oldZip.path);
    zip.addArchiveFile(ArchiveFile.string('manifest.json', jsonEncode(manifest)));
    await zip.addFile(dbFile, 'data.sqlite');
    await zip.close();

    final service = serviceFor(target, 'phone-b');
    await service.restore(await service.open(oldZip));

    final restored = await dump(target);
    final original = await dump(source);
    expect(restored['assistant_chats'], isEmpty);
    restored.remove('assistant_chats');
    original.remove('assistant_chats');
    expect(restored, original);
  });

  test('a backup from a newer app is refused before anything changes', () async {
    final file = await serviceFor(source, 'phone-a').create();
    final archive = ZipDecoder().decodeBytes(file.readAsBytesSync());
    final manifest = Map<String, dynamic>.from(
        jsonDecode(utf8.decode(archive.findFile('manifest.json')!.content)) as Map)
      ..['schemaVersion'] = 99;
    final newer = File(p.join(root.path, 'newer.zip'));
    final zip = ZipFileEncoder()..create(newer.path);
    zip.addArchiveFile(ArchiveFile.string('manifest.json', jsonEncode(manifest)));
    zip.addArchiveFile(ArchiveFile.bytes('data.sqlite', archive.findFile('data.sqlite')!.content));
    await zip.close();

    await expectLater(serviceFor(target, 'phone-b').open(newer),
        throwsA(isA<UnsupportedBackupFormatException>()));
  });

  test('other files are refused and the data stays as it was', () async {
    await ProductRepositoryImpl(target).addProduct(product('Keep'));
    final before = await dump(target);
    final service = serviceFor(target, 'phone-b');

    final text = File(p.join(root.path, 'notes.txt'))..writeAsStringSync('hello');
    await expectLater(service.open(text), throwsA(isA<NotABackupException>()));

    // A zip without a manifest.
    final other = File(p.join(root.path, 'photos.zip'));
    final zip = ZipFileEncoder()..create(other.path);
    zip.addArchiveFile(ArchiveFile.string('a.txt', 'x'));
    await zip.close();
    await expectLater(service.open(other), throwsA(isA<NotABackupException>()));

    // A manifest with a database that has none of the app's tables.
    final emptyDb = File(p.join(root.path, 'empty.sqlite'));
    final empty = AppDatabase.file(emptyDb);
    await empty.customSelect('SELECT 1').get();
    await empty.customStatement('PRAGMA foreign_keys = OFF');
    for (final t in empty.allTables) {
      await empty.customStatement('DROP TABLE "${t.actualTableName}"');
    }
    await empty.close();
    final broken = File(p.join(root.path, 'broken.zip'));
    final zip2 = ZipFileEncoder()..create(broken.path);
    zip2.addArchiveFile(ArchiveFile.string('manifest.json', jsonEncode({
      'kind': BackupService.kind,
      'format': BackupService.archiveFormat,
      'schemaVersion': target.schemaVersion,
    })));
    await zip2.addFile(emptyDb, 'data.sqlite');
    await zip2.close();
    await expectLater(service.open(broken), throwsA(isA<NotABackupException>()));

    expect(await dump(target), before);
  });

  test('an older JSON backup (Google Drive, before 1.3) still restores', () async {
    await fillShop(source, 'phone-a');
    final json = File(p.join(root.path, 'backup_1.json'))
      ..writeAsStringSync(jsonEncode(await SalesRepositoryImpl(source).exportBackup()));

    final service = serviceFor(target, 'phone-b');
    final opened = await service.open(json);
    expect(opened.summary.sales, 2);
    expect(opened.summary.customers, 2);
    await service.restore(opened);

    expect((await SalesRepositoryImpl(target).getAllSales()).length, 2);
    expect((await ShopProfileRepositoryImpl(target).get()).businessName, 'Asha Stores');
  });
}
