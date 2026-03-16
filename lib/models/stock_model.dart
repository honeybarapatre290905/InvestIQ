import 'package:cloud_firestore/cloud_firestore.dart';

class StockModel {
  const StockModel({
    required this.stockId,
    required this.companyId,
    required this.stockName,
    required this.stockSymbol,
    required this.stockPrice,
    required this.createdAt,
  });

  final String stockId;
  final String companyId;
  final String stockName;
  final String stockSymbol;
  final double stockPrice;
  final DateTime? createdAt;

  factory StockModel.fromSnapshot(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
  ) {
    final Map<String, dynamic> data = snapshot.data() ?? <String, dynamic>{};

    return StockModel(
      stockId: (data['stockId'] as String? ?? snapshot.id).trim(),
      companyId: (data['companyId'] as String? ?? '').trim(),
      stockName: (data['stockName'] as String? ?? '').trim(),
      stockSymbol: (data['stockSymbol'] as String? ?? '')
          .trim()
          .toUpperCase(),
      stockPrice: _readDouble(data['stockPrice']),
      createdAt: _readTimestamp(data['createdAt']),
    );
  }
}

DateTime? _readTimestamp(Object? value) {
  return switch (value) {
    Timestamp timestamp => timestamp.toDate(),
    _ => null,
  };
}

double _readDouble(Object? value) {
  return switch (value) {
    int number => number.toDouble(),
    double number => number,
    String text => double.tryParse(text) ?? 0,
    _ => 0,
  };
}
