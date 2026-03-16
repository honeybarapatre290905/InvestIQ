import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:investiq/models/news_model.dart';

class NewsServiceException implements Exception {
  const NewsServiceException(this.message);

  final String message;

  @override
  String toString() => message;
}

class NewsService {
  NewsService({http.Client? client, String? apiKey})
    : _client = client ?? http.Client(),
      _apiKey =
          (apiKey ??
                  const String.fromEnvironment(
                    'FINNHUB_API_KEY',
                    defaultValue: 'd6q5hm9r01qhcrmivdvgd6q5hm9r01qhcrmive00',
                  ))
              .trim();

  static const String _companySymbol = 'GOOGL';
  static const String _fromDate = '2026-03-01';
  static const String _toDate = '2026-03-14';

  final http.Client _client;
  final String _apiKey;

  Future<List<NewsArticle>> fetchLatestNews() async {
    if (_apiKey.isEmpty) {
      throw const NewsServiceException(
        'Finnhub API key is missing. Launch InvestIQ with '
        '--dart-define=FINNHUB_API_KEY=your_api_key.',
      );
    }

    final Uri uri = Uri.https(
      'finnhub.io',
      '/api/v1/company-news',
      <String, String>{
        'symbol': _companySymbol,
        'from': _fromDate,
        'to': _toDate,
        'token': _apiKey,
      },
    );

    try {
      final http.Response response = await _client
          .get(
            uri,
            headers: const <String, String>{'Accept': 'application/json'},
          )
          .timeout(const Duration(seconds: 15));

      if (response.statusCode != 200) {
        throw NewsServiceException(
          'Finnhub returned status code ${response.statusCode}.',
        );
      }

      final dynamic decoded = jsonDecode(response.body);
      if (decoded is! List<dynamic>) {
        throw const NewsServiceException(
          'Finnhub returned an unexpected news response.',
        );
      }

      final List<NewsArticle> articles = decoded
          .whereType<Map<dynamic, dynamic>>()
          .map(
            (Map<dynamic, dynamic> article) =>
                NewsArticle.fromJson(Map<String, dynamic>.from(article)),
          )
          .where(
            (NewsArticle article) =>
                article.title.isNotEmpty && article.url.isNotEmpty,
          )
          .toList(growable: false);

      if (articles.isEmpty) {
        throw const NewsServiceException(
          'No GOOGL company news is available for 2026-03-01 through 2026-03-14.',
        );
      }

      return articles;
    } on TimeoutException {
      throw const NewsServiceException(
        'News loading timed out. Please try again in a moment.',
      );
    } on FormatException {
      throw const NewsServiceException(
        'InvestIQ could not read the Finnhub news response.',
      );
    } on http.ClientException catch (error) {
      throw NewsServiceException(
        'Unable to connect to Finnhub: ${error.message}',
      );
    }
  }
}
