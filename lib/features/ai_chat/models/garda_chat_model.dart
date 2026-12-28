class GardaChatMessage {
  final String id;
  final String text;
  final bool isUser;
  final DateTime timestamp;
  final String sessionId;

  GardaChatMessage({
    required this.id,
    required this.text,
    required this.isUser,
    required this.timestamp,
    required this.sessionId,
  });
}
