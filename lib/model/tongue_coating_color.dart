enum CoatingColorStatus { estimated, uncertain, unavailable }

/// Image-level color estimate, separate from coating presence and coverage.
class TongueCoatingColor {
  static const labels = ['black', 'grey', 'white', 'yellow'];
  static const _display = {
    'black': 'Đen',
    'grey': 'Xám',
    'white': 'Trắng',
    'yellow': 'Vàng',
  };

  final CoatingColorStatus status;
  final List<String> colors;
  final Map<String, double> scores;

  const TongueCoatingColor({
    required this.status,
    this.colors = const [],
    this.scores = const {},
  });

  String get displayLabel => switch (status) {
    CoatingColorStatus.estimated =>
      colors.map((color) => _display[color]!).join(', '),
    CoatingColorStatus.uncertain => 'Chưa đủ rõ',
    CoatingColorStatus.unavailable => 'Chưa phân tích được',
  };

  String get storageValue =>
      status == CoatingColorStatus.estimated ? colors.join(',') : status.name;

  Map<String, Object?> toJson() => {
    'status': status.name,
    'colors': colors,
    'scores': scores,
  };

  static TongueCoatingColor? fromJson(Object? value) {
    if (value is! Map) return null;
    final status = CoatingColorStatus.values
        .where((item) => item.name == value['status'])
        .firstOrNull;
    final rawColors = value['colors'];
    final rawScores = value['scores'];
    if (status == null || rawColors is! List || rawScores is! Map) return null;
    if (rawColors.any((color) => !labels.contains(color)) ||
        rawColors.toSet().length != rawColors.length ||
        (status == CoatingColorStatus.estimated && rawColors.isEmpty)) {
      return null;
    }
    final scores = <String, double>{};
    for (final entry in rawScores.entries) {
      final number = entry.value;
      if (!labels.contains(entry.key) ||
          number is! num ||
          !number.isFinite ||
          number < 0 ||
          number > 1) {
        return null;
      }
      scores[entry.key as String] = number.toDouble();
    }
    return TongueCoatingColor(
      status: status,
      colors: List<String>.unmodifiable(rawColors.cast<String>()),
      scores: Map.unmodifiable(scores),
    );
  }
}
