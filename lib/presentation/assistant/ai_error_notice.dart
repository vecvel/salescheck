import 'package:salescheck_ai/salescheck_ai.dart';

import '../../l10n/gen_l10n/app_localizations.dart';
import 'ai_provider_form_sheet.dart' show aiErrorText;

/// What a button on an error notice does.
enum AiNoticeAction {
  /// Send the last message again.
  retry,

  /// Open the AI provider settings, to fix the key or model.
  providers,
}

/// The text and buttons for a failed Assistant request. The settings are
/// only offered first when they can fix the problem (a bad key or model).
class AiErrorNotice {
  final String text;
  final AiNoticeAction primary;
  final String primaryLabel;
  final AiNoticeAction? secondary;
  final String? secondaryLabel;

  const AiErrorNotice({
    required this.text,
    required this.primary,
    required this.primaryLabel,
    this.secondary,
    this.secondaryLabel,
  });
}

AiErrorNotice aiErrorNotice(AppLocalizations? l10n, AiException e) {
  final tryAgain = l10n?.assistantTryAgain ?? 'Try again';
  final settings = l10n?.assistantAiSettings ?? 'AI settings';
  return switch (e.kind) {
    AiErrorKind.network => AiErrorNotice(
      text: aiErrorText(l10n, e),
      primary: AiNoticeAction.retry,
      primaryLabel: tryAgain,
    ),
    // Retrying with the same bad key or model cannot work.
    AiErrorKind.auth || AiErrorKind.model => AiErrorNotice(
      text: aiErrorText(l10n, e),
      primary: AiNoticeAction.providers,
      primaryLabel: settings,
    ),
    _ => AiErrorNotice(
      text: aiErrorText(l10n, e),
      primary: AiNoticeAction.retry,
      primaryLabel: tryAgain,
      secondary: AiNoticeAction.providers,
      secondaryLabel: settings,
    ),
  };
}
