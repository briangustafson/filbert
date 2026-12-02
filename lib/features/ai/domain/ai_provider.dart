import 'ai_request.dart';

/// Where a hand-off goes (m4-design §5).
enum AiTarget {
  /// The share sheet (Android) or share menu (Mac).
  share,

  /// claude.ai in the browser, with the images saved to a folder (Mac).
  claude,

  /// chatgpt.com in the browser, with the images saved to a folder (Mac).
  chatGpt,
}

/// Sends an [AiRequest] to an AI (m4-design §6). M4 has one implementation,
/// `HandoffAiProvider` (T5), which hands it to another app or the browser;
/// a later API-key provider would return the answer instead (HLD §8.3).
abstract interface class AiProvider {
  /// The targets this platform offers, in the order the sheet shows them.
  List<AiTarget> get targets;

  /// Hands [request] to [target]. Completes once the hand-off has started;
  /// what the user does in the other app isn't known.
  Future<void> send(AiRequest request, {required AiTarget target});
}
