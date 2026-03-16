import 'dart:async';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:investiq/models/news_model.dart';
import 'package:investiq/screens/auth/login_screen.dart';
import 'package:investiq/services/app_alert_service.dart';
import 'package:investiq/services/auth_service.dart';
import 'package:investiq/services/firebase_service.dart';
import 'package:investiq/services/firestore_service.dart' as firestore_service;
import 'package:investiq/services/news_service.dart';
import 'package:investiq/widgets/app_drawer.dart';
import 'package:investiq/widgets/stock_price_chart.dart';
import 'package:url_launcher/url_launcher.dart';

part 'news_screen.dart';
part 'stock_details_screen.dart';

final NumberFormat _wholeCurrencyFormatter = NumberFormat.currency(
  locale: 'en_IN',
  symbol: '₹',
  decimalDigits: 0,
);

final NumberFormat _preciseCurrencyFormatter = NumberFormat.currency(
  locale: 'en_IN',
  symbol: '₹',
  decimalDigits: 2,
);

final NumberFormat _quantityFormatter = NumberFormat.decimalPattern('en_IN');
const int _stockPriceHistoryLimit = 50;

class _StockPriceSimulationController {
  _StockPriceSimulationController._();

  static final _StockPriceSimulationController instance =
      _StockPriceSimulationController._();
  static const Duration _stockSimulationInterval = Duration(seconds: 20);

  final Random _stockRandom = Random();

  Timer? _stockTimer;
  bool _isUpdatingStockPrices = false;
  bool _disableSimulationAfterPermissionError = false;
  int _activeHosts = 0;

  void attach() {
    _activeHosts += 1;
    _startStockPriceSimulation();
  }

  void detach() {
    if (_activeHosts > 0) {
      _activeHosts -= 1;
    }

    if (_activeHosts == 0) {
      _stockTimer?.cancel();
      _stockTimer = null;
    }
  }

  void _startStockPriceSimulation() {
    if (_disableSimulationAfterPermissionError ||
        FirebaseService.instance.auth.currentUser == null ||
        _stockTimer != null) {
      return;
    }

    _stockTimer = Timer.periodic(_stockSimulationInterval, (Timer timer) {
      updateStockPrices();
    });
  }

  Future<void> updateStockPrices() async {
    if (_isUpdatingStockPrices || _disableSimulationAfterPermissionError) {
      return;
    }

    _isUpdatingStockPrices = true;

    try {
      final User? currentUser = FirebaseService.instance.auth.currentUser;
      if (currentUser == null) {
        return;
      }

      final QuerySnapshot<Map<String, dynamic>> snapshot =
          await FirebaseFirestore.instance.collection('stocks').get();

      for (final QueryDocumentSnapshot<Map<String, dynamic>> doc
          in snapshot.docs) {
        final Map<String, dynamic> data = doc.data();
        final double currentPrice = _firstPositive(<double>[
          _readDouble(data['price']),
          _readDouble(data['stockPrice']),
          _readDouble(data['current_price']),
          _readDouble(data['initial_price']),
        ]);
        final double basePrice = currentPrice > 0 ? currentPrice : 1;
        final double fluctuation = (_stockRandom.nextDouble() * 0.08) - 0.04;

        double newPrice = basePrice + (basePrice * fluctuation);
        newPrice = double.parse(newPrice.toStringAsFixed(2));
        if (newPrice < 1) {
          newPrice = 1;
        }

        final double changePercent = ((newPrice - basePrice) / basePrice) * 100;
        final double roundedChangePercent = double.parse(
          changePercent.toStringAsFixed(2),
        );
        final String stockSymbol = _readString(
          data['stock_symbol'] ?? data['stockSymbol'] ?? data['symbol'],
        ).toUpperCase();
        final DateTime? lastUpdatedAt = _readDateTime(
          data['updated_at'] ??
              data['updatedAt'] ??
              data['created_at'] ??
              data['createdAt'],
        );
        final List<Map<String, dynamic>> priceHistory = _buildNextPriceHistory(
          data['price_history'],
          nextPrice: newPrice,
          recordedAt: Timestamp.now(),
          fallbackPrice: basePrice,
          fallbackTime: lastUpdatedAt,
        );

        await doc.reference.update(<String, dynamic>{
          'price': newPrice,
          'stockPrice': newPrice,
          'previous_price': basePrice,
          'previous_close': basePrice,
          'change_percent': roundedChangePercent,
          'price_history': priceHistory,
          'updated_at': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });

        if (stockSymbol.isEmpty) {
          continue;
        }

        try {
          final List<firestore_service.TriggeredPriceAlert> triggeredAlerts =
              await firestore_service.FirestoreService.instance
                  .triggerEligiblePriceAlerts(
                    userId: currentUser.uid,
                    stockSymbol: stockSymbol,
                    currentPrice: newPrice,
                  );
          for (final firestore_service.TriggeredPriceAlert alert
              in triggeredAlerts) {
            AppAlertService.instance.showSnackBar(
              '${alert.stockSymbol} has reached your target price of ${_formatCurrency(alert.targetPrice)}',
            );
          }
        } on FirebaseException catch (error) {
          debugPrint(
            'InvestIQ price alert check failed for $stockSymbol: ${error.code}',
          );
        } catch (error) {
          debugPrint(
            'InvestIQ price alert check failed for $stockSymbol: $error',
          );
        }
      }
    } on FirebaseException catch (error) {
      if (error.code == 'permission-denied') {
        _disableSimulationAfterPermissionError = true;
        _stockTimer?.cancel();
        _stockTimer = null;
      }

      debugPrint('InvestIQ stock simulation failed: ${error.code}');
    } catch (error) {
      debugPrint('InvestIQ stock simulation failed: $error');
    } finally {
      _isUpdatingStockPrices = false;
    }
  }
}

class UserDashboardScreen extends StatefulWidget {
  const UserDashboardScreen({super.key});

  @override
  State<UserDashboardScreen> createState() => _UserDashboardScreenState();
}

