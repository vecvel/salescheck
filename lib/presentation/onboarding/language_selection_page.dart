import '../../core/layout/adaptive.dart';
import 'package:flutter/material.dart';
import '../../core/theme/app_icons.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../../core/theme/colors.dart';
import '../../core/di/injection.dart';
import '../../core/network/preference_service.dart';
import '../../logic/locale/locale_cubit.dart';
import '../common/bottom_dock.dart';
import '../sales/pages/sales_list_page.dart';

/// App logo mark, same construction as the home header.
String _logoSvg(AppPalette p) =>
    '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="90 80 360 330">
  <g fill="${_hex(p.accentInk)}">
    <rect x="140" y="270" width="50" height="110" rx="25"/>
    <rect x="215" y="190" width="50" height="190" rx="25"/>
    <rect x="290" y="110" width="50" height="270" rx="25"/>
  </g>
  <path d="M235 320L320 370L420 160" fill="none" stroke="${_hex(p.page)}" stroke-width="74" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M235 320L320 370L420 160" fill="none" stroke="${_hex(p.accentInk)}" stroke-width="50" stroke-linecap="round" stroke-linejoin="round"/>
</svg>
''';

String _hex(Color c) =>
    '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

class LanguageModel {
  final String code;
  final String shortCode;
  final String name;
  final String nativeName;

  const LanguageModel({
    required this.code,
    required this.shortCode,
    required this.name,
    required this.nativeName,
  });
}

/// First-launch language choice. Settings changes the language with a
/// bottom sheet that reuses [supportedLanguages].
class LanguageSelectionPage extends StatefulWidget {
  const LanguageSelectionPage({super.key});

  static const List<LanguageModel> supportedLanguages = [
    LanguageModel(
      code: 'en',
      shortCode: 'EN',
      name: 'English',
      nativeName: 'English',
    ),
    LanguageModel(
      code: 'hi',
      shortCode: 'हिं',
      name: 'Hindi',
      nativeName: 'हिंदी',
    ),
    LanguageModel(
      code: 'bn',
      shortCode: 'বাং',
      name: 'Bengali',
      nativeName: 'বাংলা',
    ),
    LanguageModel(
      code: 'as',
      shortCode: 'অস',
      name: 'Assamese',
      nativeName: 'অসমীয়া',
    ),
  ];

  @override
  State<LanguageSelectionPage> createState() => _LanguageSelectionPageState();
}

class _LanguageSelectionPageState extends State<LanguageSelectionPage> {
  late String _selectedCode;

  @override
  void initState() {
    super.initState();
    _selectedCode = context.read<LocaleCubit>().state.languageCode;
  }

  void _onContinue() async {
    final localeCubit = context.read<LocaleCubit>();
    final prefService = sl<PreferenceService>();
    await prefService.setFirstLaunchCompleted();
    localeCubit.changeLocale(_selectedCode);

    if (!mounted) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (context) => const SalesListPage()),
    );
  }

  void _select(String code) {
    setState(() {
      _selectedCode = code;
    });
    context.read<LocaleCubit>().changeLocale(code);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    const languages = LanguageSelectionPage.supportedLanguages;

    return Scaffold(
      backgroundColor: p.page,
      body: SafeArea(
        bottom: false,
        // On tablets the options and Continue sit in a centred column.
        child: ReadableGutter(
          maxWidth: 560,
          builder: (context, gutter) => DockScope(child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: DockScrollArea(child: ListView(
                  padding: EdgeInsets.fromLTRB(gutter, 8, gutter, 16),
                  children: [
                    ...[
                      const SizedBox(height: 32),
                      Center(
                        child: SvgPicture.string(
                          _logoSvg(p),
                          width: 64,
                          height: 64,
                        ),
                      ),
                      const SizedBox(height: 20),
                      Text(
                        'Welcome to Salescheck',
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                          color: p.textPrimary,
                          letterSpacing: -0.5,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Choose your preferred language',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 14, color: p.textSecondary),
                      ),
                      const SizedBox(height: 32),
                    ],
                    Padding(
                      padding: const EdgeInsets.only(left: 4, bottom: 8),
                      child: Text(
                        'Available Languages',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 13, color: p.textTertiary),
                      ),
                    ),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(18),
                      child: Container(
                        color: p.card,
                        child: Column(
                          children: [
                            for (int i = 0; i < languages.length; i++) ...[
                              _LanguageRow(
                                language: languages[i],
                                selected: _selectedCode == languages[i].code,
                                onTap: () => _select(languages[i].code),
                              ),
                              if (i < languages.length - 1)
                                Container(height: 1, color: p.separator),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                )),
              ),
              BottomDock(
                left: gutter,
                right: gutter,
                child: GestureDetector(
                  onTap: _onContinue,
                  behavior: HitTestBehavior.opaque,
                  child: Container(
                    height: 48,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: p.accentDeep,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      'Continue',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: p.onAccent,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          )),
        ),
      ),
    );
  }
}

class _LanguageRow extends StatelessWidget {
  final LanguageModel language;
  final bool selected;
  final VoidCallback onTap;

  const _LanguageRow({
    required this.language,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        color: selected ? p.tint(p.card) : Colors.transparent,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                // On the tinted selected row, a stronger tint keeps the tile visible.
                color: selected
                    ? p.accentInk.withValues(alpha: 0.16)
                    : p.fieldOnCard,
                borderRadius: BorderRadius.circular(10),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  language.shortCode,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: selected ? p.accentInk : p.textSecondary,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    language.nativeName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: selected ? p.accentInk : p.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    language.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, color: p.textTertiary),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            SizedBox(
              width: 24,
              child: selected
                  ? AppIcon(AppIcons.check, size: 22, color: p.accentInk)
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}
