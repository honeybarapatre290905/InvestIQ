import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:investiq/models/company_model.dart';
import 'package:investiq/models/stock_model.dart';
import 'package:investiq/services/auth_service.dart';
import 'package:investiq/services/firestore_service.dart';
import 'package:investiq/user/stock_search.dart';

class InvestIQUserDashboard extends StatefulWidget {
  const InvestIQUserDashboard({super.key});

  @override
  State<InvestIQUserDashboard> createState() => _InvestIQUserDashboardState();
}

class _InvestIQUserDashboardState extends State<InvestIQUserDashboard> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final User? currentUser = FirebaseAuth.instance.currentUser;

    if (currentUser == null) {
      _redirectTo('/login');
      return const SizedBox.shrink();
    }

    return StreamBuilder<AppUserModel?>(
      stream: FirestoreService.instance.watchUserByUid(currentUser.uid),
      builder: (
        BuildContext context,
        AsyncSnapshot<AppUserModel?> userSnapshot,
      ) {
        if (userSnapshot.connectionState == ConnectionState.waiting &&
            !userSnapshot.hasData) {
          return const Scaffold(
            backgroundColor: Color(0xFF02050B),
            body: Center(child: CircularProgressIndicator()),
          );
        }

        final AppUserModel? user = userSnapshot.data;
        if (user == null) {
          return const _UserStateCard(
            title: 'User profile unavailable',
            message:
                'The current account is signed in, but the matching user document is missing in Firestore.',
          );
        }

        if (user.role != AppRole.user) {
          final String routeName = switch (user.role) {
            AppRole.admin => '/admin-dashboard',
            AppRole.company => '/company-dashboard',
            AppRole.user => '/user-dashboard',
          };
          _redirectTo(routeName);
          return const SizedBox.shrink();
        }

        return StreamBuilder<List<CompanyModel>>(
          stream: FirestoreService.instance.watchApprovedCompanies(),
          builder: (
            BuildContext context,
            AsyncSnapshot<List<CompanyModel>> companySnapshot,
          ) {
            return StreamBuilder<List<StockModel>>(
              stream: FirestoreService.instance.watchStocks(),
              builder: (
                BuildContext context,
                AsyncSnapshot<List<StockModel>> stockSnapshot,
              ) {
                final List<CompanyModel> companies =
                    companySnapshot.data ?? const <CompanyModel>[];
                final List<StockModel> stocks =
                    stockSnapshot.data ?? const <StockModel>[];

                final bool waitingForCompanies =
                    companySnapshot.connectionState == ConnectionState.waiting &&
                    !companySnapshot.hasData;
                final bool waitingForStocks =
                    stockSnapshot.connectionState == ConnectionState.waiting &&
                    !stockSnapshot.hasData;

                if (waitingForCompanies || waitingForStocks) {
                  return const Scaffold(
                    backgroundColor: Color(0xFF02050B),
                    body: Center(child: CircularProgressIndicator()),
                  );
                }

                if (companySnapshot.hasError || stockSnapshot.hasError) {
                  return const _UserStateCard(
                    title: 'Unable to load market data',
                    message:
                        'Firestore could not load the approved companies or stocks collection.',
                  );
                }

                final Map<String, CompanyModel> companyById =
                    <String, CompanyModel>{
                      for (final CompanyModel company in companies)
                        company.companyId: company,
                    };

                // The user dashboard joins stocks with approved companies so
                // stock cards can show both the stock and company names.
                final List<StockSearchResultItem> visibleStocks = stocks
                    .map(
                      (StockModel stock) => StockSearchResultItem(
                        stockName: stock.stockName,
                        stockSymbol: stock.stockSymbol,
                        companyName:
                            companyById[stock.companyId]?.companyName ??
                            'Approved Company',
                        stockPrice: stock.stockPrice,
                      ),
                    )
                    .where((StockSearchResultItem stock) {
                      if (_searchQuery.isEmpty) {
                        return true;
                      }

                      final String haystack =
                          '${stock.stockName} ${stock.stockSymbol} ${stock.companyName}'
                              .toLowerCase();
                      return haystack.contains(_searchQuery);
                    })
                    .toList(growable: false);

                return Scaffold(
                  backgroundColor: const Color(0xFF02050B),
                  appBar: AppBar(
                    backgroundColor: const Color(0xFF02050B),
                    foregroundColor: Colors.white,
                    title: const Text('Investor Dashboard'),
                    actions: [
                      TextButton.icon(
                        onPressed: _logout,
                        icon: const Icon(Icons.logout_rounded),
                        label: const Text('Logout'),
                      ),
                    ],
                  ),
                  body: DecoratedBox(
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          Color(0xFF0A1525),
                          Color(0xFF040812),
                          Color(0xFF010203),
                        ],
                      ),
                    ),
                    child: SafeArea(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 980),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _UserHero(
                                  userName: user.name,
                                  companyCount: companies.length,
                                  stockCount: stocks.length,
                                ),
                                const SizedBox(height: 20),
                                StockSearchBar(
                                  controller: _searchController,
                                  onChanged: (String value) {
                                    setState(() {
                                      _searchQuery = value.trim().toLowerCase();
                                    });
                                  },
                                ),
                                const SizedBox(height: 20),
                                Expanded(
                                  child: StockSearchResults(
                                    stocks: visibleStocks,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  Future<void> _logout() async {
    await AuthService.instance.signOut();
    if (!mounted) {
      return;
    }

    Navigator.of(
      context,
    ).pushNamedAndRemoveUntil('/landing', (Route<dynamic> _) => false);
  }

  void _redirectTo(String routeName) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }

      Navigator.of(
        context,
      ).pushNamedAndRemoveUntil(routeName, (Route<dynamic> _) => false);
    });
  }
}

class _UserHero extends StatelessWidget {
  const _UserHero({
    required this.userName,
    required this.companyCount,
    required this.stockCount,
  });

  final String userName;
  final int companyCount;
  final int stockCount;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            const Color(0xFF22C55E).withValues(alpha: 0.16),
            const Color(0xFF08121D),
            const Color(0xFF03060C),
          ],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Welcome, $userName',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'Browse every approved company stock in real time, then search by stock name or ticker symbol.',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.74),
              height: 1.5,
            ),
          ),
          const SizedBox(height: 18),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              _HeroMetric(label: 'Approved Companies', value: '$companyCount'),
              _HeroMetric(label: 'Listed Stocks', value: '$stockCount'),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeroMetric extends StatelessWidget {
  const _HeroMetric({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        color: Colors.white.withValues(alpha: 0.05),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(color: Colors.white.withValues(alpha: 0.60)),
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _UserStateCard extends StatelessWidget {
  const _UserStateCard({
    required this.title,
    required this.message,
  });

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF02050B),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
              color: Colors.white.withValues(alpha: 0.04),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.show_chart_rounded,
                  color: Color(0xFF38BDF8),
                  size: 34,
                ),
                const SizedBox(height: 16),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.68),
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
