/// Salescheck's AI engine.
///
/// - [AiEngine] runs a conversation with tool calling: reads run directly,
///   writes come back as [AiProposal]s and wait for the user.
/// - [buildChatModel] turns a saved [AiProviderConfig] into an
///   [AiChatModel] for Gemini, Claude, OpenAI, Grok,
///   OpenRouter or a custom OpenAI-compatible endpoint.
library;

export 'src/adapters/anthropic.dart' show AnthropicModel;
export 'src/adapters/gemini.dart' show GeminiModel;
export 'src/adapters/http.dart' show createAiDio;
export 'src/adapters/openai_compatible.dart' show OpenAiCompatibleModel;
export 'src/chat_model.dart';
export 'src/connection_test.dart';
export 'src/engine.dart';
export 'src/errors.dart';
export 'src/messages.dart';
export 'src/providers.dart';
export 'src/tools.dart';
