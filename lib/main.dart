import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:toastification/toastification.dart';
import 'package:shared_preferences/shared_preferences.dart'; // Import shared_preferences
import 'package:firebase_core/firebase_core.dart';
import 'firebase_options.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'l10n/gen_l10n/app_localizations.dart';
import 'logic/locale/locale_cubit.dart';
import 'core/network/preference_service.dart';
import 'core/theme/app_theme.dart';
import 'core/layout/adaptive.dart';
import 'core/di/injection.dart';
import 'presentation/sales/pages/sales_list_page.dart';
import 'presentation/onboarding/language_selection_page.dart';
import 'domain/premium/premium.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  await SharedPreferences.getInstance();

  // Phones stay portrait; tablets (iPad, Android tablets) rotate freely.
  // Not awaited: iOS can time out on this call and never answer, which
  // would leave the app on a black screen.
  final view = WidgetsBinding.instance.platformDispatcher.views.first;
  final shortestSide = view.physicalSize.shortestSide / view.devicePixelRatio;
  if (shortestSide < Adaptive.tabletWidth) {
    unawaited(
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
        DeviceOrientation.portraitDown,
      ]),
    );
  }

  // ✅ Make Flutter render behind system bars (edge-to-edge)
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);

  // ✅ Make status bar and nav bar transparent with no tint
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarDividerColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      systemNavigationBarIconBrightness: Brightness.dark,
    ),
  );

  await initInjection();
  // Premium connects to the store in the background; nothing waits on it.
  unawaited(sl<PremiumService>().start());
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    final isFirstLaunch = sl<PreferenceService>().isFirstLaunch();

    return BlocProvider<LocaleCubit>.value(
      value: sl<LocaleCubit>(),
      child: BlocBuilder<LocaleCubit, Locale>(
        builder: (context, localeState) {
          return ToastificationWrapper(
            child: MaterialApp(
              title: 'Salescheck',
              theme: AppTheme.lightTheme,
              darkTheme: AppTheme.darkTheme,
              themeMode: ThemeMode.system,
              debugShowCheckedModeBanner: false,
              locale: localeState,
              localizationsDelegates: const [
                AppLocalizations.delegate,
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              supportedLocales: AppLocalizations.supportedLocales,
              // Tablets: real-width layout, slightly zoomed (see TabletZoom).
              builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
                value:
                    (Theme.of(context).brightness == Brightness.dark
                            ? SystemUiOverlayStyle.light
                            : SystemUiOverlayStyle.dark)
                        .copyWith(
                          statusBarColor: Colors.transparent,
                          systemNavigationBarColor: Colors.transparent,
                          systemNavigationBarDividerColor: Colors.transparent,
                        ),
                // Tablets lay out at their real width, drawn slightly larger.
                child: TabletZoom(child: child!),
              ),
              home: isFirstLaunch
                  ? const LanguageSelectionPage()
                  : const SalesListPage(),
            ),
          );
        },
      ),
    );
  }
}
