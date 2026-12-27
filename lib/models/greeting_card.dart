
class GreetingCard {
  final String id;
  final String relation;
  final String senderName;
  final String message;
  final String imagePath;
  final String audioPath;

  const GreetingCard({
    required this.id,
    required this.relation,
    required this.senderName,
    required this.message,
    required this.imagePath,
    required this.audioPath,
  });

  String get displayLabel {
    final r = relation.trim();
    final n = senderName.trim();
    if (r.isEmpty && n.isEmpty) return '사랑하는 가족';
    if (r.isEmpty) return n;
    if (n.isEmpty) return r;
    return '$r · $n';
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'relation': relation,
        'senderName': senderName,
        'message': message,
        'imagePath': imagePath,
        'audioPath': audioPath,
      };

  factory GreetingCard.fromJson(Map<String, dynamic> json) => GreetingCard(
        id: json['id'] as String,
        relation: (json['relation'] as String?) ?? '',
        senderName: (json['senderName'] as String?) ?? '',
        message: (json['message'] as String?) ?? '',
        imagePath: (json['imagePath'] as String?) ?? '',
        audioPath: (json['audioPath'] as String?) ?? '',
      );
}
