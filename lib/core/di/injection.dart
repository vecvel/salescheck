import 'package:get_it/get_it.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import '../../data/ai/ai_settings_store.dart';
import '../../data/backup/backup_service.dart';
import '../../data/datasources/local/app_database.dart';
import '../../data/repositories/assistant_chat_repository_impl.dart';
import '../../data/repositories/customer_repository_impl.dart';
import '../../data/repositories/expense_repository_impl.dart';
import '../../data/repositories/payment_repository_impl.dart';
import '../../data/repositories/product_repository_impl.dart';
import '../../data/repositories/purchase_repository_impl.dart';
import '../../data/repositories/sales_repository_impl.dart';
import '../../data/repositories/settings_repository_impl.dart';
import '../../data/repositories/shop_profile_repository_impl.dart';
import '../../domain/repositories/assistant_chat_repository.dart';
import '../../domain/repositories/customer_repository.dart';
import '../../domain/repositories/expense_repository.dart';
import '../../domain/repositories/payment_repository.dart';
import '../../domain/repositories/purchase_repository.dart';
import '../../domain/repositories/shop_profile_repository.dart';
import '../../domain/repositories/product_repository.dart';
import '../../domain/repositories/sales_repository.dart';
import '../../domain/services/stock_service.dart';
import '../../domain/repositories/settings_repository.dart';
import '../../presentation/products/bloc/products_bloc.dart';
import '../../presentation/sales/bloc/sales_bloc.dart';
import '../../presentation/sales/bloc/analytics_bloc.dart';
import '../../presentation/sales/bloc/customer_bloc.dart';
import '../../logic/sync/sync_bloc.dart';
import '../../logic/locale/locale_cubit.dart';
import '../network/preference_service.dart';
import '../../data/premium/demo_premium_service.dart';
import '../../data/premium/revenuecat_premium_service.dart';
import '../../domain/premium/premium.dart';

final sl = GetIt.instance;

Future<void> initInjection() async {
  // Services
  final sharedPrefs = await SharedPreferences.getInstance();
  sl.registerLazySingleton(() => PreferenceService(sharedPrefs));
  sl.registerLazySingleton(() => AiSettingsStore(sharedPrefs));
  sl.registerLazySingleton<PremiumService>(
    () => DemoPremiumService.enabled
        ? DemoPremiumService()
        : RevenueCatPremiumService(
            appUserId: () => sl<AiSettingsStore>().installId(),
          ),
  );

  final packageInfo = await PackageInfo.fromPlatform();
  sl.registerLazySingleton(() => packageInfo);

  // Database
  sl.registerLazySingleton<AppDatabase>(() => AppDatabase());

  // Repositories
  sl.registerLazySingleton<SalesRepository>(() => SalesRepositoryImpl(
        sl(),
        stockSettings: () => sl<PreferenceService>().getStockSettings(),
      ));
  sl.registerLazySingleton<ProductRepository>(() => ProductRepositoryImpl(sl()));
  sl.registerLazySingleton(() => StockService(products: sl(), sales: sl()));
  sl.registerLazySingleton<SettingsRepository>(() => SettingsRepositoryImpl(sl()));
  sl.registerLazySingleton<CustomerRepository>(() => CustomerRepositoryImpl(sl()));
  sl.registerLazySingleton<PaymentRepository>(() => PaymentRepositoryImpl(sl()));
  sl.registerLazySingleton<ShopProfileRepository>(() => ShopProfileRepositoryImpl(sl()));
  sl.registerLazySingleton<PurchaseRepository>(() => PurchaseRepositoryImpl(sl()));
  sl.registerLazySingleton<ExpenseRepository>(() => ExpenseRepositoryImpl(sl()));
  sl.registerLazySingleton<AssistantChatRepository>(
      () => AssistantChatRepositoryImpl(sl()));

  // Blocs
  sl.registerLazySingleton(() => LocaleCubit(sl()));
  sl.registerLazySingleton(() => SalesBloc(repository: sl()));
  sl.registerFactory(
      () => AnalyticsBloc(repository: sl(), expenseRepository: sl()));
  sl.registerFactory(() => CustomerBloc(repository: sl()));
  sl.registerFactory(() => ProductsBloc(repository: sl(), preferences: sl()));
  sl.registerLazySingleton(() => BackupService(
        db: sl(),
        sales: sl(),
        preferences: sl(),
        documentsDir: getApplicationDocumentsDirectory,
        tempDir: getTemporaryDirectory,
        appVersion: packageInfo.version,
        onRestored: _reloadAfterRestore,
      ));
  sl.registerLazySingleton(() => SyncBloc(backups: sl(), preferenceService: sl()));
}

/// After a restore: screens that watch the database update by themselves;
/// these load once, so they reload.
Future<void> _reloadAfterRestore() async {
  sl<LocaleCubit>().changeLocale(sl<PreferenceService>().getLanguageCode());
  final sales = sl<SalesBloc>();
  final state = sales.state;
  if (state is SalesLoaded && state.allDates) {
    sales.add(FetchSales.all());
  } else if (state is SalesLoaded && state.startDate != null && state.endDate != null) {
    sales.add(FetchSales.range(state.startDate!, state.endDate!));
  } else {
    sales.add(FetchSales(state is SalesLoaded ? state.date : null));
  }
}