class _UserDashboardScreenState extends State<UserDashboardScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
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

    return _InvestorDataBuilder(
      user: currentUser,
      builder: (BuildContext context, _InvestorViewModel viewModel) {
        return StreamBuilder<firestore_service.AppUserModel?>(
          stream: firestore_service.FirestoreService.instance.watchUserByUid(
            currentUser.uid,
          ),
          builder:
              (
                BuildContext context,
                AsyncSnapshot<firestore_service.AppUserModel?> userSnapshot,
              ) {
                final firestore_service.AppUserModel? userProfile =
                    userSnapshot.data;

                return _InvestorScaffold(
                  currentTab: _InvestorTab.home,
                  appBar: AppBar(
                    backgroundColor: Colors.transparent,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    scrolledUnderElevation: 0,
                    surfaceTintColor: Colors.transparent,
                    centerTitle: true,
                    automaticallyImplyLeading: false,
                    leading:
                        _buildInvestorBackButton(context) ??
                        Builder(
                          builder: (BuildContext context) => IconButton(
                            icon: const Icon(Icons.menu_rounded),
                            onPressed: () => Scaffold.of(context).openDrawer(),
                          ),
                        ),
                    title: const Text(
                      'InvestIQ',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                    actions: [
                      IconButton(
                        icon: const Icon(Icons.notifications_none_rounded),
                        onPressed: () => _navigateToInvestorTab(
                          context,
                          _InvestorTab.notifications,
                          currentTab: _InvestorTab.home,
                          navigationMode: _InvestorNavigationMode.push,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.search_rounded),
                        onPressed: () => _navigateToInvestorTab(
                          context,
                          _InvestorTab.explore,
                          currentTab: _InvestorTab.home,
                          navigationMode: _InvestorNavigationMode.push,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.person_outline_rounded),
                        onPressed: () => _navigateToInvestorTab(
                          context,
                          _InvestorTab.profile,
                          currentTab: _InvestorTab.home,
                          navigationMode: _InvestorNavigationMode.push,
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                  ),
                  floatingActionButton: FloatingActionButton.extended(
                    onPressed: viewModel.stocks.isEmpty
                        ? null
                        : () => _openAddInvestmentSheet(
                            context,
                            viewModel.stocks,
                          ),
                    backgroundColor: const Color(0xFF22C55E),
                    foregroundColor: Colors.white,
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Add Investment'),
                  ),
                  child: ListView(
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 120),
                    children: [
                      _DashboardHeaderCard(
                        userName: viewModel.userName,
                        controller: _searchController,
                        onChanged: (String value) {
                          setState(() {
                            _searchQuery = value.trim().toLowerCase();
                          });
                        },
                      ),
                      const SizedBox(height: 20),
                      _WalletBalanceCard(
                        walletBalance: userProfile?.walletBalance ?? 0,
                        annualIncome: userProfile?.annualIncome ?? 0,
                        isLoading:
                            userSnapshot.connectionState ==
                                ConnectionState.waiting &&
                            !userSnapshot.hasData,
                        hasError:
                            userSnapshot.hasError && !userSnapshot.hasData,
                      ),
                      const SizedBox(height: 20),
                      _PortfolioSummaryCard(
                        summary: viewModel.summary,
                        holdingCount: viewModel.holdings.length,
                        showDetailedMetrics: false,
                      ),
                      const SizedBox(height: 28),
                      const _SectionHeader(
                        title: 'Live Stocks',
                        subtitle:
                            'Company-published stocks update here automatically.',
                      ),
                      const SizedBox(height: 14),
                      LiveStocksSection(
                        query: _searchQuery,
                        companyById: viewModel.companyById,
                      ),
                    ],
                  ),
                );
              },
        );
      },
    );
  }
}

class PortfolioScreen extends StatelessWidget {
  const PortfolioScreen({super.key});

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

    return _PortfolioDataBuilder(
      user: currentUser,
      builder: (BuildContext context, _InvestorViewModel viewModel) {
        return _InvestorScaffold(
          currentTab: _InvestorTab.portfolio,
          appBar: Navigator.of(context).canPop()
              ? _buildInvestorPageAppBar(context, 'Portfolio')
              : null,
          floatingActionButton: FloatingActionButton.extended(
            onPressed: viewModel.stocks.isEmpty
                ? null
                : () => _openAddInvestmentSheet(context, viewModel.stocks),
            backgroundColor: const Color(0xFF22C55E),
            foregroundColor: Colors.white,
            icon: const Icon(Icons.add_rounded),
            label: const Text('Add Investment'),
          ),
          child: ListView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 120),
            children: [
              const _ScreenHeroCard(
                title: 'Portfolio Overview',
                subtitle:
                    'Monitor your active holdings, live valuations, and profit or loss.',
              ),
              const SizedBox(height: 20),
              _PortfolioSummaryCard(
                summary: viewModel.summary,
                holdingCount: viewModel.holdings.length,
              ),
              const SizedBox(height: 28),
              const _SectionHeader(
                title: 'Holdings',
                subtitle:
                    'Current price is compared against your purchase price.',
              ),
              const SizedBox(height: 14),
              if (viewModel.holdings.isEmpty)
                const _EmptySection(
                  title: 'Your portfolio is empty',
                  message:
                      'Start by adding an investment from a stock you want to track.',
                )
              else
                ...viewModel.holdings.map(
                  (_PortfolioHolding holding) => Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: _PortfolioHoldingCard(holding: holding),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class ExploreStocksScreen extends StatefulWidget {
  const ExploreStocksScreen({super.key});

  @override
  State<ExploreStocksScreen> createState() => _ExploreStocksScreenState();
}

class _ExploreStocksScreenState extends State<ExploreStocksScreen> {
  final TextEditingController _searchController = TextEditingController();
  late String _searchQuery;

  @override
  void initState() {
    super.initState();
    _searchQuery = '';
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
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

    return _MarketDataBuilder(
      builder: (BuildContext context, _MarketData marketData) {
        final List<_DashboardStock> visibleStocks = marketData.stocks
            .where(
              (_DashboardStock stock) => _matchesStock(
                stock: stock,
                company: marketData.companyById[stock.companyId],
                query: _searchQuery,
              ),
            )
            .toList(growable: false);

        return _InvestorScaffold(
          currentTab: _InvestorTab.explore,
          appBar: Navigator.of(context).canPop()
              ? _buildInvestorPageAppBar(context, 'Explore Stocks')
              : null,
          child: ListView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 110),
            children: [
              const _ScreenHeroCard(
                title: 'Explore Markets',
                subtitle:
                    'Search listed stocks, inspect live pricing, and drill into details.',
              ),
              const SizedBox(height: 20),
              _SearchInput(
                controller: _searchController,
                hintText: 'Search stocks, companies, or industries',
                onChanged: (String value) {
                  setState(() {
                    _searchQuery = value.trim().toLowerCase();
                  });
                },
              ),
              const SizedBox(height: 28),
              const _SectionHeader(
                title: 'Listed Stocks',
                subtitle:
                    'Open any stock to review live price and company context.',
              ),
              const SizedBox(height: 14),
              if (visibleStocks.isEmpty)
                const _EmptySection(
                  title: 'No stocks found',
                  message: 'Adjust your search and try again.',
                )
              else
                ...visibleStocks.map(
                  (_DashboardStock stock) => Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: _StockListCard(
                      stock: stock,
                      company: marketData.companyById[stock.companyId],
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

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

    return _InvestorDataBuilder(
      user: currentUser,
      builder: (BuildContext context, _InvestorViewModel viewModel) {
        return StreamBuilder<firestore_service.AppUserModel?>(
          stream: firestore_service.FirestoreService.instance.watchUserByUid(
            currentUser.uid,
          ),
          builder:
              (
                BuildContext context,
                AsyncSnapshot<firestore_service.AppUserModel?> snapshot,
              ) {
                if (snapshot.hasError && !snapshot.hasData) {
                  return const _InvestorStateScaffold(
                    title: 'Unable to load your profile',
                    message:
                        'The user profile document could not be read from Firestore.',
                  );
                }

                final firestore_service.AppUserModel? userProfile =
                    snapshot.data;
                final String rawUserName =
                    (userProfile?.name ?? viewModel.userName).trim();
                final String userName = rawUserName.isEmpty
                    ? 'Investor'
                    : rawUserName;
                final String email = (userProfile?.email.isNotEmpty ?? false)
                    ? userProfile!.email
                    : viewModel.email;
                final String joined = userProfile?.createdAt == null
                    ? 'Awaiting server timestamp'
                    : DateFormat(
                        'dd MMMM yyyy',
                      ).format(userProfile!.createdAt!);

                return _InvestorScaffold(
                  currentTab: _InvestorTab.profile,
                  appBar: Navigator.of(context).canPop()
                      ? _buildInvestorPageAppBar(context, 'Profile')
                      : null,
                  child: ListView(
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 110),
                    children: [
                      _ProfileHeaderCard(
                        userName: userName,
                        email: email,
                        memberSince: joined,
                      ),
                      const SizedBox(height: 20),
                      _ProfileSectionCard(
                        title: 'Account',
                        accent: const Color(0xFF22C55E),
                        children: [
                          _ProfileMenuTile(
                            icon: Icons.account_balance_wallet_rounded,
                            title: 'Wallet Balance',
                            subtitle:
                                'Remaining balance available for new investments.',
                            trailingLabel: _formatCurrency(
                              userProfile?.walletBalance ?? 0,
                            ),
                            onTap: () => _navigateToInvestorTab(
                              context,
                              _InvestorTab.portfolio,
                              currentTab: _InvestorTab.profile,
                              navigationMode: _InvestorNavigationMode.push,
                            ),
                          ),
                          _ProfileMenuTile(
                            icon: Icons.pie_chart_rounded,
                            title: 'My Portfolio',
                            subtitle:
                                '${viewModel.holdings.length} holdings tracked in InvestIQ.',
                            trailingLabel: '${viewModel.holdings.length}',
                            onTap: () => _navigateToInvestorTab(
                              context,
                              _InvestorTab.portfolio,
                              currentTab: _InvestorTab.profile,
                              navigationMode: _InvestorNavigationMode.push,
                            ),
                          ),
                          _ProfileMenuTile(
                            icon: Icons.receipt_long_rounded,
                            title: 'My Transactions',
                            subtitle:
                                'View every buy and sell completed in InvestIQ.',
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => TransactionHistoryScreen(
                                  userId: currentUser.uid,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      _ProfileSectionCard(
                        title: 'Settings',
                        accent: const Color(0xFF64748B),
                        children: [
                          _ProfileMenuTile(
                            icon: Icons.support_agent_rounded,
                            title: 'Help & Support',
                            subtitle:
                                'Get help for your InvestIQ account.',
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const SupportScreen(),
                              ),
                            ),
                          ),
                          _ProfileMenuTile(
                            icon: Icons.info_outline_rounded,
                            title: 'About Us',
                            subtitle:
                                'Learn more about the InvestIQ experience.',
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const AboutScreen(),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      FilledButton.icon(
                        onPressed: () => _confirmProfileLogout(context),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(54),
                          backgroundColor: const Color(0xFF22C55E),
                          foregroundColor: Colors.white,
                        ),
                        icon: const Icon(Icons.logout_rounded),
                        label: const Text('Logout'),
                      ),
                    ],
                  ),
                );
              },
        );
      },
    );
  }
}

class TransactionHistoryScreen extends StatefulWidget {
  const TransactionHistoryScreen({super.key, required this.userId});

  final String userId;

  @override
  State<TransactionHistoryScreen> createState() =>
      _TransactionHistoryScreenState();
}

class _TransactionHistoryScreenState extends State<TransactionHistoryScreen> {
  bool _hasSeeded = false;

  Future<void> _seedTransactionsIfNeeded(String userId) async {
    if (_hasSeeded) {
      return;
    }
    final String normalizedUserId = userId.trim();
    if (normalizedUserId.isEmpty) {
      return;
    }
    _hasSeeded = true;

    try {
      await firestore_service.FirestoreService.instance
          .seedTransactionsFromPortfolio(normalizedUserId);
    } catch (_) {
      // Seeding is best-effort; ignore failures.
    }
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

    unawaited(_seedTransactionsIfNeeded(currentUser.uid));

    return _InvestorScaffold(
      currentTab: _InvestorTab.profile,
      appBar: Navigator.of(context).canPop()
          ? _buildInvestorPageAppBar(context, 'Transactions')
          : null,
      child: StreamBuilder<List<_UserTransaction>>(
        stream: _watchUserTransactions(currentUser.uid),
        builder:
            (
              BuildContext context,
              AsyncSnapshot<List<_UserTransaction>> snapshot,
            ) {
              final List<Widget> children = <Widget>[
                const _ScreenHeroCard(
                  title: 'Transaction History',
                  subtitle:
                      'Track every buy and sell completed in your InvestIQ account.',
                ),
                const SizedBox(height: 20),
              ];

              if (snapshot.hasError) {
                children.add(
                  const _EmptySection(
                    title: 'Unable to load transactions',
                    message:
                        'Transaction history could not be read from Firestore.',
                  ),
                );
              } else if (snapshot.connectionState == ConnectionState.waiting &&
                  !snapshot.hasData) {
                children.add(
                  const SizedBox(
                    height: 160,
                    child: _GlassCard(
                      accent: Color(0xFF38BDF8),
                      child: Center(
                        child: CircularProgressIndicator(
                          color: Color(0xFF38BDF8),
                        ),
                      ),
                    ),
                  ),
                );
              } else {
                final List<_UserTransaction> transactions =
                    snapshot.data ?? <_UserTransaction>[];

                if (transactions.isEmpty) {
                  children.add(
                    const _EmptySection(
                      title: 'No transactions yet',
                      message:
                          'Your buy and sell activity will appear here once you trade.',
                    ),
                  );
                } else {
                  children.addAll(
                    transactions.map(
                      (_UserTransaction transaction) => Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: _TransactionCard(transaction: transaction),
                      ),
                    ),
                  );
                }
              }

              return ListView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 110),
                children: children,
              );
            },
      ),
    );
  }
}

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({
    super.key,
    required this.initialName,
    required this.initialEmail,
  });

  final String initialName;
  final String initialEmail;

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  late final TextEditingController _nameController;
  late final TextEditingController _emailController;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.initialName);
    _emailController = TextEditingController(text: widget.initialEmail);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _saveProfile() async {
    if (_isSaving) {
      return;
    }

    final String name = _nameController.text.trim();
    final String rawEmail = _emailController.text.trim();

    if (name.isEmpty) {
      _showInvestorSnackBar(context, 'Please enter your name.');
      return;
    }

    setState(() {
      _isSaving = true;
    });

    final User? currentUser = FirebaseService.instance.auth.currentUser;
    if (currentUser == null) {
      if (mounted) {
        _showInvestorSnackBar(context, 'You are not signed in.');
        setState(() {
          _isSaving = false;
        });
      }
      return;
    }

    final String normalizedEmail = rawEmail.toLowerCase();
    bool shouldUpdateEmail = normalizedEmail.isNotEmpty;
    bool emailUpdated = false;

    try {
      if (name != (currentUser.displayName ?? '').trim()) {
        await currentUser.updateDisplayName(name);
      }

      if (shouldUpdateEmail &&
          normalizedEmail != (currentUser.email ?? '').trim().toLowerCase()) {
        try {
          await currentUser.updateEmail(normalizedEmail);
          emailUpdated = true;
        } on FirebaseAuthException catch (error) {
          _showInvestorSnackBar(context, readableAuthError(error));
          shouldUpdateEmail = false;
        }
      } else if (shouldUpdateEmail) {
        emailUpdated = true;
      }

      final Map<String, dynamic> payload = <String, dynamic>{'name': name};
      if (emailUpdated) {
        payload['email'] = normalizedEmail;
      }

      await firestore_service.FirestoreService.instance.usersCollection
          .doc(currentUser.uid)
          .set(payload, SetOptions(merge: true));
      await FirebaseService.instance.accounts
          .doc(currentUser.uid)
          .set(payload, SetOptions(merge: true));

      if (!mounted) {
        return;
      }

      Navigator.of(context).pop('Profile updated successfully.');
    } catch (error) {
      if (mounted) {
        _showInvestorSnackBar(
          context,
          'Unable to update profile right now.',
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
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
      currentTab: _InvestorTab.profile,
      appBar: Navigator.of(context).canPop()
          ? _buildInvestorPageAppBar(context, 'Edit Profile')
          : null,
      child: ListView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 110),
        children: [
          const _ScreenHeroCard(
            title: 'Edit Profile',
            subtitle:
                'Update your account details to keep your InvestIQ profile current.',
          ),
          const SizedBox(height: 20),
          _GlassCard(
            accent: const Color(0xFF22C55E),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Profile Details',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _nameController,
                  style: const TextStyle(color: Colors.white),
                  cursorColor: const Color(0xFF22C55E),
                  decoration: _sheetInputDecoration('Name'),
                  textInputAction: TextInputAction.next,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _emailController,
                  style: const TextStyle(color: Colors.white),
                  cursorColor: const Color(0xFF22C55E),
                  decoration: _sheetInputDecoration('Email'),
                  keyboardType: TextInputType.emailAddress,
                ),
                const SizedBox(height: 10),
                Text(
                  'Email updates may require re-authentication.',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.62),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _isSaving ? null : _saveProfile,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(54),
              backgroundColor: const Color(0xFF22C55E),
              foregroundColor: Colors.white,
            ),
            child: _isSaving
                ? const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SizedBox(
                        height: 22,
                        width: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.4,
                          color: Colors.white,
                        ),
                      ),
                      SizedBox(width: 12),
                      Text('Saving...'),
                    ],
                  )
                : const Text('Save Changes'),
          ),
        ],
      ),
    );
  }
}

class SupportScreen extends StatelessWidget {
  const SupportScreen({super.key});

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
      currentTab: _InvestorTab.profile,
      appBar: Navigator.of(context).canPop()
          ? _buildInvestorPageAppBar(context, 'Help & Support')
          : null,
      child: ListView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 110),
        children: [
          const _ScreenHeroCard(
            title: 'Help & Support',
            subtitle: 'We are here to help you keep trading with confidence.',
          ),
          const SizedBox(height: 20),
          _GlassCard(
            accent: const Color(0xFF38BDF8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'InvestIQ Support',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'InvestIQ is a simulated stock trading platform built to help you learn the market in a safe environment.',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.70),
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    const Icon(
                      Icons.email_rounded,
                      color: Color(0xFF38BDF8),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      'support@investiq.com',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.92),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                const Text(
                  'Troubleshooting',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'If something looks off, check your internet connection, refresh the app, or sign out and back in.',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.66),
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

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
      currentTab: _InvestorTab.profile,
      appBar: Navigator.of(context).canPop()
          ? _buildInvestorPageAppBar(context, 'About Us')
          : null,
      child: ListView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 110),
        children: [
          const _ScreenHeroCard(
            title: 'About InvestIQ',
            subtitle: 'Discover the mission behind your learning portfolio.',
          ),
          const SizedBox(height: 20),
          _GlassCard(
            accent: const Color(0xFF22C55E),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'InvestIQ',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'InvestIQ is a simulated stock trading platform designed to help users understand stock market behavior and investment strategies.',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.72),
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Users can explore stocks, build portfolios, and practice trading using a virtual investment wallet.',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.68),
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class AppInfoPage extends StatelessWidget {
  const AppInfoPage({super.key});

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
      currentTab: _InvestorTab.settings,
      appBar: Navigator.of(context).canPop()
          ? _buildInvestorPageAppBar(context, 'App Info')
          : null,
      child: ListView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 110),
        children: [
          const _ScreenHeroCard(
            title: 'App Info',
            subtitle: 'Learn more about the InvestIQ application.',
          ),
          const SizedBox(height: 20),
          _GlassCard(
            accent: const Color(0xFF38BDF8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'App Name: InvestIQ',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  'Description',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'InvestIQ is a simulated stock trading platform designed to help users understand stock market behavior and practice investing strategies.',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.72),
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class TermsAndConditionsPage extends StatelessWidget {
  const TermsAndConditionsPage({super.key});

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
      currentTab: _InvestorTab.settings,
      appBar: Navigator.of(context).canPop()
          ? _buildInvestorPageAppBar(context, 'Terms and Conditions')
          : null,
      child: ListView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 110),
        children: [
          const _ScreenHeroCard(
            title: 'Terms and Conditions',
            subtitle: 'Review the guidelines for using InvestIQ.',
          ),
          const SizedBox(height: 20),
          _GlassCard(
            accent: const Color(0xFF22C55E),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'InvestIQ Terms and Conditions',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  '- This application is a simulated trading platform.\n'
                  '- No real money transactions occur.\n'
                  '- Data shown in the application is for demonstration purposes only.',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.72),
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TransactionCard extends StatelessWidget {
  const _TransactionCard({required this.transaction});

  final _UserTransaction transaction;

  @override
  Widget build(BuildContext context) {
    final bool isSell = transaction.isSell;
    final Color accent = isSell ? const Color(0xFFF87171) : const Color(0xFF22C55E);
    final String stockSymbol =
        transaction.stockSymbol.isEmpty ? 'Stock' : transaction.stockSymbol;

    return _GlassCard(
      accent: accent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      stockSymbol,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (transaction.stockName.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        transaction.stockName,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.64),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  color: accent.withValues(alpha: 0.16),
                  border: Border.all(color: accent.withValues(alpha: 0.4)),
                ),
                child: Text(
                  transaction.typeLabel,
                  style: TextStyle(
                    color: accent,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              _ProfileStatChip(
                label: 'Quantity',
                value: _formatQuantity(transaction.quantity),
              ),
              _ProfileStatChip(
                label: 'Total Amount',
                value: _formatCurrency(transaction.totalAmount),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              const Icon(
                Icons.schedule_rounded,
                size: 16,
                color: Colors.white54,
              ),
              const SizedBox(width: 6),
              Text(
                _formatTransactionTimestamp(transaction.timestamp),
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.66),
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});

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

    return _InvestorDataBuilder(
      user: currentUser,
      builder: (BuildContext context, _InvestorViewModel viewModel) {
        final List<_InvestorNotification> notifications =
            _buildInvestorNotifications(viewModel);

        return _InvestorScaffold(
          currentTab: _InvestorTab.notifications,
          appBar: Navigator.of(context).canPop()
              ? _buildInvestorPageAppBar(context, 'Notifications')
              : null,
          child: ListView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
            children: [
              const _ScreenHeroCard(
                title: 'Notifications',
                subtitle:
                    'Track portfolio movement, standout market shifts, and account activity in one place.',
              ),
              const SizedBox(height: 20),
              if (notifications.isEmpty)
                const _EmptySection(
                  title: 'No notifications yet',
                  message:
                      'InvestIQ updates will appear here as your portfolio and market activity change.',
                )
              else
                ...notifications.map(
                  (_InvestorNotification notification) => Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: _NotificationCard(notification: notification),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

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

    return _InvestorDataBuilder(
      user: currentUser,
      builder: (BuildContext context, _InvestorViewModel _) {
        return _InvestorScaffold(
          currentTab: _InvestorTab.settings,
          appBar: Navigator.of(context).canPop()
              ? _buildInvestorPageAppBar(context, 'Settings')
              : null,
          child: ListView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
            children: [
              const _ScreenHeroCard(
                title: 'Settings',
                subtitle:
                    'Review your InvestIQ account setup, session security, and quick access preferences.',
              ),
              const SizedBox(height: 20),
              _GlassCard(
                accent: const Color(0xFF38BDF8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Quick Actions',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 10),
                    _SettingsActionTile(
                      icon: Icons.person_outline_rounded,
                      title: 'Profile',
                      subtitle: 'Review your synced InvestIQ account details.',
                      onTap: () => _navigateToInvestorTab(
                        context,
                        _InvestorTab.profile,
                        currentTab: _InvestorTab.settings,
                        navigationMode: _InvestorNavigationMode.push,
                      ),
                    ),
                    _SettingsActionTile(
                      icon: Icons.notifications_none_rounded,
                      title: 'Notifications',
                      subtitle:
                          'Open market and portfolio updates for your account.',
                      onTap: () => _navigateToInvestorTab(
                        context,
                        _InvestorTab.notifications,
                        currentTab: _InvestorTab.settings,
                        navigationMode: _InvestorNavigationMode.push,
                      ),
                    ),
                    _SettingsActionTile(
                      icon: Icons.travel_explore_rounded,
                      title: 'Explore Stocks',
                      subtitle:
                          'Browse live market data and research listed stocks.',
                      onTap: () => _navigateToInvestorTab(
                        context,
                        _InvestorTab.explore,
                        currentTab: _InvestorTab.settings,
                        navigationMode: _InvestorNavigationMode.push,
                      ),
                    ),
                    _SettingsActionTile(
                      icon: Icons.info_outline_rounded,
                      title: 'App Info',
                      subtitle: 'Read more about the InvestIQ app.',
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const AppInfoPage(),
                        ),
                      ),
                    ),
                    _SettingsActionTile(
                      icon: Icons.description_outlined,
                      title: 'Terms and Conditions',
                      subtitle: 'Review the usage terms for InvestIQ.',
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const TermsAndConditionsPage(),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: () => _confirmProfileLogout(context),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(54),
                  backgroundColor: const Color(0xFF22C55E),
                  foregroundColor: Colors.white,
                ),
                icon: const Icon(Icons.logout_rounded),
                label: const Text('Logout'),
              ),
            ],
          ),
        );
      },
    );
  }
}

enum _InvestorTab {
  home,
  portfolio,
  explore,
  news,
  notifications,
  profile,
  settings,
}

enum _InvestorNavigationMode { replace, push }

class _InvestorScaffold extends StatelessWidget {
  const _InvestorScaffold({
    required this.currentTab,
    required this.child,
    this.floatingActionButton,
    this.appBar,
  });

  final _InvestorTab currentTab;
  final Widget child;
  final Widget? floatingActionButton;
  final PreferredSizeWidget? appBar;

  @override
  Widget build(BuildContext context) {
    final bool showBottomNavigation = _showsBottomNavigation(currentTab);

    return _StockPriceSimulationHost(
      child: Scaffold(
        backgroundColor: const Color(0xFF02050B),
        drawer: AppDrawer(
          selectedDestination: _drawerDestinationForTab(currentTab),
          onDestinationSelected: (AppDrawerDestination destination) {
            _navigateToInvestorTab(
              context,
              _investorTabForDrawerDestination(destination),
              currentTab: currentTab,
              navigationMode: _InvestorNavigationMode.push,
            );
          },
          onLogout: () => _logoutToLogin(context),
        ),
        appBar: appBar,
        floatingActionButton: floatingActionButton,
        body: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF0A1426), Color(0xFF040814), Color(0xFF010203)],
            ),
          ),
          child: SafeArea(top: appBar == null, child: child),
        ),
        bottomNavigationBar: showBottomNavigation
            ? NavigationBarTheme(
                data: NavigationBarThemeData(
                  backgroundColor: const Color(0xFF040914),
                  indicatorColor: const Color(0xFF1E293B),
                  labelTextStyle: WidgetStateProperty.resolveWith<TextStyle?>((
                    Set<WidgetState> states,
                  ) {
                    final bool selected = states.contains(WidgetState.selected);
                    return TextStyle(
                      color: selected ? Colors.white : Colors.white70,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    );
                  }),
                ),
                child: NavigationBar(
                  selectedIndex: _bottomNavigationIndexForTab(currentTab),
                  onDestinationSelected: (int tabIndex) {
                    final _InvestorTab nextTab = switch (tabIndex) {
                      0 => _InvestorTab.home,
                      1 => _InvestorTab.portfolio,
                      2 => _InvestorTab.explore,
                      3 => _InvestorTab.news,
                      _ => _InvestorTab.profile,
                    };

                    _navigateToInvestorTab(
                      context,
                      nextTab,
                      currentTab: currentTab,
                    );
                  },
                  destinations: const [
                    NavigationDestination(
                      icon: Icon(Icons.home_outlined),
                      selectedIcon: Icon(Icons.home_rounded),
                      label: 'Home',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.pie_chart_outline_rounded),
                      selectedIcon: Icon(Icons.pie_chart_rounded),
                      label: 'Portfolio',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.travel_explore_outlined),
                      selectedIcon: Icon(Icons.travel_explore_rounded),
                      label: 'Explore',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.newspaper_outlined),
                      selectedIcon: Icon(Icons.newspaper_rounded),
                      label: 'News',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.person_outline_rounded),
                      selectedIcon: Icon(Icons.person_rounded),
                      label: 'Profile',
                    ),
                  ],
                ),
              )
            : null,
      ),
    );
  }
}

class _StockPriceSimulationHost extends StatefulWidget {
  const _StockPriceSimulationHost({required this.child});

  final Widget child;

  @override
  State<_StockPriceSimulationHost> createState() =>
      _StockPriceSimulationHostState();
}

class _StockPriceSimulationHostState extends State<_StockPriceSimulationHost> {
  @override
  void initState() {
    super.initState();
    _StockPriceSimulationController.instance.attach();
  }

  @override
  void dispose() {
    _StockPriceSimulationController.instance.detach();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _InvestorDataBuilder extends StatelessWidget {
  const _InvestorDataBuilder({required this.user, required this.builder});

  final User user;
  final Widget Function(BuildContext context, _InvestorViewModel viewModel)
  builder;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AccountProfile?>(
      stream: FirebaseService.instance.watchAccountByUid(user.uid),
      builder: (BuildContext context, AsyncSnapshot<AccountProfile?> accountSnapshot) {
        if (accountSnapshot.hasError) {
          return const _InvestorStateScaffold(
            title: 'Unable to load account',
            message: 'The accounts document could not be read from Firestore.',
          );
        }

        return StreamBuilder<List<_DashboardCompany>>(
          stream: _watchApprovedCompanies(),
          builder:
              (
                BuildContext context,
                AsyncSnapshot<List<_DashboardCompany>> companySnapshot,
              ) {
                if (companySnapshot.hasError) {
                  return const _InvestorStateScaffold(
                    title: 'Unable to load companies',
                    message:
                        'Approved company documents could not be read from Firestore.',
                  );
                }

                return StreamBuilder<List<_DashboardStock>>(
                  stream: _watchStocks(),
                  builder:
                      (
                        BuildContext context,
                        AsyncSnapshot<List<_DashboardStock>> stockSnapshot,
                      ) {
                        if (stockSnapshot.hasError) {
                          return const _InvestorStateScaffold(
                            title: 'Unable to load stocks',
                            message:
                                'Stock documents could not be read from Firestore.',
                          );
                        }

                        return StreamBuilder<List<_PortfolioEntry>>(
                          stream: _watchPortfolioEntries(user.uid),
                          builder:
                              (
                                BuildContext context,
                                AsyncSnapshot<List<_PortfolioEntry>>
                                portfolioSnapshot,
                              ) {
                                if (portfolioSnapshot.hasError) {
                                  return const _InvestorStateScaffold(
                                    title: 'Unable to load portfolio',
                                    message:
                                        'Portfolio documents could not be read from Firestore.',
                                  );
                                }

                                final bool isWaitingForAccount =
                                    accountSnapshot.connectionState ==
                                        ConnectionState.waiting &&
                                    !accountSnapshot.hasData;
                                final bool isWaitingForCompanies =
                                    companySnapshot.connectionState ==
                                        ConnectionState.waiting &&
                                    !companySnapshot.hasData;
                                final bool isWaitingForStocks =
                                    stockSnapshot.connectionState ==
                                        ConnectionState.waiting &&
                                    !stockSnapshot.hasData;
                                final bool isWaitingForPortfolio =
                                    portfolioSnapshot.connectionState ==
                                        ConnectionState.waiting &&
                                    !portfolioSnapshot.hasData;

                                if (isWaitingForAccount ||
                                    isWaitingForCompanies ||
                                    isWaitingForStocks ||
                                    isWaitingForPortfolio) {
                                  return const _FullScreenLoader(
                                    label: 'Syncing your dashboard',
                                  );
                                }

                                final _InvestorViewModel viewModel =
                                    _InvestorViewModel.fromRaw(
                                      user: user,
                                      account: accountSnapshot.data,
                                      companies:
                                          companySnapshot.data ??
                                          const <_DashboardCompany>[],
                                      stocks:
                                          stockSnapshot.data ??
                                          const <_DashboardStock>[],
                                      portfolioEntries:
                                          portfolioSnapshot.data ??
                                          const <_PortfolioEntry>[],
                                    );

                                return builder(context, viewModel);
                              },
                        );
                      },
                );
              },
        );
      },
    );
  }
}

class _PortfolioDataBuilder extends StatefulWidget {
  const _PortfolioDataBuilder({required this.user, required this.builder});

  final User user;
  final Widget Function(BuildContext context, _InvestorViewModel viewModel)
  builder;

  @override
  State<_PortfolioDataBuilder> createState() => _PortfolioDataBuilderState();
}

class _PortfolioDataBuilderState extends State<_PortfolioDataBuilder> {
  late Stream<List<_DashboardCompany>> _companiesStream;
  late Stream<List<_DashboardStock>> _stocksStream;
  late Stream<List<_PortfolioEntry>> _portfolioEntriesStream;

  @override
  void initState() {
    super.initState();
    _initializeStreams();
  }

  @override
  void didUpdateWidget(covariant _PortfolioDataBuilder oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.user.uid != widget.user.uid) {
      _initializeStreams();
    }
  }

  void _initializeStreams() {
    _companiesStream = _watchApprovedCompanies();
    _stocksStream = _watchStocks();
    _portfolioEntriesStream = _watchPortfolioEntries(widget.user.uid);
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<_DashboardCompany>>(
      stream: _companiesStream,
      builder:
          (
            BuildContext context,
            AsyncSnapshot<List<_DashboardCompany>> companySnapshot,
          ) {
            if (companySnapshot.hasError) {
              return const _InvestorStateScaffold(
                title: 'Unable to load companies',
                message:
                    'Approved company documents could not be read from Firestore.',
              );
            }

            return StreamBuilder<List<_DashboardStock>>(
              stream: _stocksStream,
              builder:
                  (
                    BuildContext context,
                    AsyncSnapshot<List<_DashboardStock>> stockSnapshot,
                  ) {
                    if (stockSnapshot.hasError) {
                      return const _InvestorStateScaffold(
                        title: 'Unable to load stocks',
                        message:
                            'Stock documents could not be read from Firestore.',
                      );
                    }

                    return StreamBuilder<List<_PortfolioEntry>>(
                      stream: _portfolioEntriesStream,
                      builder:
                          (
                            BuildContext context,
                            AsyncSnapshot<List<_PortfolioEntry>>
                            portfolioSnapshot,
                          ) {
                            if (portfolioSnapshot.hasError) {
                              return const _InvestorStateScaffold(
                                title: 'Unable to load portfolio',
                                message:
                                    'Portfolio documents could not be read from Firestore.',
                              );
                            }

                            final bool isWaitingForCompanies =
                                companySnapshot.connectionState ==
                                    ConnectionState.waiting &&
                                !companySnapshot.hasData;
                            final bool isWaitingForStocks =
                                stockSnapshot.connectionState ==
                                    ConnectionState.waiting &&
                                !stockSnapshot.hasData;
                            final bool isWaitingForPortfolio =
                                portfolioSnapshot.connectionState ==
                                    ConnectionState.waiting &&
                                !portfolioSnapshot.hasData;

                            if (isWaitingForCompanies ||
                                isWaitingForStocks ||
                                isWaitingForPortfolio) {
                              return const _FullScreenLoader(
                                label: 'Syncing your portfolio',
                              );
                            }

                            final _InvestorViewModel viewModel =
                                _InvestorViewModel.fromRaw(
                                  user: widget.user,
                                  account: null,
                                  companies:
                                      companySnapshot.data ??
                                      const <_DashboardCompany>[],
                                  stocks:
                                      stockSnapshot.data ??
                                      const <_DashboardStock>[],
                                  portfolioEntries:
                                      portfolioSnapshot.data ??
                                      const <_PortfolioEntry>[],
                                );

                            return widget.builder(context, viewModel);
                          },
                    );
                  },
            );
          },
    );
  }
}

class _MarketDataBuilder extends StatelessWidget {
  const _MarketDataBuilder({required this.builder});

  final Widget Function(BuildContext context, _MarketData marketData) builder;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<_DashboardCompany>>(
      stream: _watchApprovedCompanies(),
      builder:
          (
            BuildContext context,
            AsyncSnapshot<List<_DashboardCompany>> companySnapshot,
          ) {
            if (companySnapshot.hasError) {
              return const _InvestorStateScaffold(
                title: 'Unable to load companies',
                message:
                    'Approved company documents could not be read from Firestore.',
              );
            }

            return StreamBuilder<List<_DashboardStock>>(
              stream: _watchStocks(),
              builder:
                  (
                    BuildContext context,
                    AsyncSnapshot<List<_DashboardStock>> stockSnapshot,
                  ) {
                    if (stockSnapshot.hasError) {
                      return const _InvestorStateScaffold(
                        title: 'Unable to load stocks',
                        message:
                            'Stock documents could not be read from Firestore.',
                      );
                    }

                    final bool isWaitingForCompanies =
                        companySnapshot.connectionState ==
                            ConnectionState.waiting &&
                        !companySnapshot.hasData;
                    final bool isWaitingForStocks =
                        stockSnapshot.connectionState ==
                            ConnectionState.waiting &&
                        !stockSnapshot.hasData;

                    if (isWaitingForCompanies || isWaitingForStocks) {
                      return const _FullScreenLoader(
                        label: 'Loading market data',
                      );
                    }

                    return builder(
                      context,
                      _MarketData.fromRaw(
                        companies:
                            companySnapshot.data ?? const <_DashboardCompany>[],
                        stocks: stockSnapshot.data ?? const <_DashboardStock>[],
                      ),
                    );
                  },
            );
          },
    );
  }
}

class _DashboardHeaderCard extends StatelessWidget {
  const _DashboardHeaderCard({
    required this.userName,
    required this.controller,
    required this.onChanged,
  });

  final String userName;
  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return _GlassCard(
      accent: const Color(0xFF38BDF8),
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Hello $userName',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Track your investments',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.72),
                        fontSize: 15,
                      ),
                    ),
                  ],
                ),
              ),
              CircleAvatar(
                radius: 26,
                backgroundColor: const Color(
                  0xFF22C55E,
                ).withValues(alpha: 0.16),
                child: Text(
                  userName.isEmpty ? 'I' : userName[0].toUpperCase(),
                  style: const TextStyle(
                    color: Color(0xFF22C55E),
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          _SearchInput(
            controller: controller,
            hintText: 'Search stocks or companies',
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}

class _ScreenHeroCard extends StatelessWidget {
  const _ScreenHeroCard({required this.title, required this.subtitle});

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return _GlassCard(
      accent: const Color(0xFF22C55E),
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 28,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            subtitle,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.72),
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}

class _WalletBalanceCard extends StatelessWidget {
  const _WalletBalanceCard({
    required this.walletBalance,
    required this.annualIncome,
    required this.isLoading,
    required this.hasError,
  });

  final double walletBalance;
  final double annualIncome;
  final bool isLoading;
  final bool hasError;

  @override
  Widget build(BuildContext context) {
    return _GlassCard(
      accent: const Color(0xFF38BDF8),
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  color: Colors.white.withValues(alpha: 0.06),
                ),
                child: const Icon(
                  Icons.account_balance_wallet_rounded,
                  color: Color(0xFF38BDF8),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Investment Wallet',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Wallet balance is set to 10% of your annual income.',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.68),
                        fontSize: 13,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          if (isLoading)
            const SizedBox(
              height: 28,
              child: Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    color: Color(0xFF38BDF8),
                  ),
                ),
              ),
            )
          else if (hasError)
            Text(
              'Wallet balance is temporarily unavailable.',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.72),
                fontSize: 14,
              ),
            )
          else ...<Widget>[
            _AnimatedCurrencyText(
              value: walletBalance,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 32,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              annualIncome > 0
                  ? 'Annual income: ${_formatCurrency(annualIncome)}'
                  : 'Annual income details are not available yet.',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.70),
                fontSize: 13,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _PortfolioSummaryCard extends StatelessWidget {
  const _PortfolioSummaryCard({
    required this.summary,
    required this.holdingCount,
    this.showDetailedMetrics = true,
  });

  final _PortfolioSummary summary;
  final int holdingCount;
  final bool showDetailedMetrics;

  @override
  Widget build(BuildContext context) {
    final bool isProfit = summary.profitLoss >= 0;
    final Color performanceColor = isProfit
        ? const Color(0xFF4ADE80)
        : const Color(0xFFF87171);

    return _GlassCard(
      accent: const Color(0xFF22C55E),
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Portfolio Value',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.68),
                        fontSize: 13,
                        letterSpacing: 0.5,
                      ),
                    ),
                    const SizedBox(height: 10),
                    _AnimatedCurrencyText(
                      value: summary.totalValue,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 34,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  color: Colors.white.withValues(alpha: 0.06),
                ),
                child: Text(
                  '$holdingCount holdings',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Profit / Loss',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.68),
                    fontSize: 13,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
              _PerformanceBadge(changePercent: summary.changePercent),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '${_formatSignedCurrency(summary.profitLoss)}  (${_formatSignedPercent(summary.changePercent)})',
            style: TextStyle(
              color: performanceColor,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (showDetailedMetrics) ...<Widget>[
            const SizedBox(height: 18),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                _SummaryTile(
                  label: 'Total Investment',
                  value: _formatCurrency(summary.totalInvestment),
                  accent: const Color(0xFF38BDF8),
                ),
                _SummaryTile(
                  label: 'Current Value',
                  value: _formatCurrency(summary.totalValue),
                  accent: const Color(0xFF22C55E),
                ),
                _SummaryTile(
                  label: 'Net Movement',
                  value: _formatSignedCurrency(summary.profitLoss),
                  accent: performanceColor,
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _SummaryTile extends StatelessWidget {
  const _SummaryTile({
    required this.label,
    required this.value,
    required this.accent,
  });

  final String label;
  final String value;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 160,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        color: accent.withValues(alpha: 0.10),
        border: Border.all(color: accent.withValues(alpha: 0.22)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.68),
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class LiveStocksSection extends StatefulWidget {
  const LiveStocksSection({
    super.key,
    required this.query,
    required this.companyById,
  });

  final String query;
  final Map<String, _DashboardCompany> companyById;

  @override
  State<LiveStocksSection> createState() => _LiveStocksSectionState();
}

class _LiveStocksSectionState extends State<LiveStocksSection> {
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _stocksStream;

  @override
  void initState() {
    super.initState();
    _stocksStream = FirebaseService.instance.stocks.snapshots();
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _stocksStream,
      builder:
          (
            BuildContext context,
            AsyncSnapshot<QuerySnapshot<Map<String, dynamic>>> snapshot,
          ) {
            if (snapshot.hasError) {
              return const _EmptySection(
                title: 'Unable to load live stocks',
                message: 'Stock documents could not be read from Firestore.',
              );
            }

            if (snapshot.connectionState == ConnectionState.waiting &&
                !snapshot.hasData) {
              return const SizedBox(
                height: 200,
                child: _GlassCard(
                  accent: Color(0xFF38BDF8),
                  child: Center(
                    child: CircularProgressIndicator(color: Color(0xFF38BDF8)),
                  ),
                ),
              );
            }

            final List<QueryDocumentSnapshot<Map<String, dynamic>>> docs =
                snapshot.data?.docs ??
                <QueryDocumentSnapshot<Map<String, dynamic>>>[];
            final List<_DashboardStock> allStocks =
                docs.map(_DashboardStock.fromSnapshot).toList(growable: false)
                  ..sort(_compareLiveStocks);

            if (allStocks.isEmpty) {
              return const _EmptySection(
                title: 'No live stocks available yet',
                message:
                    'Stocks published by registered companies will appear here once they go live.',
              );
            }

            final List<_DashboardStock> visibleStocks = allStocks
                .where(
                  (_DashboardStock stock) => _matchesStock(
                    stock: stock,
                    company: widget.companyById[stock.companyId],
                    query: widget.query,
                  ),
                )
                .toList(growable: false);

            if (visibleStocks.isEmpty) {
              return const _EmptySection(
                title: 'No matching live stocks',
                message: 'Try a different stock name, symbol, or company name.',
              );
            }

            return SizedBox(
              height: 200,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                itemCount: visibleStocks.length,
                separatorBuilder: (_, __) => const SizedBox(width: 14),
                itemBuilder: (BuildContext context, int index) {
                  final _DashboardStock stock = visibleStocks[index];
                  final _DashboardCompany? company =
                      widget.companyById[stock.companyId];

                  return _LiveStockCard(stock: stock, company: company);
                },
              ),
            );
          },
    );
  }
}

class _LiveStockCard extends StatelessWidget {
  const _LiveStockCard({required this.stock, required this.company});

  final _DashboardStock stock;
  final _DashboardCompany? company;

  @override
  Widget build(BuildContext context) {
    final bool positive = stock.changePercent >= 0;

    return SizedBox(
      width: 220,
      child: InkWell(
        borderRadius: BorderRadius.circular(26),
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => StockDetailScreen(stock: stock, company: company),
            ),
          );
        },
        child: _GlassCard(
          accent: positive ? const Color(0xFF22C55E) : const Color(0xFFEF4444),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  color: Colors.white.withValues(alpha: 0.06),
                ),
                child: Text(
                  stock.stockSymbol,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const Spacer(),
              Text(
                _companyNameForStock(stock, company),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                _formatCurrency(stock.currentPrice),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              _PerformanceBadge(changePercent: stock.changePercent),
            ],
          ),
        ),
      ),
    );
  }
}

class _PortfolioHoldingCard extends StatelessWidget {
  const _PortfolioHoldingCard({required this.holding});

  final _PortfolioHolding holding;

  @override
  Widget build(BuildContext context) {
    final bool isProfit = holding.profitLoss >= 0;
    final Color performanceColor = isProfit
        ? const Color(0xFF4ADE80)
        : const Color(0xFFF87171);
    final Widget card = _GlassCard(
      accent: isProfit ? const Color(0xFF22C55E) : const Color(0xFFEF4444),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      holding.stockSymbol,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      holding.companyName,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.66),
                      ),
                    ),
                  ],
                ),
              ),
              _PerformanceBadge(changePercent: holding.profitPercent),
            ],
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              _HoldingStat(
                label: 'Quantity',
                value: _formatQuantity(holding.quantity),
              ),
              _HoldingStat(
                label: 'Purchase Price',
                value: _formatCurrency(holding.purchasePrice),
              ),
              _HoldingStat(
                label: 'Current Price',
                value: _formatCurrency(holding.currentPrice),
              ),
              _HoldingStat(
                label: 'Profit',
                value: _formatSignedCurrency(holding.profitLoss),
                valueColor: performanceColor,
              ),
            ],
          ),
        ],
      ),
    );

    if (holding.stock == null) {
      return card;
    }

    return InkWell(
      borderRadius: BorderRadius.circular(26),
      onTap: () {
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => StockDetailScreen(
              stock: holding.stock!,
              company: holding.company,
            ),
          ),
        );
      },
      child: card,
    );
  }
}

