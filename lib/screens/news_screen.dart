part of 'user_dashboard_screen.dart';

class NewsScreen extends StatefulWidget {
  const NewsScreen({super.key});

  @override
  State<NewsScreen> createState() => _NewsScreenState();
}

class _NewsScreenState extends State<NewsScreen> {
  late final NewsService _newsService;
  late Future<List<NewsArticle>> _newsFuture;

  @override
  void initState() {
    super.initState();
    _newsService = NewsService();
    _newsFuture = _newsService.fetchLatestNews();
  }

  void _retryLoad() {
    setState(() {
      _newsFuture = _newsService.fetchLatestNews();
    });
  }

  Future<void> _openArticle(NewsArticle article) async {
    final Uri? articleUri = Uri.tryParse(article.url);
    if (articleUri == null || !articleUri.hasScheme) {
      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('This article link is not available.')),
      );
      return;
    }

    final bool launched = await launchUrl(
      articleUri,
      mode: LaunchMode.externalApplication,
    );

    if (launched || !mounted) {
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Unable to open the article right now.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final User? currentUser = FirebaseService.instance.auth.currentUser;

    if (currentUser == null) {
      _scheduleLoginRedirect(context);
      return const _InvestorStateScaffold(
        title: 'Authentication required',
        message: 'Redirecting you to the login screen.',
      );
    }

    return _InvestorScaffold(
      currentTab: _InvestorTab.news,
      appBar: _buildInvestorPageAppBar(context, 'Stock Market News'),
      child: FutureBuilder<List<NewsArticle>>(
        future: _newsFuture,
        builder: (BuildContext context, AsyncSnapshot<List<NewsArticle>> snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting &&
              !snapshot.hasData) {
            return const Center(
              child: CircularProgressIndicator(color: Color(0xFF38BDF8)),
            );
          }

          if (snapshot.hasError) {
            return _NewsErrorState(
              message: _newsErrorMessage(snapshot.error),
              onRetry: _retryLoad,
            );
          }

          final List<NewsArticle> articles = snapshot.data ?? <NewsArticle>[];
          if (articles.isEmpty) {
            return ListView(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 110),
              children: const [
                _EmptySection(
                  title: 'No news available',
                  message:
                      'Latest stock market headlines will appear here when Finnhub returns fresh updates.',
                ),
              ],
            );
          }

          return ListView.separated(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 110),
            itemCount: articles.length,
            separatorBuilder: (_, __) => const SizedBox(height: 16),
            itemBuilder: (BuildContext context, int index) {
              final NewsArticle article = articles[index];

              return _NewsArticleCard(
                article: article,
                onTap: () => _openArticle(article),
              );
            },
          );
        },
      ),
    );
  }
}

class _NewsArticleCard extends StatelessWidget {
  const _NewsArticleCard({required this.article, required this.onTap});

  final NewsArticle article;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(28),
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: _GlassCard(
          accent: const Color(0xFF38BDF8),
          padding: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _NewsArticleImage(imageUrl: article.imageUrl),
              Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      article.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            article.source,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.68),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          _formatNewsPublishedAt(article.publishedAt),
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.56),
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      article.summary.isNotEmpty
                          ? article.summary
                          : 'Tap to open the full market update in your browser.',
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.74),
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NewsArticleImage extends StatelessWidget {
  const _NewsArticleImage({required this.imageUrl});

  final String imageUrl;

  @override
  Widget build(BuildContext context) {
    if (imageUrl.trim().isEmpty) {
      return const _NewsArticleImagePlaceholder();
    }

    return SizedBox(
      height: 200,
      width: double.infinity,
      child: Image.network(
        imageUrl,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => const _NewsArticleImagePlaceholder(),
      ),
    );
  }
}

class _NewsArticleImagePlaceholder extends StatelessWidget {
  const _NewsArticleImagePlaceholder();

  static const String _fallbackAssetPath =
      'assets/images/default_stock_news.png';

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 200,
      width: double.infinity,
      child: Image.asset(
        _fallbackAssetPath,
        fit: BoxFit.cover,
      ),
    );
  }
}

class _NewsErrorState extends StatelessWidget {
  const _NewsErrorState({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 110),
      children: [
        _GlassCard(
          accent: const Color(0xFFF59E0B),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(
                    Icons.warning_amber_rounded,
                    color: Color(0xFFFBBF24),
                    size: 28,
                  ),
                  SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Unable to load market news',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                message,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.74),
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: onRetry,
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF38BDF8),
                  foregroundColor: Colors.white,
                ),
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

String _formatNewsPublishedAt(DateTime publishedAt) {
  final Duration difference = DateTime.now().difference(publishedAt);

  if (difference.inMinutes <= 1) {
    return 'Just now';
  }

  if (difference.inMinutes < 60) {
    return '${difference.inMinutes} min ago';
  }

  if (difference.inHours < 24) {
    return '${difference.inHours} hr ago';
  }

  if (difference.inDays < 7) {
    final int days = difference.inDays;
    final String suffix = days == 1 ? '' : 's';
    return '$days day$suffix ago';
  }

  return DateFormat('dd MMM yyyy').format(publishedAt);
}

String _newsErrorMessage(Object? error) {
  if (error is NewsServiceException) {
    return error.message;
  }

  return 'InvestIQ hit an unexpected issue while requesting live news from Finnhub.';
}
