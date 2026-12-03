import 'package:flutter/material.dart';

import '../../../core/di/injection.dart';
import '../../../core/network/preference_service.dart';
import '../../../core/theme/app_toast.dart';
import '../../../core/utils/currency_utils.dart';
import '../../../core/utils/statement_pdf.dart';
import '../../../domain/entities/customer.dart';
import '../../../domain/repositories/customer_repository.dart';
import '../../../domain/repositories/shop_profile_repository.dart';
import '../../../l10n/gen_l10n/app_localizations.dart';
import '../../common/date_options_sheet.dart';

/// "Statement" on the customer page: asks for the period (date range, one
/// day or complete history), then builds the PDF statement and opens the
/// share sheet.
Future<void> openCustomerStatement(
  BuildContext context,
  CustomerSummary summary,
) {
  final l10n = AppLocalizations.of(context);
  return showDateOptionsSheet(
    context: context,
    selected: DateOption.none,
    daySubtitle: l10n?.statementDaySubtitle ?? 'Transactions on a single day',
    completeHistorySubtitle:
        l10n?.statementAllSubtitle ?? 'Every transaction from the start',
    onRange: (r) => _share(context, summary, r.start, r.end),
    onDate: (d) => _share(context, summary, d, d),
    onCompleteHistory: () => _share(context, summary, null, null),
  );
}

Future<void> _share(
  BuildContext context,
  CustomerSummary summary,
  DateTime? from,
  DateTime? to,
) async {
  final id = summary.id;
  final l10n = AppLocalizations.of(context);
  try {
    final entries =
        await sl<CustomerRepository>().getStatement(id, from: from, to: to);
    final shop = await sl<ShopProfileRepository>().get();
    final indian = sl<PreferenceService>().getNumberFormat() == 'indian';
    final symbol = CurrencyUtils.currencySymbol;
    await StatementPdf.share(
      shop: shop,
      customer: summary.customer,
      entries: entries,
      from: from,
      to: to,
      money: (v) => statementMoney(v, symbol: symbol, indian: indian),
    );
  } catch (_) {
    if (!context.mounted) return;
    AppToast.showError(
      context,
      title: l10n?.statementFailed ?? 'Could not create the statement.',
    );
  }
}
