import 'messages.dart';

/// A provider's chat model behind one interface. Adapters turn
/// [AiChatRequest] into the provider's wire format and the answer back
/// into [AiReply].
abstract interface class AiChatModel {
  Future<AiReply> complete(AiChatRequest request);

  /// Model ids this key can use, for the "Load models" picker. Empty when
  /// the provider has no listing endpoint.
  Future<List<String>> listModels();
}