class _HoldingStat extends StatelessWidget {
  const _HoldingStat({
    required this.label,
    required this.value,
    this.valueColor = Colors.white,
  });

  final String label;
  final String value;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 160,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        color: Colors.white.withValues(alpha: 0.05),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.62),
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(color: valueColor, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

class _StockListCard extends StatelessWidget {
  const _StockListCard({required this.stock, required this.company});

  final _DashboardStock stock;
  final _DashboardCompany? company;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(26),
      onTap: () {
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => StockDetailScreen(stock: stock, company: company),
          ),
        );
      },
      child: _GlassCard(
        accent: const Color(0xFF38BDF8),
        child: Row(
          children: [
            Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                color: const Color(0xFF38BDF8).withValues(alpha: 0.12),
              ),
              alignment: Alignment.center,
              child: Text(
                stock.stockSymbol,
                style: const TextStyle(
                  color: Color(0xFF7DD3FC),
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _companyNameForStock(stock, company),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    company?.industry.isNotEmpty ?? false
                        ? company!.industry
                        : 'Market Listing',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.66),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  _formatCurrency(stock.currentPrice),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                _PerformanceBadge(changePercent: stock.changePercent),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, required this.subtitle});

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                subtitle,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.68),
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SearchInput extends StatelessWidget {
  const _SearchInput({
    required this.controller,
    required this.hintText,
    required this.onChanged,
  });

  final TextEditingController controller;
  final String hintText;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      onChanged: onChanged,
      style: const TextStyle(color: Colors.white),
      cursorColor: const Color(0xFF38BDF8),
      decoration: InputDecoration(
        hintText: hintText,
        hintStyle: TextStyle(color: Colors.white.withValues(alpha: 0.42)),
        prefixIcon: const Icon(Icons.search_rounded, color: Color(0xFF38BDF8)),
        suffixIcon: controller.text.isEmpty
            ? null
            : IconButton(
                onPressed: () {
                  controller.clear();
                  onChanged('');
                },
                icon: const Icon(Icons.close_rounded),
                color: Colors.white70,
              ),
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.06),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(22),
          borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(22),
          borderSide: const BorderSide(color: Color(0xFF38BDF8)),
        ),
      ),
    );
  }
}

