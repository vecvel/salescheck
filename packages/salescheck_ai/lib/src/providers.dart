import 'package:dio/dio.dart';

import 'adapters/anthropic.dart';
import 'adapters/gemini.dart';
import 'adapters/openai_compatible.dart';
import 'chat_model.dart';

/// Which wire format a provider speaks.
enum AiWire { openAiCompatible, anthropic, gemini }

/// The providers the settings screen offers.
enum AiProviderKind {
  gemini,
  claude,
  openai,
  grok,
  openrouter,

  /// Any OpenAI-compatible endpoint: name, URL, key and model.
  custom,
}

/// Fixed facts about a provider kind.
class AiProviderPreset {
  final AiProviderKind kind;
  final String label;
  final AiWire wire;

  /// Empty for [AiProviderKind.custom] (the user types it).
  final String baseUrl;

  /// Where to create an API key, for the settings screen's help link.
  final String? keyPageUrl;

  const AiProviderPreset({
    required this.kind,
    required this.label,
    required this.wire,
    required this.baseUrl,
    this.keyPageUrl,
  });

  static const all = <AiProviderKind, AiProviderPreset>{
    AiProviderKind.gemini: AiProviderPreset(
      kind: AiProviderKind.gemini,
      label: 'Gemini',
      wire: AiWire.gemini,
      baseUrl: 'https://generativelanguage.googleapis.com/v1beta',
      keyPageUrl: 'https://aistudio.google.com/apikey',
    ),
    AiProviderKind.claude: AiProviderPreset(
      kind: AiProviderKind.claude,
      label: 'Claude',
      wire: AiWire.anthropic,
      baseUrl: 'https://api.anthropic.com',
      keyPageUrl: 'https://console.anthropic.com/settings/keys',
    ),
    AiProviderKind.openai: AiProviderPreset(
      kind: AiProviderKind.openai,
      label: 'OpenAI',
      wire: AiWire.openAiCompatible,
      baseUrl: 'https://api.openai.com/v1',
      keyPageUrl: 'https://platform.openai.com/api-keys',
    ),
    AiProviderKind.grok: AiProviderPreset(
      kind: AiProviderKind.grok,
      label: 'Grok',
      wire: AiWire.openAiCompatible,
      baseUrl: 'https://api.x.ai/v1',
      keyPageUrl: 'https://console.x.ai',
    ),
    AiProviderKind.openrouter: AiProviderPreset(
      kind: AiProviderKind.openrouter,
      label: 'OpenRouter',
      wire: AiWire.openAiCompatible,
      baseUrl: 'https://openrouter.ai/api/v1',
      keyPageUrl: 'https://openrouter.ai/keys',
    ),
    AiProviderKind.custom: AiProviderPreset(
      kind: AiProviderKind.custom,
      label: 'Custom',
      wire: AiWire.openAiCompatible,
      baseUrl: '',
    ),
  };

  static AiProviderPreset of(AiProviderKind kind) => all[kind]!;
}

/// A saved provider. The API key is NOT part of this: it lives in secure
/// storage under [id] and is passed to [buildChatModel] separately.
class AiProviderConfig {
  final String id;
  final AiProviderKind kind;

  /// Shown in the list; for presets it defaults to the preset label.
  final String name;
  final String baseUrl;
  final String model;

  const AiProviderConfig({
    required this.id,
    required this.kind,
    required this.name,
    required this.baseUrl,
    required this.model,
  });

  AiProviderPreset get preset => AiProviderPreset.of(kind);

  AiProviderConfig copyWith({String? name, String? baseUrl, String? model}) =>
      AiProviderConfig(
        id: id,
        kind: kind,
        name: name ?? this.name,
        baseUrl: baseUrl ?? this.baseUrl,
        model: model ?? this.model,
      );

  Map<String, Object?> toJson() => {
    'id': id,
    'kind': kind.name,
    'name': name,
    'baseUrl': baseUrl,
    'model': model,
  };

  /// Null when the entry is unreadable or of a kind this version lacks.
  static AiProviderConfig? fromJson(Object? json) {
    if (json is! Map) return null;
    final kind = AiProviderKind.values
        .where((k) => k.name == json['kind'])
        .firstOrNull;
    final id = json['id'];
    if (kind == null || id is! String || id.isEmpty) return null;
    return AiProviderConfig(
      id: id,
      kind: kind,
      name: (json['name'] as String?) ?? AiProviderPreset.of(kind).label,
      baseUrl:
          (json['baseUrl'] as String?) ?? AiProviderPreset.of(kind).baseUrl,
      model: (json['model'] as String?) ?? '',
    );
  }
}

/// Builds the chat model for a saved provider, with its [apiKey].
AiChatModel buildChatModel(
  AiProviderConfig config, {
  String? apiKey,
  Dio? dio,
}) {
  final base = config.baseUrl.trim();
  if (base.isEmpty) {
    throw ArgumentError('No endpoint set for ${config.name}.');
  }
  final key = apiKey?.trim() ?? '';
  if (key.isEmpty) throw ArgumentError('No API key for ${config.name}.');
  final model = config.model.trim();
  return switch (config.preset.wire) {
    AiWire.anthropic => AnthropicModel(
      baseUrl: base,
      model: model,
      apiKey: key,
      dio: dio,
    ),
    AiWire.gemini => GeminiModel(
      baseUrl: base,
      model: model,
      apiKey: key,
      dio: dio,
    ),
    AiWire.openAiCompatible => OpenAiCompatibleModel(
      baseUrl: base,
      model: model,
      apiKey: key,
      useMaxCompletionTokens: config.kind == AiProviderKind.openai,
      dio: dio,
    ),
  };
}
