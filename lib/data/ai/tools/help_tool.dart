import 'package:salescheck_ai/salescheck_ai.dart';

import '../help/app_guide.dart';
import 'common.dart';

/// One how-to in the built-in guide. [keywords] carry the words people use
/// for it, synonyms included, since search is by words, not meaning.
class AppHelpArticle {
  final String id;
  final String title;
  final List<String> keywords;
  final String body;

  const AppHelpArticle({
    required this.id,
    required this.title,
    required this.keywords,
    required this.body,
  });
}

/// A small keyword search over [articles], all on the phone. The guide is
/// a few dozen short entries, so plain word matching is enough: no
/// embeddings or model downloads.
class AppHelpIndex {
  final List<AppHelpArticle> articles;
  final List<_Entry> _entries;

  AppHelpIndex(this.articles)
    : _entries = [
        for (final a in articles)
          _Entry(
            a,
            keywords: {for (final k in a.keywords) ..._terms(k)},
            title: _terms(a.title).toSet(),
            body: _terms(a.body).toSet(),
          ),
      ];

  /// Best matches first, at most [limit]; weaker matches than half the
  /// best are left out so one stray word doesn't pull in an article.
  List<AppHelpArticle> search(String query, {int limit = 3}) {
    final terms = _terms(query).toSet();
    if (terms.isEmpty) return const [];
    final scored = <(AppHelpArticle, int)>[];
    for (final e in _entries) {
      var score = 0;
      for (final t in terms) {
        if (e.keywords.contains(t)) {
          score += 3;
        } else if (e.title.contains(t)) {
          score += 2;
        } else if (e.body.contains(t)) {
          score += 1;
        }
      }
      if (score > 0) scored.add((e.article, score));
    }
    if (scored.isEmpty) return const [];
    scored.sort((a, b) => b.$2.compareTo(a.$2));
    final best = scored.first.$2;
    return [
      for (final (article, score) in scored.take(limit))
        if (score * 2 >= best && score >= 2) article,
    ];
  }

  static const _stop = {
    'a', 'an', 'the', 'i', 'me', 'my', 'we', 'our', 'you', 'your', 'to',
    'do', 'does', 'did', 'how', 'can', 'could', 'is', 'are', 'was', 'be',
    'of', 'in', 'on', 'for', 'and', 'or', 'it', 'this', 'that', 'what',
    'where', 'when', 'with', 'from', 'app', 'salescheck', 'please', 'want',
    'need', 'way', 'there', 'any', 'some', 'get', 'use', 'using', 'about',
  };

  /// Lower-case words without common endings, so "customers" finds
  /// "customer" and "editing" finds "edit".
  static List<String> _terms(String text) => [
    for (final w in text.toLowerCase().split(RegExp(r'[^a-z0-9]+')))
      if (w.length > 1 && !_stop.contains(w)) _stem(w),
  ];

  static String _stem(String w) {
    for (final end in const ['ing', 'ies', 'ed', 'es', 's']) {
      if (w.length > end.length + 2 && w.endsWith(end)) {
        final root = w.substring(0, w.length - end.length);
        return end == 'ies' ? '${root}y' : root;
      }
    }
    return w;
  }
}

class _Entry {
  final AppHelpArticle article;
  final Set<String> keywords;
  final Set<String> title;
  final Set<String> body;
  _Entry(
    this.article, {
    required this.keywords,
    required this.title,
    required this.body,
  });
}

/// How to use Salescheck, from the built-in guide.
class AppHelpTool extends AiTool {
  final AppHelpIndex index;
  AppHelpTool([AppHelpIndex? index])
    : index = index ?? AppHelpIndex(salescheckGuide);

  @override
  AiToolKind get kind => AiToolKind.read;

  @override
  AiToolSpec get spec => const AiToolSpec(
    name: 'app_help',
    description:
        'Searches the Salescheck user guide: how to do things in the app '
        '(add a sale, edit a product, receive a payment, change language, '
        'back up, and so on). Use it for every "how do I…" or "where is…" '
        'question and answer only from what it returns, in the user\'s '
        'language. Search in English keywords even when the user writes in '
        'another language. If it finds nothing, say you are not sure.',
    parameters: {
      'type': 'object',
      'properties': {
        'query': {
          'type': 'string',
          'description':
              'A few English keywords, e.g. "edit sale", "receive payment", '
              '"low stock threshold".',
        },
      },
      'required': ['query'],
    },
  );

  @override
  Future<Object?> run(Map<String, Object?> args) async {
    final found = index.search(args.optString('query') ?? '');
    if (found.isEmpty) {
      return {
        'found': false,
        'note': 'Nothing in the guide matches. Say you are not sure.',
      };
    }
    return {
      'found': true,
      'articles': [
        for (final a in found) {'title': a.title, 'steps': a.body},
      ],
    };
  }
}