class _GlassCard extends StatelessWidget {
  const _GlassCard({
    required this.child,
    this.accent = const Color(0xFF22C55E),
    this.padding = const EdgeInsets.all(20),
  });

  final Widget child;
  final Color accent;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
      padding: padding,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            accent.withValues(alpha: 0.12),
            const Color(0xFF08121D),
            const Color(0xFF03060C),
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: accent.withValues(alpha: 0.08),
            blurRadius: 26,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: child,
    );
  }
}

class _PerformanceBadge extends StatelessWidget {
  const _PerformanceBadge({required this.changePercent});

  final double changePercent;

  @override
  Widget build(BuildContext context) {
    final bool positive = changePercent >= 0;
    final Color color = positive
        ? const Color(0xFF4ADE80)
        : const Color(0xFFF87171);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        color: color.withValues(alpha: 0.12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            positive
                ? Icons.arrow_upward_rounded
                : Icons.arrow_downward_rounded,
            color: color,
            size: 16,
          ),
          const SizedBox(width: 6),
          Text(
            _formatSignedPercent(changePercent),
            style: TextStyle(color: color, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

class _ProfileStatChip extends StatelessWidget {
  const _ProfileStatChip({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 140),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        color: Colors.white.withValues(alpha: 0.05),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.60),
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _ProfileHeaderCard extends StatelessWidget {
  const _ProfileHeaderCard({
    required this.userName,
    required this.email,
    required this.memberSince,
  });

  final String userName;
  final String email;
  final String memberSince;

  @override
  Widget build(BuildContext context) {
    return _GlassCard(
      accent: const Color(0xFF38BDF8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 34,
            backgroundColor: const Color(0xFF38BDF8).withValues(alpha: 0.16),
            child: Text(
              userName.isEmpty ? 'I' : userName[0].toUpperCase(),
              style: const TextStyle(
                color: Color(0xFF38BDF8),
                fontSize: 28,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Profile',
                  style: TextStyle(
                    color: Color(0xFF7DD3FC),
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  userName,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  email.isEmpty ? 'No email available' : email,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.72),
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    color: Colors.white.withValues(alpha: 0.06),
                  ),
                  child: Text(
                    'Member since: $memberSince',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.88),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ProfileSectionCard extends StatelessWidget {
  const _ProfileSectionCard({
    required this.title,
    required this.children,
    this.accent = const Color(0xFF22C55E),
  });

  final String title;
  final List<Widget> children;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return _GlassCard(
      accent: accent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 14),
          for (int index = 0; index < children.length; index++) ...[
            children[index],
            if (index != children.length - 1)
              Divider(color: Colors.white.withValues(alpha: 0.08), height: 12),
          ],
        ],
      ),
    );
  }
}

class _ProfileMenuTile extends StatelessWidget {
  const _ProfileMenuTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.trailingLabel,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final String? trailingLabel;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      minVerticalPadding: 8,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      leading: Container(
        width: 46,
        height: 46,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: Colors.white.withValues(alpha: 0.06),
        ),
        alignment: Alignment.center,
        child: Icon(icon, color: const Color(0xFF38BDF8)),
      ),
      title: Text(
        title,
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w700,
        ),
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(
          subtitle,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.64),
            height: 1.4,
          ),
        ),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (trailingLabel != null) ...[
            Text(
              trailingLabel!,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(width: 10),
          ],
          const Icon(
            Icons.arrow_forward_ios_rounded,
            size: 16,
            color: Colors.white70,
          ),
        ],
      ),
      onTap: onTap,
    );
  }
}

