import 'package:speech_to_text/speech_to_text.dart';

/// Why speech can't start.
enum SpeechProblem {
  /// The user said no to the microphone or speech permission.
  denied,

  /// This phone has no speech recogniser.
  unavailable,
}

/// Speaking to the Assistant: the phone's own speech-to-text. Behind an
/// interface so tests can fake it.
abstract interface class AssistantSpeech {
  /// Asks for permission the first time. Null when ready, else why not.
  Future<SpeechProblem?> prepare();

  /// Listens in [localeId] (or the phone's default). [onText] gets the
  /// words so far, with `done` true for the final result; [onStopped]
  /// fires when listening ends for any reason.
  Future<void> listen({
    required String? localeId,
    required void Function(String text, bool done) onText,
    required void Function() onStopped,
  });

  Future<void> stop();

  /// The recogniser locale closest to the app's language, if the phone
  /// has one: en → en_IN, hi → hi_IN, bn → bn_IN, as → as_IN.
  Future<String?> localeFor(String languageCode);
}

class PhoneSpeech implements AssistantSpeech {
  final SpeechToText _speech;
  bool _ready = false;
  void Function()? _onStopped;

  PhoneSpeech([SpeechToText? speech]) : _speech = speech ?? SpeechToText();

  @override
  Future<SpeechProblem?> prepare() async {
    if (_ready) return null;
    try {
      _ready = await _speech.initialize(
        onStatus: (status) {
          if (status == SpeechToText.notListeningStatus ||
              status == SpeechToText.doneStatus) {
            _onStopped?.call();
          }
        },
        onError: (_) => _onStopped?.call(),
      );
    } catch (_) {
      _ready = false;
    }
    if (_ready) return null;
    // initialize() is false both when permission is refused and when there
    // is no recogniser; a refusal is the common case on a normal phone.
    final hasPermission = await _speech.hasPermission;
    return hasPermission ? SpeechProblem.unavailable : SpeechProblem.denied;
  }

  @override
  Future<void> listen({
    required String? localeId,
    required void Function(String text, bool done) onText,
    required void Function() onStopped,
  }) async {
    _onStopped = onStopped;
    await _speech.listen(
      onResult: (r) => onText(r.recognizedWords, r.finalResult),
      listenOptions: SpeechListenOptions(
        localeId: localeId,
        partialResults: true,
        cancelOnError: true,
        listenMode: ListenMode.dictation,
        // Shopkeepers pause mid-sentence ("two kurta… for Ritu").
        pauseFor: const Duration(seconds: 3),
        listenFor: const Duration(seconds: 60),
      ),
    );
  }

  @override
  Future<void> stop() => _speech.stop();

  @override
  Future<String?> localeFor(String languageCode) async {
    if (!_ready) return null;
    final locales = await _speech.locales();
    String norm(String id) => id.replaceAll('-', '_').toLowerCase();
    final wanted = '${languageCode}_in';
    for (final l in locales) {
      if (norm(l.localeId) == wanted) return l.localeId;
    }
    for (final l in locales) {
      if (norm(l.localeId).startsWith('${languageCode}_')) return l.localeId;
    }
    return null;
  }
}
