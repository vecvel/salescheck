import 'package:flutter_test/flutter_test.dart';
import 'package:salescheck_ai/salescheck_ai.dart';
import 'package:vecvel_daily_sales/presentation/assistant/ai_error_notice.dart';

void main() {
  AiErrorNotice notice(AiException e) => aiErrorNotice(null, e);

  test('a lost connection only offers Try again, never the settings', () {
    final n = notice(const AiException(AiErrorKind.network, 'offline'));
    expect(n.primary, AiNoticeAction.retry);
    expect(n.secondary, isNull);
  });

  test('a rejected key or model goes to AI settings', () {
    for (final kind in [AiErrorKind.auth, AiErrorKind.model]) {
      final n = notice(AiException(kind, 'x'));
      expect(n.primary, AiNoticeAction.providers);
      expect(n.primaryLabel, 'AI settings');
      expect(n.secondary, isNull);
    }
  });

  test('out of credit on your key: Try again, then AI settings', () {
    const e = AiException(AiErrorKind.rateLimit, 'no credit', statusCode: 402);
    final n = notice(e);
    expect(n.text, contains('no credit left'));
    expect(n.primary, AiNoticeAction.retry);
    expect(n.secondary, AiNoticeAction.providers);
  });

  test('a provider problem retries first, with the settings second', () {
    final n = notice(
      const AiException(AiErrorKind.provider, 'upstream', statusCode: 502),
    );
    expect(n.primary, AiNoticeAction.retry);
    expect(n.secondary, AiNoticeAction.providers);
  });
}