class _MiniMetricCard extends StatelessWidget {
  const _MiniMetricCard({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return _GlassCard(
      accent: const Color(0xFF38BDF8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.62),
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _AnimatedCurrencyText extends StatelessWidget {
  const _AnimatedCurrencyText({required this.value, required this.style});

  final double value;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: value),
      duration: const Duration(milliseconds: 720),
      curve: Curves.easeOutCubic,
      builder: (BuildContext context, double animatedValue, Widget? child) {
        return Text(_formatCurrency(animatedValue), style: style);
      },
    );
  }
}

class _EmptySection extends StatelessWidget {
  const _EmptySection({required this.title, required this.message});

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return _GlassCard(
      accent: const Color(0xFF64748B),
      child: Column(
        children: [
          const Icon(
            Icons.insights_rounded,
            color: Color(0xFF94A3B8),
            size: 34,
          ),
          const SizedBox(height: 12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.66),
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }
}

class _NotificationCard extends StatelessWidget {
  const _NotificationCard({required this.notification});

  final _InvestorNotification notification;

  @override
  Widget build(BuildContext context) {
    return _GlassCard(
      accent: notification.accent,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              color: notification.accent.withValues(alpha: 0.16),
            ),
            alignment: Alignment.center,
            child: Icon(notification.icon, color: notification.accent),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  notification.label,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.62),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.4,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  notification.title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  notification.message,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.70),
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SettingsActionTile extends StatelessWidget {
  const _SettingsActionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: ListTile(
        contentPadding: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        leading: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            color: Colors.white.withValues(alpha: 0.06),
          ),
          alignment: Alignment.center,
          child: Icon(icon, color: const Color(0xFF38BDF8)),
        ),
        title: Text(
          title,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w700,
          ),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            subtitle,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.64),
              height: 1.4,
            ),
          ),
        ),
        trailing: const Icon(
          Icons.arrow_forward_ios_rounded,
          size: 16,
          color: Colors.white70,
        ),
        onTap: onTap,
      ),
    );
  }
}

class _InvestorStateScaffold extends StatelessWidget {
  const _InvestorStateScaffold({required this.title, required this.message});

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF02050B),
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF09111F), Color(0xFF040814), Color(0xFF010203)],
          ),
        ),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: _GlassCard(
                accent: const Color(0xFF38BDF8),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const CircularProgressIndicator(color: Color(0xFF38BDF8)),
                    const SizedBox(height: 18),
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      message,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.70),
                        height: 1.5,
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
  }
}

class _FullScreenLoader extends StatelessWidget {
  const _FullScreenLoader({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return _InvestorStateScaffold(
      title: label,
      message: 'Please wait while the dashboard syncs live Firebase data.',
    );
  }
}

enum _TradeAction {
  buy,
  sell;

  String get title => switch (this) {
    _TradeAction.buy => 'Buy Stock',
    _TradeAction.sell => 'Sell Stock',
  };

  String get submitLabel => switch (this) {
    _TradeAction.buy => 'Confirm',
    _TradeAction.sell => 'Confirm',
  };

  String get progressLabel => switch (this) {
    _TradeAction.buy => 'Buying...',
    _TradeAction.sell => 'Selling...',
  };

  String successMessage(_DashboardStock stock, double quantity) {
    final String formattedQuantity = _formatQuantity(quantity);
    return switch (this) {
      _TradeAction.buy =>
        '$formattedQuantity ${stock.stockSymbol} shares bought successfully.',
      _TradeAction.sell =>
        '$formattedQuantity ${stock.stockSymbol} shares sold successfully.',
    };
  }
}

class _TradeQuantityDialog extends StatefulWidget {
  const _TradeQuantityDialog({
    required this.parentContext,
    required this.stock,
    required this.action,
  });

  final BuildContext parentContext;
  final _DashboardStock stock;
  final _TradeAction action;

  @override
  State<_TradeQuantityDialog> createState() => _TradeQuantityDialogState();
}

class _TradeQuantityDialogState extends State<_TradeQuantityDialog> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _quantityController;
  late final TextEditingController _alertPriceController;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _quantityController = TextEditingController(text: '1');
    _alertPriceController = TextEditingController();
  }

  @override
  void dispose() {
    _quantityController.dispose();
    _alertPriceController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: const Color(0xFF08121D),
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
      ),
      title: Text(
        widget.action.title,
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w800,
        ),
      ),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${widget.stock.stockSymbol}  •  ${_formatCurrency(widget.stock.currentPrice)}',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.72),
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _quantityController,
              enabled: !_isSubmitting,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              style: const TextStyle(color: Colors.white),
              decoration: _sheetInputDecoration('Quantity'),
              validator: (String? value) {
                final double? quantity = double.tryParse((value ?? '').trim());
                if (quantity == null || quantity <= 0) {
                  return 'Enter a valid quantity.';
                }

                return null;
              },
            ),
            if (widget.action == _TradeAction.buy) ...<Widget>[
              const SizedBox(height: 16),
              TextFormField(
                controller: _alertPriceController,
                enabled: !_isSubmitting,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                style: const TextStyle(color: Colors.white),
                decoration: _sheetInputDecoration(
                  'Set Target Alert Price (Optional)',
                ),
                validator: (String? value) {
                  final String normalizedValue = (value ?? '').trim();
                  if (normalizedValue.isEmpty) {
                    return null;
                  }

                  final double? alertPrice = double.tryParse(normalizedValue);
                  if (alertPrice == null || alertPrice <= 0) {
                    return 'Enter a valid alert price.';
                  }

                  if (alertPrice <= widget.stock.currentPrice) {
                    return 'Alert price must be higher than current price.';
                  }

                  return null;
                },
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSubmitting ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _isSubmitting ? null : _submitTrade,
          style: FilledButton.styleFrom(
            backgroundColor: widget.action == _TradeAction.buy
                ? const Color(0xFF22C55E)
                : const Color(0xFFEF4444),
            foregroundColor: Colors.white,
          ),
          child: _isSubmitting
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    color: Colors.white,
                  ),
                )
              : Text(widget.action.submitLabel),
        ),
      ],
    );
  }

  Future<void> _submitTrade() async {
    FocusScope.of(context).unfocus();

    if (!_formKey.currentState!.validate()) {
      _showInvestorSnackBar(widget.parentContext, 'Enter a valid quantity.');
      return;
    }

    final User? currentUser = FirebaseService.instance.auth.currentUser;
    if (currentUser == null) {
      _showInvestorSnackBar(
        widget.parentContext,
        'Please sign in again to continue trading.',
      );
      return;
    }

    final double quantity = double.parse(_quantityController.text.trim());
    final double? targetAlertPrice = widget.action == _TradeAction.buy
        ? _parseTargetAlertPrice()
        : null;

    setState(() {
      _isSubmitting = true;
    });

    try {
      if (widget.action == _TradeAction.buy) {
        await firestore_service.FirestoreService.instance.buyStock(
          userId: currentUser.uid,
          stockId: widget.stock.id,
          quantity: quantity,
          targetAlertPrice: targetAlertPrice,
        );
      } else {
        await firestore_service.FirestoreService.instance.sellStock(
          userId: currentUser.uid,
          stockId: widget.stock.id,
          quantity: quantity,
        );
      }

      if (!mounted) {
        return;
      }

      Navigator.of(context).pop(_successMessage(quantity, targetAlertPrice));
    } catch (error) {
      _showInvestorSnackBar(widget.parentContext, readableAuthError(error));
      if (mounted) {
        setState(() {
          _isSubmitting = false;
        });
      }
    }
  }

  double? _parseTargetAlertPrice() {
    final String normalizedValue = _alertPriceController.text.trim();
    if (normalizedValue.isEmpty) {
      return null;
    }

    return double.tryParse(normalizedValue);
  }

  String _successMessage(double quantity, double? targetAlertPrice) {
    final String baseMessage = widget.action.successMessage(
      widget.stock,
      quantity,
    );
    if (targetAlertPrice == null) {
      return baseMessage;
    }

    return '$baseMessage Alert set for ${widget.stock.stockSymbol} at ${_formatCurrency(targetAlertPrice)}.';
  }
}

class _AddInvestmentSheet extends StatefulWidget {
  const _AddInvestmentSheet({required this.stocks, this.initialStockId});

  final List<_DashboardStock> stocks;
  final String? initialStockId;

  @override
  State<_AddInvestmentSheet> createState() => _AddInvestmentSheetState();
}

