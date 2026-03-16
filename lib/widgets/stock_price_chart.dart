import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

class StockPriceHistoryPoint {
  const StockPriceHistoryPoint({required this.price, this.time});

  final double price;
  final DateTime? time;
}

class StockPriceChart extends StatelessWidget {
  const StockPriceChart({
    super.key,
    required this.priceHistory,
    this.lineColor = const Color(0xFF22C55E),
    this.height = 220,
  });

  final List<StockPriceHistoryPoint> priceHistory;
  final Color lineColor;
  final double height;

  @override
  Widget build(BuildContext context) {
    final List<FlSpot> spots = _buildSpots(priceHistory);
    if (spots.isEmpty) {
      return SizedBox(
        height: height,
        child: Center(
          child: Text(
            'Waiting for live price updates',
            style: TextStyle(color: Colors.white.withValues(alpha: 0.64)),
          ),
        ),
      );
    }

    double minY = spots.first.y;
    double maxY = spots.first.y;
    for (final FlSpot spot in spots.skip(1)) {
      if (spot.y < minY) {
        minY = spot.y;
      }
      if (spot.y > maxY) {
        maxY = spot.y;
      }
    }

    final double range = maxY - minY;
    final double padding = range == 0
        ? (maxY == 0 ? 1 : maxY.abs() * 0.04)
        : range * 0.18;

    return SizedBox(
      height: height,
      child: LineChart(
        LineChartData(
          minX: spots.first.x,
          maxX: spots.last.x,
          minY: minY - padding,
          maxY: maxY + padding,
          gridData: const FlGridData(show: false),
          borderData: FlBorderData(show: false),
          titlesData: const FlTitlesData(show: false),
          lineTouchData: const LineTouchData(enabled: false),
          lineBarsData: <LineChartBarData>[
            LineChartBarData(
              spots: spots,
              isCurved: true,
              curveSmoothness: 0.24,
              barWidth: 3,
              color: lineColor,
              isStrokeCapRound: true,
              dotData: const FlDotData(show: false),
              belowBarData: BarAreaData(
                show: true,
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: <Color>[
                    lineColor.withValues(alpha: 0.20),
                    lineColor.withValues(alpha: 0.02),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<FlSpot> _buildSpots(List<StockPriceHistoryPoint> history) {
    if (history.isEmpty) {
      return const <FlSpot>[];
    }

    final List<FlSpot> spots = history
        .asMap()
        .entries
        .map(
          (MapEntry<int, StockPriceHistoryPoint> entry) =>
              FlSpot(entry.key.toDouble(), entry.value.price),
        )
        .toList(growable: false);

    if (spots.length == 1) {
      return <FlSpot>[spots.first, FlSpot(1, spots.first.y)];
    }

    return spots;
  }
}
