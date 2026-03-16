part of 'user_dashboard_screen.dart';

class StockDetailScreen extends StatelessWidget {
  const StockDetailScreen({
    super.key,
    required this.stock,
    required this.company,
  });

  final _DashboardStock stock;
  final _DashboardCompany? company;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseService.instance.stocks.doc(stock.id).snapshots(),
      builder:
          (
            BuildContext context,
            AsyncSnapshot<DocumentSnapshot<Map<String, dynamic>>> snapshot,
          ) {
            final _DashboardStock liveStock =
                snapshot.hasData && snapshot.data!.exists
                ? _DashboardStock.fromSnapshot(snapshot.data!)
                : stock;
            final bool positive = liveStock.changePercent >= 0;
            final Color accentColor = positive
                ? const Color(0xFF22C55E)
                : const Color(0xFFEF4444);
            final String companyName = _companyNameForStock(liveStock, company);
            final String companyDescription = liveStock.description.isNotEmpty
                ? liveStock.description
                : (company?.description.isNotEmpty ?? false)
                ? company!.description
                : 'This company is listed on InvestIQ and available for portfolio tracking.';
            final DateTime? lastUpdated =
                liveStock.updatedAt ?? liveStock.createdAt;

            return Scaffold(
              backgroundColor: const Color(0xFF02050B),
              appBar: AppBar(
                backgroundColor: const Color(0xFF02050B),
                foregroundColor: Colors.white,
                automaticallyImplyLeading: false,
                leading: _buildInvestorBackButton(context),
                title: Text(liveStock.stockSymbol),
                actions: [
                  TextButton.icon(
                    onPressed: () => _openTradeQuantityDialog(
                      context,
                      stock: liveStock,
                      action: _TradeAction.buy,
                    ),
                    style: TextButton.styleFrom(foregroundColor: Colors.white),
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Buy'),
                  ),
                  TextButton(
                    onPressed: () => _openTradeQuantityDialog(
                      context,
                      stock: liveStock,
                      action: _TradeAction.sell,
                    ),
                    style: TextButton.styleFrom(
                      foregroundColor: const Color(0xFFFCA5A5),
                    ),
                    child: const Text('Sell'),
                  ),
                  const SizedBox(width: 8),
                ],
              ),
              body: DecoratedBox(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color(0xFF09111F),
                      Color(0xFF040814),
                      Color(0xFF010203),
                    ],
                  ),
                ),
                child: SafeArea(
                  child: ListView(
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
                    children: [
                      _GlassCard(
                        accent: accentColor,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 10,
                              runSpacing: 10,
                              crossAxisAlignment: WrapCrossAlignment.center,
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
                                    liveStock.stockSymbol,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                _PerformanceBadge(
                                  changePercent: liveStock.changePercent,
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            Text(
                              companyName,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 28,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              company?.industry.isNotEmpty ?? false
                                  ? company!.industry
                                  : 'Public Market Listing',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.66),
                              ),
                            ),
                            const SizedBox(height: 24),
                            Text(
                              _formatCurrency(liveStock.currentPrice),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 32,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              '${_formatSignedCurrency(liveStock.currentPrice - liveStock.referencePrice)}  (${_formatSignedPercent(liveStock.changePercent)})',
                              style: TextStyle(
                                color: positive
                                    ? const Color(0xFF4ADE80)
                                    : const Color(0xFFF87171),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: _MiniMetricCard(
                              label: 'Current Price',
                              value: _formatCurrency(liveStock.currentPrice),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _MiniMetricCard(
                              label: 'Reference Price',
                              value: _formatCurrency(liveStock.referencePrice),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      _GlassCard(
                        accent: accentColor,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Expanded(
                                  child: Text(
                                    'Price Trend',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 18,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                Text(
                                  _formatStockDetailUpdatedAt(lastUpdated),
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.62),
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            StockPriceChart(
                              priceHistory: liveStock.priceHistory,
                              lineColor: accentColor,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'The chart refreshes automatically whenever Firestore receives a new stock price update.',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.68),
                                height: 1.45,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      _GlassCard(
                        accent: const Color(0xFF38BDF8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'About',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              companyDescription,
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.72),
                                height: 1.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      FilledButton.icon(
                        onPressed: () => _openTradeQuantityDialog(
                          context,
                          stock: liveStock,
                          action: _TradeAction.buy,
                        ),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(54),
                          backgroundColor: const Color(0xFF22C55E),
                          foregroundColor: Colors.white,
                        ),
                        icon: const Icon(Icons.add_rounded),
                        label: const Text('Add to Portfolio'),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
    );
  }
}

String _formatStockDetailUpdatedAt(DateTime? updatedAt) {
  if (updatedAt == null) {
    return 'Waiting for live data';
  }

  return 'Updated ${DateFormat('dd MMM, hh:mm a').format(updatedAt)}';
}