class _AddInvestmentSheetState extends State<_AddInvestmentSheet> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _quantityController;
  late final TextEditingController _alertPriceController;
  late final List<_DashboardStock> _availableStocks;

  late String _selectedStockId;
  bool _isSaving = false;

  _DashboardStock get _selectedStock => _availableStocks.firstWhere(
    (_DashboardStock stock) => stock.id == _selectedStockId,
  );

  @override
  void initState() {
    super.initState();
    _availableStocks = widget.stocks.toList(growable: false)
      ..sort(
        (_DashboardStock a, _DashboardStock b) =>
            a.stockSymbol.compareTo(b.stockSymbol),
      );
    _selectedStockId =
        widget.initialStockId != null &&
            _availableStocks.any(
              (_DashboardStock stock) => stock.id == widget.initialStockId,
            )
        ? widget.initialStockId!
        : _availableStocks.first.id;
    _quantityController = TextEditingController(text: '1');
    _alertPriceController = TextEditingController();
  }

  @override
  void dispose() {
    _quantityController.dispose();
    _alertPriceController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 16,
        bottom: MediaQuery.viewInsetsOf(context).bottom + 16,
      ),
      child: Material(
        color: Colors.transparent,
        child: _GlassCard(
          accent: const Color(0xFF22C55E),
          padding: const EdgeInsets.all(22),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Add Investment',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'Select a stock and confirm the quantity to buy at the latest live price.',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.70),
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 20),
                DropdownButtonFormField<String>(
                  initialValue: _selectedStockId,
                  dropdownColor: const Color(0xFF08121D),
                  style: const TextStyle(color: Colors.white),
                  decoration: _sheetInputDecoration('Select Stock'),
                  items: _availableStocks
                      .map(
                        (_DashboardStock stock) => DropdownMenuItem<String>(
                          value: stock.id,
                          child: Text(
                            '${stock.stockSymbol}  •  ${_formatCurrency(stock.currentPrice)}',
                          ),
                        ),
                      )
                      .toList(growable: false),
                  onChanged: _isSaving
                      ? null
                      : (String? value) {
                          if (value == null) {
                            return;
                          }

                          setState(() {
                            _selectedStockId = value;
                          });
                        },
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _quantityController,
                  enabled: !_isSaving,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  style: const TextStyle(color: Colors.white),
                  decoration: _sheetInputDecoration('Quantity'),
                  validator: (String? value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Quantity is required.';
                    }

                    final double? quantity = double.tryParse(value.trim());
                    if (quantity == null || quantity <= 0) {
                      return 'Enter a valid quantity.';
                    }

                    return null;
                  },
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _alertPriceController,
                  enabled: !_isSaving,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  style: const TextStyle(color: Colors.white),
                  decoration: _sheetInputDecoration(
                    'Set Target Alert Price (Optional)',
                  ),
                  validator: (String? value) {
                    final String normalizedValue = (value ?? '').trim();
                    if (normalizedValue.isEmpty) {
                      return null;
                    }

                    final double? alertPrice = double.tryParse(normalizedValue);
                    if (alertPrice == null || alertPrice <= 0) {
                      return 'Enter a valid alert price.';
                    }

                    if (alertPrice <= _selectedStock.currentPrice) {
                      return 'Alert price must be higher than current price.';
                    }

                    return null;
                  },
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _isSaving
                            ? null
                            : () => Navigator.of(context).pop(),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(52),
                          side: BorderSide(
                            color: Colors.white.withValues(alpha: 0.12),
                          ),
                          foregroundColor: Colors.white,
                        ),
                        child: const Text('Cancel'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton(
                        onPressed: _isSaving ? null : _saveInvestment,
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(52),
                          backgroundColor: const Color(0xFF22C55E),
                          foregroundColor: Colors.white,
                        ),
                        child: _isSaving
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.2,
                                  color: Colors.white,
                                ),
                              )
                            : const Text('Add'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _saveInvestment() async {
    FocusScope.of(context).unfocus();

    if (!_formKey.currentState!.validate()) {
      _showSheetMessage('Enter a valid quantity.');
      return;
    }

    final User? currentUser = FirebaseService.instance.auth.currentUser;
    if (currentUser == null) {
      _showSheetMessage('Please sign in again to continue trading.');
      return;
    }

    setState(() {
      _isSaving = true;
    });

    try {
      final double quantity = double.parse(_quantityController.text.trim());
      final double? targetAlertPrice = _parseTargetAlertPrice();

      await firestore_service.FirestoreService.instance.buyStock(
        userId: currentUser.uid,
        stockId: _selectedStockId,
        quantity: quantity,
        targetAlertPrice: targetAlertPrice,
      );

      if (!mounted) {
        return;
      }

      Navigator.of(context).pop(
        targetAlertPrice == null
            ? 'Stock bought successfully.'
            : 'Stock bought successfully. Alert set for ${_selectedStock.stockSymbol} at ${_formatCurrency(targetAlertPrice)}.',
      );
    } catch (error) {
      _showSheetMessage(readableAuthError(error));
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  double? _parseTargetAlertPrice() {
    final String normalizedValue = _alertPriceController.text.trim();
    if (normalizedValue.isEmpty) {
      return null;
    }

    return double.tryParse(normalizedValue);
  }

  void _showSheetMessage(String message) {
    if (!mounted) {
      return;
    }

    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

class _InvestorViewModel {
  const _InvestorViewModel({
    required this.userName,
    required this.email,
    required this.account,
    required this.companies,
    required this.companyById,
    required this.stocks,
    required this.stockById,
    required this.holdings,
    required this.summary,
  });

  factory _InvestorViewModel.fromRaw({
    required User user,
    required AccountProfile? account,
    required List<_DashboardCompany> companies,
    required List<_DashboardStock> stocks,
    required List<_PortfolioEntry> portfolioEntries,
  }) {
    final List<_DashboardCompany> sortedCompanies =
        companies.toList(growable: false)..sort(
          (_DashboardCompany a, _DashboardCompany b) =>
              a.companyName.compareTo(b.companyName),
        );

    final Map<String, _DashboardCompany> companyById =
        <String, _DashboardCompany>{
          for (final _DashboardCompany company in sortedCompanies)
            company.id: company,
        };

    final List<_DashboardStock> sortedStocks = stocks.toList(growable: false)
      ..sort(
        (_DashboardStock a, _DashboardStock b) =>
            b.changePercent.abs().compareTo(a.changePercent.abs()),
      );

    final Map<String, _DashboardStock> stockById = <String, _DashboardStock>{
      for (final _DashboardStock stock in sortedStocks) stock.id: stock,
    };

    final List<_PortfolioEntry> mergedPortfolioEntries = _mergePortfolioEntries(
      portfolioEntries,
    );

    // Portfolio valuation is always recalculated against the latest stock stream.
    final List<_PortfolioHolding> holdings =
        mergedPortfolioEntries
            .map(
              (_PortfolioEntry entry) => _PortfolioHolding(
                entry: entry,
                stock: stockById[entry.stockId],
                company: companyById[stockById[entry.stockId]?.companyId],
              ),
            )
            .toList(growable: false)
          ..sort(
            (_PortfolioHolding a, _PortfolioHolding b) =>
                b.currentValue.compareTo(a.currentValue),
          );

    return _InvestorViewModel(
      userName: _displayUserName(account, user),
      email: (account?.email ?? user.email ?? '').trim(),
      account: account,
      companies: sortedCompanies,
      companyById: companyById,
      stocks: sortedStocks,
      stockById: stockById,
      holdings: holdings,
      summary: _PortfolioSummary.fromHoldings(holdings),
    );
  }

  final String userName;
  final String email;
  final AccountProfile? account;
  final List<_DashboardCompany> companies;
  final Map<String, _DashboardCompany> companyById;
  final List<_DashboardStock> stocks;
  final Map<String, _DashboardStock> stockById;
  final List<_PortfolioHolding> holdings;
  final _PortfolioSummary summary;
}

class _MarketData {
  const _MarketData({
    required this.companies,
    required this.companyById,
    required this.stocks,
  });

  factory _MarketData.fromRaw({
    required List<_DashboardCompany> companies,
    required List<_DashboardStock> stocks,
  }) {
    final List<_DashboardCompany> sortedCompanies =
        companies.toList(growable: false)..sort(
          (_DashboardCompany a, _DashboardCompany b) =>
              a.companyName.compareTo(b.companyName),
        );
    final List<_DashboardStock> sortedStocks = stocks.toList(growable: false)
      ..sort(
        (_DashboardStock a, _DashboardStock b) =>
            b.changePercent.abs().compareTo(a.changePercent.abs()),
      );

    return _MarketData(
      companies: sortedCompanies,
      companyById: <String, _DashboardCompany>{
        for (final _DashboardCompany company in sortedCompanies)
          company.id: company,
      },
      stocks: sortedStocks,
    );
  }

  final List<_DashboardCompany> companies;
  final Map<String, _DashboardCompany> companyById;
  final List<_DashboardStock> stocks;
}

class _DashboardCompany {
  const _DashboardCompany({
    required this.id,
    required this.companyName,
    required this.industry,
    required this.description,
  });

  factory _DashboardCompany.fromSnapshot(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
  ) {
    final Map<String, dynamic> data = snapshot.data() ?? <String, dynamic>{};

    return _DashboardCompany(
      id: snapshot.id,
      companyName: _readString(data['company_name'] ?? data['companyName']),
      industry: _readString(data['industry']),
      description: _readString(
        data['description'] ?? data['companyDescription'],
      ),
    );
  }

  final String id;
  final String companyName;
  final String industry;
  final String description;
}

class _DashboardStock {
  const _DashboardStock({
    required this.id,
    required this.companyId,
    required this.companyName,
    required this.stockName,
    required this.stockSymbol,
    required this.currentPrice,
    required this.referencePrice,
    required this.changePercent,
    required this.description,
    required this.createdAt,
    required this.updatedAt,
    required this.priceHistory,
  });

  factory _DashboardStock.fromSnapshot(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
  ) {
    final Map<String, dynamic> data = snapshot.data() ?? <String, dynamic>{};
    final double currentPrice = _firstPositive(<double>[
      _readDouble(data['price']),
      _readDouble(data['stockPrice']),
      _readDouble(data['current_price']),
      _readDouble(data['initial_price']),
    ]);
    final double referencePrice = _firstPositive(<double>[
      _readDouble(data['previous_close']),
      _readDouble(data['previous_price']),
      _readDouble(data['initial_price']),
      currentPrice,
    ]);
    final double? explicitChangePercent = _readNullableDouble(
      data['change_percent'] ??
          data['day_change_percent'] ??
          data['price_movement_percent'],
    );
    final double computedChangePercent =
        explicitChangePercent ??
        (referencePrice == 0
            ? 0
            : ((currentPrice - referencePrice) / referencePrice) * 100);
    final DateTime? createdAt = _readDateTime(
      data['created_at'] ?? data['createdAt'],
    );
    final DateTime? updatedAt = _readDateTime(
      data['updated_at'] ?? data['updatedAt'],
    );

    return _DashboardStock(
      id: snapshot.id,
      companyId: _readString(data['company_id'] ?? data['companyId']),
      companyName: _readString(data['company_name'] ?? data['companyName']),
      stockName: _readString(data['stock_name'] ?? data['stockName']),
      stockSymbol: _readString(
        data['symbol'] ?? data['stock_symbol'] ?? data['stockSymbol'],
      ).toUpperCase(),
      currentPrice: currentPrice,
      referencePrice: referencePrice,
      changePercent: computedChangePercent,
      description: _readString(data['description']),
      createdAt: createdAt,
      updatedAt: updatedAt,
      priceHistory: _readPriceHistory(
        data['price_history'],
        fallbackPrice: currentPrice,
        fallbackTime: updatedAt ?? createdAt,
      ),
    );
  }

  final String id;
  final String companyId;
  final String companyName;
  final String stockName;
  final String stockSymbol;
  final double currentPrice;
  final double referencePrice;
  final double changePercent;
  final String description;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final List<StockPriceHistoryPoint> priceHistory;
}

class _PortfolioEntry {
  const _PortfolioEntry({
    required this.id,
    required this.userId,
    required this.stockId,
    required this.stockName,
    required this.stockSymbol,
    required this.quantity,
    required this.purchasePrice,
    required this.investedAmount,
    required this.createdAt,
  });

  factory _PortfolioEntry.fromSnapshot(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
  ) {
    final Map<String, dynamic> data = snapshot.data() ?? <String, dynamic>{};
    final double quantity = _readDouble(data['quantity']);
    final double investedAmount =
        _readNullableDouble(
          data['invested_amount'] ?? data['investedAmount'],
        ) ??
        (quantity *
            _readDouble(data['purchase_price'] ?? data['purchasePrice']));
    final double purchasePrice =
        _readNullableDouble(data['purchase_price'] ?? data['purchasePrice']) ??
        (quantity <= 0 ? 0 : investedAmount / quantity);

    return _PortfolioEntry(
      id: snapshot.id,
      userId: _readString(data['user_id']),
      stockId: _readString(data['stock_id'] ?? data['stockId']),
      stockName: _readString(data['stock_name'] ?? data['stockName']),
      stockSymbol: _readString(
        data['stock_symbol'] ?? data['stockSymbol'],
      ).toUpperCase(),
      quantity: quantity,
      purchasePrice: purchasePrice,
      investedAmount: investedAmount,
      createdAt: _readDateTime(data['created_at']),
    );
  }

  final String id;
  final String userId;
  final String stockId;
  final String stockName;
  final String stockSymbol;
  final double quantity;
  final double purchasePrice;
  final double investedAmount;
  final DateTime? createdAt;
}

class _UserTransaction {
  const _UserTransaction({
    required this.id,
    required this.userId,
    required this.stockSymbol,
    required this.stockName,
    required this.quantity,
    required this.price,
    required this.type,
    required this.totalAmount,
    required this.timestamp,
  });

  factory _UserTransaction.fromSnapshot(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
  ) {
    final Map<String, dynamic> data = snapshot.data() ?? <String, dynamic>{};
    final double quantity = _readDouble(data['quantity']);
    final double price = _readDouble(
      data['price'] ?? data['stock_price'] ?? data['stockPrice'],
    );
    final double totalAmount =
        _readNullableDouble(
          data['total_amount'] ?? data['totalAmount'] ?? data['amount'],
        ) ??
        (quantity * price);

    return _UserTransaction(
      id: snapshot.id,
      userId: _readString(data['user_id'] ?? data['userId']),
      stockSymbol: _readString(
        data['stock_symbol'] ?? data['stockSymbol'] ?? data['symbol'],
      ).toUpperCase(),
      stockName: _readString(data['stock_name'] ?? data['stockName']),
      quantity: quantity,
      price: price,
      type: _readString(data['type']),
      totalAmount: totalAmount,
      timestamp: _readDateTime(
        data['timestamp'] ?? data['created_at'] ?? data['createdAt'],
      ),
    );
  }

  final String id;
  final String userId;
  final String stockSymbol;
  final String stockName;
  final double quantity;
  final double price;
  final String type;
  final double totalAmount;
  final DateTime? timestamp;

  bool get isSell => type.trim().toLowerCase() == 'sell';
  String get typeLabel => isSell ? 'SELL' : 'BUY';
}

class _PortfolioHolding {
  const _PortfolioHolding({
    required this.entry,
    required this.stock,
    required this.company,
  });

  final _PortfolioEntry entry;
  final _DashboardStock? stock;
  final _DashboardCompany? company;

  String get stockSymbol =>
      stock?.stockSymbol ??
      (entry.stockSymbol.isNotEmpty
          ? entry.stockSymbol
          : (entry.stockId.isEmpty ? 'Unknown' : entry.stockId));
  String get companyName {
    final String linkedCompanyName = (company?.companyName ?? '').trim();
    if (linkedCompanyName.isNotEmpty) {
      return linkedCompanyName;
    }

    final String embeddedCompanyName = (stock?.companyName ?? '').trim();
    if (embeddedCompanyName.isNotEmpty) {
      return embeddedCompanyName;
    }

    if (entry.stockName.isNotEmpty) {
      return entry.stockName;
    }

    return 'Listed Company';
  }

  double get quantity => entry.quantity;
  double get purchasePrice => entry.purchasePrice;
  double get currentPrice => stock?.currentPrice ?? entry.purchasePrice;
  double get investedValue => entry.investedAmount > 0
      ? entry.investedAmount
      : quantity * purchasePrice;
  double get currentValue => quantity * currentPrice;
  double get profitLoss => currentValue - investedValue;
  double get profitPercent =>
      investedValue == 0 ? 0 : (profitLoss / investedValue) * 100;
}

List<_PortfolioEntry> _mergePortfolioEntries(List<_PortfolioEntry> entries) {
  final Map<String, _PortfolioEntry> mergedByStockId =
      <String, _PortfolioEntry>{};

  for (final _PortfolioEntry entry in entries) {
    final String mergeKey = entry.stockId.isEmpty ? entry.id : entry.stockId;
    final _PortfolioEntry? existingEntry = mergedByStockId[mergeKey];

    if (existingEntry == null) {
      mergedByStockId[mergeKey] = entry;
      continue;
    }

    final double mergedQuantity = existingEntry.quantity + entry.quantity;
    final double mergedInvestedAmount =
        existingEntry.investedAmount + entry.investedAmount;

    mergedByStockId[mergeKey] = _PortfolioEntry(
      id: existingEntry.id,
      userId: existingEntry.userId,
      stockId: existingEntry.stockId,
      stockName: existingEntry.stockName.isNotEmpty
          ? existingEntry.stockName
          : entry.stockName,
      stockSymbol: existingEntry.stockSymbol.isNotEmpty
          ? existingEntry.stockSymbol
          : entry.stockSymbol,
      quantity: mergedQuantity,
      purchasePrice: mergedQuantity <= 0
          ? 0
          : mergedInvestedAmount / mergedQuantity,
      investedAmount: mergedInvestedAmount,
      createdAt: _earlierDate(existingEntry.createdAt, entry.createdAt),
    );
  }

  final List<_PortfolioEntry> mergedEntries = mergedByStockId.values.toList(
    growable: false,
  );
  final DateTime fallback = DateTime.fromMillisecondsSinceEpoch(0);
  mergedEntries.sort(
    (_PortfolioEntry a, _PortfolioEntry b) =>
        (b.createdAt ?? fallback).compareTo(a.createdAt ?? fallback),
  );

  return mergedEntries;
}

DateTime? _earlierDate(DateTime? first, DateTime? second) {
  if (first == null) {
    return second;
  }

  if (second == null) {
    return first;
  }

  return first.isBefore(second) ? first : second;
}

class _PortfolioSummary {
  const _PortfolioSummary({
    required this.totalValue,
    required this.totalInvestment,
    required this.profitLoss,
    required this.changePercent,
  });

  factory _PortfolioSummary.fromHoldings(List<_PortfolioHolding> holdings) {
    final double totalInvestment = holdings.fold<double>(
      0,
      (double total, _PortfolioHolding holding) =>
          total + holding.investedValue,
    );
    final double totalValue = holdings.fold<double>(
      0,
      (double total, _PortfolioHolding holding) => total + holding.currentValue,
    );
    final double profitLoss = totalValue - totalInvestment;

    return _PortfolioSummary(
      totalValue: totalValue,
      totalInvestment: totalInvestment,
      profitLoss: profitLoss,
      changePercent: totalInvestment == 0
          ? 0
          : (profitLoss / totalInvestment) * 100,
    );
  }

  final double totalValue;
  final double totalInvestment;
  final double profitLoss;
  final double changePercent;
}

class _InvestorNotification {
  const _InvestorNotification({
    required this.label,
    required this.title,
    required this.message,
    required this.icon,
    required this.accent,
  });

  final String label;
  final String title;
  final String message;
  final IconData icon;
  final Color accent;
}

List<_InvestorNotification> _buildInvestorNotifications(
  _InvestorViewModel viewModel,
) {
  // Notifications are derived from live market and portfolio data so the
  // screen stays useful without requiring a separate Firestore collection.
  final List<_InvestorNotification> notifications = <_InvestorNotification>[];

  if (viewModel.holdings.isEmpty) {
    notifications.add(
      const _InvestorNotification(
        label: 'PORTFOLIO',
        title: 'Build your first position',
        message:
            'Your portfolio is currently empty. Add an investment to start tracking value, profit, and movement.',
        icon: Icons.pie_chart_outline_rounded,
        accent: Color(0xFF38BDF8),
      ),
    );
  } else {
    notifications.add(
      _InvestorNotification(
        label: 'PORTFOLIO',
        title: 'Portfolio snapshot updated',
        message:
            'You now hold ${viewModel.holdings.length} positions worth ${_formatCurrency(viewModel.summary.totalValue)} in total.',
        icon: Icons.account_balance_wallet_outlined,
        accent: const Color(0xFF22C55E),
      ),
    );

    final List<_PortfolioHolding> sortedHoldings =
        viewModel.holdings.toList(growable: false)..sort(
          (_PortfolioHolding a, _PortfolioHolding b) =>
              b.profitPercent.abs().compareTo(a.profitPercent.abs()),
        );
    final _PortfolioHolding topHolding = sortedHoldings.first;
    final bool positiveHolding = topHolding.profitPercent >= 0;

    notifications.add(
      _InvestorNotification(
        label: positiveHolding ? 'TOP GAINER' : 'WATCHLIST',
        title:
            '${topHolding.stockSymbol} is ${positiveHolding ? 'leading gains' : 'under pressure'}',
        message:
            'Your position in ${topHolding.companyName} is at ${_formatSignedPercent(topHolding.profitPercent)} (${_formatSignedCurrency(topHolding.profitLoss)}).',
        icon: positiveHolding
            ? Icons.trending_up_rounded
            : Icons.trending_down_rounded,
        accent: positiveHolding
            ? const Color(0xFF22C55E)
            : const Color(0xFFF87171),
      ),
    );
  }

  if (viewModel.stocks.isNotEmpty) {
    final _DashboardStock mostActiveStock = viewModel.stocks.first;
    final _DashboardCompany? company =
        viewModel.companyById[mostActiveStock.companyId];
    final bool positiveMarketMove = mostActiveStock.changePercent >= 0;

    notifications.add(
      _InvestorNotification(
        label: 'MARKET',
        title:
            '${mostActiveStock.stockSymbol} is moving ${positiveMarketMove ? 'up' : 'down'}',
        message:
            '${_companyNameForStock(mostActiveStock, company)} changed ${_formatSignedPercent(mostActiveStock.changePercent)} and is now trading at ${_formatCurrency(mostActiveStock.currentPrice)}.',
        icon: Icons.candlestick_chart_rounded,
        accent: positiveMarketMove
            ? const Color(0xFF38BDF8)
            : const Color(0xFFF59E0B),
      ),
    );
  }

  notifications.add(
    _InvestorNotification(
      label: 'SECURITY',
      title: 'Firebase session is active',
      message:
          'Your InvestIQ account remains signed in and synced with Firestore for live portfolio and market updates.',
      icon: Icons.verified_user_outlined,
      accent: const Color(0xFF38BDF8),
    ),
  );

  return notifications;
}

InputDecoration _sheetInputDecoration(String label) {
  return InputDecoration(
    labelText: label,
    labelStyle: const TextStyle(color: Colors.white70),
    filled: true,
    fillColor: Colors.white.withValues(alpha: 0.06),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(20),
      borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(20),
      borderSide: const BorderSide(color: Color(0xFF22C55E)),
    ),
    errorBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(20),
      borderSide: const BorderSide(color: Color(0xFFF87171)),
    ),
    focusedErrorBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(20),
      borderSide: const BorderSide(color: Color(0xFFF87171)),
    ),
  );
}

Stream<List<_DashboardCompany>> _watchApprovedCompanies() {
  return FirebaseService.instance.companies
      .where('status', isEqualTo: 'approved')
      .snapshots()
      .map(
        (QuerySnapshot<Map<String, dynamic>> snapshot) =>
            snapshot.docs
                .map(_DashboardCompany.fromSnapshot)
                .toList(growable: false)
              ..sort(
                (_DashboardCompany a, _DashboardCompany b) =>
                    a.companyName.compareTo(b.companyName),
              ),
      );
}

Stream<List<_DashboardStock>> _watchStocks() {
  return FirebaseService.instance.stocks.snapshots().map(
    (QuerySnapshot<Map<String, dynamic>> snapshot) =>
        snapshot.docs.map(_DashboardStock.fromSnapshot).toList(growable: false)
          ..sort(
            (_DashboardStock a, _DashboardStock b) =>
                b.changePercent.abs().compareTo(a.changePercent.abs()),
          ),
  );
}

Stream<List<_PortfolioEntry>> _watchPortfolioEntries(String userId) {
  return FirebaseService.instance.portfolios
      .where('user_id', isEqualTo: userId)
      .snapshots()
      .map(
        (QuerySnapshot<Map<String, dynamic>> snapshot) =>
            snapshot.docs
                .map(_PortfolioEntry.fromSnapshot)
                .toList(growable: false)
              ..sort((_PortfolioEntry a, _PortfolioEntry b) {
                final DateTime fallback = DateTime.fromMillisecondsSinceEpoch(
                  0,
                );
                return (b.createdAt ?? fallback).compareTo(
                  a.createdAt ?? fallback,
                );
              }),
      );
}

List<_UserTransaction> _mapTransactions(
  QuerySnapshot<Map<String, dynamic>> snapshot,
) {
  final List<_UserTransaction> transactions = snapshot.docs
      .map(_UserTransaction.fromSnapshot)
      .toList(growable: false);
  final DateTime fallback = DateTime.fromMillisecondsSinceEpoch(0);
  transactions.sort(
    (_UserTransaction a, _UserTransaction b) =>
        (b.timestamp ?? fallback).compareTo(a.timestamp ?? fallback),
  );
  return transactions;
}

Stream<List<_UserTransaction>> _watchUserTransactions(String userId) {
  final String normalizedUserId = userId.trim();
  if (normalizedUserId.isEmpty) {
    return const Stream<List<_UserTransaction>>.empty();
  }

  final Query<Map<String, dynamic>> baseQuery = FirebaseFirestore.instance
      .collection('transactions')
      .where('user_id', isEqualTo: normalizedUserId);

  final StreamController<List<_UserTransaction>> controller =
      StreamController<List<_UserTransaction>>();
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? subscription;
  bool usingFallback = false;

  void listenTo(Query<Map<String, dynamic>> query, {bool allowFallback = true}) {
    subscription = query.snapshots().listen(
      (QuerySnapshot<Map<String, dynamic>> snapshot) {
        if (controller.isClosed) {
          return;
        }
        controller.add(_mapTransactions(snapshot));
      },
      onError: (Object error, StackTrace stackTrace) async {
        if (controller.isClosed) {
          return;
        }
        if (allowFallback &&
            !usingFallback &&
            error is FirebaseException &&
            error.code == 'failed-precondition') {
          usingFallback = true;
          debugPrint(
            'InvestIQ transactions watch fell back to client ordering: ${error.message}',
          );
          await subscription?.cancel();
          listenTo(baseQuery, allowFallback: false);
          return;
        }
        debugPrint('InvestIQ transactions watch failed: $error');
        controller.addError(error, stackTrace);
      },
    );
  }

  listenTo(baseQuery.orderBy('timestamp', descending: true));

  controller.onCancel = () async {
    await subscription?.cancel();
    await controller.close();
  };

  return controller.stream;
}

void _showInvestorSnackBar(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(message)));
}

