class GreetingCard {
  final String id;
  final String relation;
  final String senderName;
  final String message;
  final String imagePath;
  final List<String> imagePaths;
  final String audioPath;

  const GreetingCard({
    required this.id,
    required this.relation,
    required this.senderName,
    required this.message,
    required this.imagePath,
    this.imagePaths = const [],
    required this.audioPath,
  });

  List<String> get allImagePaths {
    final cleaned = imagePaths.where((p) => p.trim().isNotEmpty).toList();
    if (cleaned.isNotEmpty) return cleaned;
    if (imagePath.trim().isNotEmpty) return [imagePath];
    return [];
  }

  String get displayLabel {
    final r = relation.trim();
    final n = senderName.trim();
    if (r.isEmpty && n.isEmpty) return '사랑하는 가족';
    if (r.isEmpty) return n;
    if (n.isEmpty) return r;
    return '$r · $n';
  }

  Map<String, dynamic> toJson() {
    final paths = allImagePaths;
    return {
      'id': id,
      'relation': relation,
      'senderName': senderName,
      'message': message,
      'imagePath': paths.isNotEmpty ? paths.first : imagePath,
      'imagePaths': paths,
      'audioPath': audioPath,
    };
  }

  factory GreetingCard.fromJson(Map<String, dynamic> json) {
    final single = (json['imagePath'] as String?) ?? '';
    final rawList = json['imagePaths'];
    List<String> parsed = [];
    if (rawList is List) {
      parsed = rawList
          .whereType<String>()
          .where((p) => p.trim().isNotEmpty)
          .toList();
    }
    if (parsed.isEmpty && single.trim().isNotEmpty) {
      parsed = [single];
    }
    return GreetingCard(
      id: json['id'] as String,
      relation: (json['relation'] as String?) ?? '',
      senderName: (json['senderName'] as String?) ?? '',
      message: (json['message'] as String?) ?? '',
      imagePath: parsed.isNotEmpty ? parsed.first : single,
      imagePaths: parsed,
      audioPath: (json['audioPath'] as String?) ?? '',
    );
  }
}
