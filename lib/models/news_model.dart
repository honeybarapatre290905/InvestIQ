class NewsArticle {
  const NewsArticle({
    required this.title,
    required this.imageUrl,
    required this.source,
    required this.summary,
    required this.url,
    required this.publishedAt,
  });

  final String title;
  final String imageUrl;
  final String source;
  final String summary;
  final String url;
  final DateTime publishedAt;

  factory NewsArticle.fromJson(Map<String, dynamic> json) {
    return NewsArticle(
      title: (json['headline'] as String? ?? '').trim(),
      imageUrl: (json['image'] as String? ?? '').trim(),
      source: (json['source'] as String? ?? 'Finnhub').trim(),
      summary: (json['summary'] as String? ?? '').trim(),
      url: (json['url'] as String? ?? '').trim(),
      publishedAt: _parsePublishedAt(json['datetime']),
    );
  }

  static DateTime _parsePublishedAt(dynamic value) {
    final int? timestamp = switch (value) {
      int rawValue => rawValue,
      double rawValue => rawValue.toInt(),
      String rawValue => int.tryParse(rawValue),
      _ => null,
    };

    if (timestamp == null || timestamp <= 0) {
      return DateTime.now();
    }

    final int millisecondsSinceEpoch = timestamp > 9999999999
        ? timestamp
        : timestamp * 1000;

    return DateTime.fromMillisecondsSinceEpoch(
      millisecondsSinceEpoch,
      isUtc: true,
    ).toLocal();
  }
}