Future<void> _openTradeQuantityDialog(
  BuildContext context, {
  required _DashboardStock stock,
  required _TradeAction action,
}) async {
  final String? message = await showDialog<String>(
    context: context,
    builder: (BuildContext dialogContext) => _TradeQuantityDialog(
      parentContext: context,
      stock: stock,
      action: action,
    ),
  );

  if (!context.mounted || message == null || message.isEmpty) {
    return;
  }

  _showInvestorSnackBar(context, message);
}

Future<void> _openAddInvestmentSheet(
  BuildContext context,
  List<_DashboardStock> stocks, {
  String? initialStockId,
}) async {
  if (stocks.isEmpty) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        const SnackBar(content: Text('No stocks are available to invest in.')),
      );
    return;
  }

  final String? message = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) =>
        _AddInvestmentSheet(stocks: stocks, initialStockId: initialStockId),
  );

  if (!context.mounted || message == null || message.isEmpty) {
    return;
  }

  ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(message)));
}

Widget? _buildInvestorBackButton(BuildContext context) {
  if (!Navigator.of(context).canPop()) {
    return null;
  }

  return IconButton(
    icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
    onPressed: () {
      Navigator.pop(context);
    },
  );
}

PreferredSizeWidget _buildInvestorPageAppBar(
  BuildContext context,
  String title,
) {
  return AppBar(
    backgroundColor: Colors.transparent,
    foregroundColor: Colors.white,
    elevation: 0,
    scrolledUnderElevation: 0,
    surfaceTintColor: Colors.transparent,
    centerTitle: true,
    automaticallyImplyLeading: false,
    leading: _buildInvestorBackButton(context),
    title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
  );
}

PageRouteBuilder<void> _buildInvestorRoute(Widget screen) {
  return PageRouteBuilder<void>(
    transitionDuration: const Duration(milliseconds: 300),
    reverseTransitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (_, Animation<double> animation, __) => screen,
    transitionsBuilder: (_, Animation<double> animation, __, Widget child) {
      final Animation<double> fade = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
      );
      final Animation<Offset> slide = Tween<Offset>(
        begin: const Offset(0, 0.04),
        end: Offset.zero,
      ).animate(CurvedAnimation(parent: animation, curve: Curves.easeOutCubic));

      return FadeTransition(
        opacity: fade,
        child: SlideTransition(position: slide, child: child),
      );
    },
  );
}

Widget _buildScreenForInvestorTab(_InvestorTab tab) {
  return switch (tab) {
    _InvestorTab.home => const UserDashboardScreen(),
    _InvestorTab.portfolio => const PortfolioScreen(),
    _InvestorTab.explore => const ExploreStocksScreen(),
    _InvestorTab.news => const NewsScreen(),
    _InvestorTab.notifications => const NotificationsScreen(),
    _InvestorTab.profile => const ProfileScreen(),
    _InvestorTab.settings => const SettingsScreen(),
  };
}

void _navigateToInvestorTab(
  BuildContext context,
  _InvestorTab nextTab, {
  required _InvestorTab currentTab,
  _InvestorNavigationMode navigationMode = _InvestorNavigationMode.replace,
}) {
  if (nextTab == currentTab) {
    return;
  }

  final PageRouteBuilder<void> route = _buildInvestorRoute(
    _buildScreenForInvestorTab(nextTab),
  );

  if (navigationMode == _InvestorNavigationMode.push) {
    Navigator.of(context).push(route);
    return;
  }

  Navigator.of(context).pushReplacement(route);
}

bool _showsBottomNavigation(_InvestorTab currentTab) {
  return switch (currentTab) {
    _InvestorTab.home ||
    _InvestorTab.portfolio ||
    _InvestorTab.explore ||
    _InvestorTab.news ||
    _InvestorTab.profile => true,
    _InvestorTab.notifications || _InvestorTab.settings => false,
  };
}

int _bottomNavigationIndexForTab(_InvestorTab currentTab) {
  return switch (currentTab) {
    _InvestorTab.home => 0,
    _InvestorTab.portfolio => 1,
    _InvestorTab.explore => 2,
    _InvestorTab.news => 3,
    _InvestorTab.profile => 4,
    _InvestorTab.notifications || _InvestorTab.settings => 0,
  };
}

AppDrawerDestination? _drawerDestinationForTab(_InvestorTab currentTab) {
  return switch (currentTab) {
    _InvestorTab.home => AppDrawerDestination.home,
    _InvestorTab.portfolio => AppDrawerDestination.portfolio,
    _InvestorTab.explore => AppDrawerDestination.exploreStocks,
    _InvestorTab.news => null,
    _InvestorTab.notifications => AppDrawerDestination.notifications,
    _InvestorTab.profile => AppDrawerDestination.profile,
    _InvestorTab.settings => AppDrawerDestination.settings,
  };
}

_InvestorTab _investorTabForDrawerDestination(
  AppDrawerDestination destination,
) {
  return switch (destination) {
    AppDrawerDestination.home => _InvestorTab.home,
    AppDrawerDestination.portfolio => _InvestorTab.portfolio,
    AppDrawerDestination.exploreStocks => _InvestorTab.explore,
    AppDrawerDestination.notifications => _InvestorTab.notifications,
    AppDrawerDestination.profile => _InvestorTab.profile,
    AppDrawerDestination.settings => _InvestorTab.settings,
  };
}

Future<void> _logoutToLogin(BuildContext context) async {
  await FirebaseAuth.instance.signOut();
  if (!context.mounted) {
    return;
  }

  Navigator.of(context).pushAndRemoveUntil(
    MaterialPageRoute<void>(builder: (_) => const LoginScreen()),
    (Route<dynamic> _) => false,
  );
}

Future<void> _confirmProfileLogout(BuildContext context) async {
  final bool shouldLogout =
      await showDialog<bool>(
        context: context,
        builder: (BuildContext dialogContext) {
          return AlertDialog(
            backgroundColor: const Color(0xFF08111F),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
            ),
            title: const Text(
              'Confirm Logout',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
            content: Text(
              'Are you sure you want to logout from InvestIQ?',
              style: TextStyle(color: Colors.white.withValues(alpha: 0.76)),
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.pop(dialogContext, false);
                },
                child: const Text(
                  'Cancel',
                  style: TextStyle(color: Colors.white70),
                ),
              ),
              FilledButton(
                onPressed: () {
                  Navigator.pop(dialogContext, true);
                },
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF22C55E),
                  foregroundColor: Colors.white,
                ),
                child: const Text('Logout'),
              ),
            ],
          );
        },
      ) ??
      false;

  if (!shouldLogout || !context.mounted) {
    return;
  }

  await _logoutToLogin(context);
}

void _scheduleLoginRedirect(BuildContext context) {
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!context.mounted) {
      return;
    }

    Navigator.of(
      context,
    ).pushNamedAndRemoveUntil('/login', (Route<dynamic> _) => false);
  });
}

String _displayUserName(AccountProfile? account, User user) {
  final String accountName = (account?.name ?? '').trim();
  if (accountName.isNotEmpty) {
    return accountName;
  }

  final String authName = (user.displayName ?? '').trim();
  if (authName.isNotEmpty) {
    return authName;
  }

  final String email = (user.email ?? '').trim();
  if (email.contains('@')) {
    return email.split('@').first;
  }

  return 'Investor';
}

bool _matchesStock({
  required _DashboardStock stock,
  required _DashboardCompany? company,
  required String query,
}) {
  final String normalized = _normalizeQuery(query);
  if (normalized.isEmpty) {
    return true;
  }

  return _normalizeQuery(stock.stockName).contains(normalized) ||
      _normalizeQuery(stock.stockSymbol).contains(normalized) ||
      _normalizeQuery(stock.description).contains(normalized) ||
      _normalizeQuery(
        _companyNameForStock(stock, company),
      ).contains(normalized) ||
      _normalizeQuery(company?.industry ?? '').contains(normalized);
}

String _normalizeQuery(String value) => value.trim().toLowerCase();

int _compareLiveStocks(_DashboardStock a, _DashboardStock b) {
  final DateTime fallback = DateTime.fromMillisecondsSinceEpoch(0);
  final DateTime aUpdated = a.updatedAt ?? a.createdAt ?? fallback;
  final DateTime bUpdated = b.updatedAt ?? b.createdAt ?? fallback;
  final int updatedComparison = bUpdated.compareTo(aUpdated);
  if (updatedComparison != 0) {
    return updatedComparison;
  }

  return a.stockSymbol.compareTo(b.stockSymbol);
}

String _companyNameForStock(_DashboardStock stock, _DashboardCompany? company) {
  final String embeddedCompanyName = stock.companyName.trim();
  if (embeddedCompanyName.isNotEmpty) {
    return embeddedCompanyName;
  }

  final String linkedCompanyName = (company?.companyName ?? '').trim();
  if (linkedCompanyName.isNotEmpty) {
    return linkedCompanyName;
  }

  return 'Listed Company';
}

String _formatCurrency(double value) {
  return _wholeCurrencyFormatter.format(value);
}

String _formatSignedCurrency(double value) {
  final String formatted = _preciseCurrencyFormatter.format(value.abs());
  return '${value >= 0 ? '+' : '-'}$formatted';
}

String _formatSignedPercent(double value) {
  return '${value >= 0 ? '+' : '-'}${value.abs().toStringAsFixed(1)}%';
}

String _formatQuantity(double value) {
  if (value == value.roundToDouble()) {
    return _quantityFormatter.format(value.toInt());
  }

  return value.toStringAsFixed(2);
}

String _formatTransactionTimestamp(DateTime? timestamp) {
  if (timestamp == null) {
    return 'Awaiting timestamp';
  }

  return DateFormat('dd MMM yyyy, hh:mm a').format(timestamp);
}

List<Map<String, dynamic>> _buildNextPriceHistory(
  Object? rawHistory, {
  required double nextPrice,
  required Timestamp recordedAt,
  required double fallbackPrice,
  DateTime? fallbackTime,
}) {
  final List<Map<String, dynamic>> history = _normalizePriceHistoryMaps(
    rawHistory,
    fallbackPrice: fallbackPrice,
    fallbackTime: fallbackTime,
  );

  history.add(<String, dynamic>{'price': nextPrice, 'time': recordedAt});

  if (history.length <= _stockPriceHistoryLimit) {
    return history;
  }

  return history.sublist(history.length - _stockPriceHistoryLimit);
}

List<Map<String, dynamic>> _normalizePriceHistoryMaps(
  Object? value, {
  required double fallbackPrice,
  DateTime? fallbackTime,
}) {
  final List<Map<String, dynamic>> history = <Map<String, dynamic>>[];

  if (value is List) {
    for (final Object? entry in value) {
      if (entry is! Map) {
        continue;
      }

      final double price = _readDouble(entry['price']);
      if (price <= 0) {
        continue;
      }

      final Map<String, dynamic> normalized = <String, dynamic>{
        'price': double.parse(price.toStringAsFixed(2)),
      };
      final Timestamp? timestamp = _readTimestamp(entry['time']);
      if (timestamp != null) {
        normalized['time'] = timestamp;
      }
      history.add(normalized);
    }
  }

  if (history.isEmpty && fallbackPrice > 0) {
    final Map<String, dynamic> seededPoint = <String, dynamic>{
      'price': double.parse(fallbackPrice.toStringAsFixed(2)),
    };
    final Timestamp? fallbackTimestamp = fallbackTime == null
        ? null
        : Timestamp.fromDate(fallbackTime);
    if (fallbackTimestamp != null) {
      seededPoint['time'] = fallbackTimestamp;
    }
    history.add(seededPoint);
  }

  if (history.length <= _stockPriceHistoryLimit) {
    return history;
  }

  return history.sublist(history.length - _stockPriceHistoryLimit);
}

List<StockPriceHistoryPoint> _readPriceHistory(
  Object? value, {
  required double fallbackPrice,
  DateTime? fallbackTime,
}) {
  final List<StockPriceHistoryPoint> history = <StockPriceHistoryPoint>[];

  if (value is List) {
    for (final Object? entry in value) {
      if (entry is! Map) {
        continue;
      }

      final double price = _readDouble(entry['price']);
      if (price <= 0) {
        continue;
      }

      history.add(
        StockPriceHistoryPoint(
          price: double.parse(price.toStringAsFixed(2)),
          time: _readDateTime(entry['time']),
        ),
      );
    }
  }

  if (history.isEmpty && fallbackPrice > 0) {
    history.add(
      StockPriceHistoryPoint(
        price: double.parse(fallbackPrice.toStringAsFixed(2)),
        time: fallbackTime,
      ),
    );
  }

  if (history.length <= _stockPriceHistoryLimit) {
    return history;
  }

  return history.sublist(history.length - _stockPriceHistoryLimit);
}

String _readString(Object? value) {
  return switch (value) {
    String text => text.trim(),
    _ => '',
  };
}

double _readDouble(Object? value) {
  return switch (value) {
    int number => number.toDouble(),
    double number => number,
    String text => double.tryParse(text.trim()) ?? 0,
    _ => 0,
  };
}

double? _readNullableDouble(Object? value) {
  return switch (value) {
    int number => number.toDouble(),
    double number => number,
    String text => double.tryParse(text.trim()),
    _ => null,
  };
}

DateTime? _readDateTime(Object? value) {
  return switch (value) {
    Timestamp timestamp => timestamp.toDate(),
    _ => null,
  };
}

Timestamp? _readTimestamp(Object? value) {
  return switch (value) {
    Timestamp timestamp => timestamp,
    DateTime dateTime => Timestamp.fromDate(dateTime),
    _ => null,
  };
}

double _firstPositive(List<double> values) {
  for (final double value in values) {
    if (value > 0) {
      return value;
    }
  }

  return 0;
}
