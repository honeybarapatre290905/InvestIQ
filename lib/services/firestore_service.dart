import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:investiq/models/company_model.dart';
import 'package:investiq/models/stock_model.dart';

enum AppRole {
  admin,
  company,
  user;

  String get value => name;

  static AppRole fromValue(String value) {
    return switch (value.trim().toLowerCase()) {
      'admin' => AppRole.admin,
      'company' => AppRole.company,
      _ => AppRole.user,
    };
  }
}

class AppUserModel {
  const AppUserModel({
    required this.uid,
    required this.name,
    required this.email,
    required this.role,
    required this.annualIncome,
    required this.walletBalance,
    required this.createdAt,
  });

  final String uid;
  final String name;
  final String email;
  final AppRole role;
  final double annualIncome;
  final double walletBalance;
  final DateTime? createdAt;

  factory AppUserModel.fromSnapshot(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
  ) {
    final Map<String, dynamic> data = snapshot.data() ?? <String, dynamic>{};

    return AppUserModel(
      uid: (data['uid'] as String? ?? snapshot.id).trim(),
      name: (data['name'] as String? ?? '').trim(),
      email: (data['email'] as String? ?? '').trim().toLowerCase(),
      role: AppRole.fromValue(data['role'] as String? ?? ''),
      annualIncome: _readDouble(data['annual_income'] ?? data['annualIncome']),
      walletBalance: _readDouble(
        data['wallet_balance'] ?? data['walletBalance'],
      ),
      createdAt: _readTimestamp(data['createdAt'] ?? data['created_at']),
    );
  }
}

class TriggeredPriceAlert {
  const TriggeredPriceAlert({
    required this.id,
    required this.stockSymbol,
    required this.stockName,
    required this.targetPrice,
  });

  final String id;
  final String stockSymbol;
  final String stockName;
  final double targetPrice;
}

class FirestoreServiceException implements Exception {
  const FirestoreServiceException(this.message);

  final String message;

  @override
  String toString() => message;
}

class FirestoreService {
  FirestoreService._();

  static final FirestoreService instance = FirestoreService._();

  static const String adminEmail = 'admin@investiq.com';
  static const String adminPassword = 'Admin@123';
  static const String adminDisplayName = 'InvestIQ Admin';

  FirebaseAuth get auth => FirebaseAuth.instance;
  FirebaseFirestore get firestore => FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get usersCollection =>
      firestore.collection('users');

  CollectionReference<Map<String, dynamic>> get companyRequestsCollection =>
      firestore.collection('company_requests');

  CollectionReference<Map<String, dynamic>> get companiesCollection =>
      firestore.collection('companies');

  CollectionReference<Map<String, dynamic>> get stocksCollection =>
      firestore.collection('stocks');

  CollectionReference<Map<String, dynamic>> get portfoliosCollection =>
      firestore.collection('portfolios');

  CollectionReference<Map<String, dynamic>> get priceAlertsCollection =>
      firestore.collection('price_alerts');

  CollectionReference<Map<String, dynamic>> get transactionsCollection =>
      firestore.collection('transactions');

  CollectionReference<Map<String, dynamic>> get companyReportsCollection =>
      firestore.collection('company_reports');

  CollectionReference<Map<String, dynamic>> get companyReviewReportsCollection =>
      firestore.collection('company_review_reports');

  CollectionReference<Map<String, dynamic>> get stockPublishReportsCollection =>
      firestore.collection('stock_publish_reports');

  CollectionReference<Map<String, dynamic>> get userActivityReportsCollection =>
      firestore.collection('user_activity_reports');

  CollectionReference<Map<String, dynamic>> get adminUserActionsCollection =>
      firestore.collection('admin_user_actions');

  Future<void> initialize() async {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp();
    }

    await ensureDefaultAdminAccount();
  }

  Future<void> ensureDefaultAdminAccount() async {
    final User? currentUser = auth.currentUser;
    if (currentUser != null) {
      if ((currentUser.email ?? '').trim().toLowerCase() == adminEmail) {
        await syncAdminAccount(currentUser);
      }
      return;
    }

    try {
      final UserCredential credential = await auth
          .createUserWithEmailAndPassword(
            email: adminEmail,
            password: adminPassword,
          );
      final User? adminUser = credential.user;
      if (adminUser != null) {
        await adminUser.updateDisplayName(adminDisplayName);
        await syncAdminAccount(adminUser);
      }
      await auth.signOut();
    } on FirebaseAuthException catch (error) {
      if (error.code != 'email-already-in-use') {
        debugPrint('InvestIQ admin bootstrap skipped: ${error.code}');
        return;
      }

      try {
        final UserCredential signInCredential = await auth
            .signInWithEmailAndPassword(
              email: adminEmail,
              password: adminPassword,
            );
        final User? adminUser = signInCredential.user;
        if (adminUser != null) {
          await syncAdminAccount(adminUser);
        }
        await auth.signOut();
      } on FirebaseAuthException catch (signInError) {
        debugPrint(
          'InvestIQ admin bootstrap sign-in failed: ${signInError.code}',
        );
      }
    }
  }

  Future<void> syncAdminAccount(User user) async {
    final DocumentReference<Map<String, dynamic>> userRef = usersCollection.doc(
      user.uid,
    );
    final DocumentSnapshot<Map<String, dynamic>> snapshot = await userRef.get();

    final Map<String, dynamic> payload = <String, dynamic>{
      'uid': user.uid,
      'name': (user.displayName ?? '').trim().isEmpty
          ? adminDisplayName
          : user.displayName!.trim(),
      'email': adminEmail,
      'role': AppRole.admin.value,
    };

    if (!snapshot.exists) {
      payload['createdAt'] = FieldValue.serverTimestamp();
    }

    await userRef.set(payload, SetOptions(merge: true));
  }

  Future<void> createUserProfile({
    required String uid,
    required String name,
    required String email,
    required AppRole role,
    required double annualIncome,
    required double walletBalance,
  }) async {
    final String normalizedName = name.trim();
    final String normalizedEmail = email.trim().toLowerCase();
    final WriteBatch batch = firestore.batch();

    batch.set(usersCollection.doc(uid), <String, dynamic>{
      'uid': uid,
      'name': normalizedName,
      'email': normalizedEmail,
      'role': role.value,
      'annual_income': annualIncome,
      'wallet_balance': walletBalance,
      'createdAt': FieldValue.serverTimestamp(),
      'created_at': FieldValue.serverTimestamp(),
    });

    batch.set(userActivityReportsCollection.doc(), <String, dynamic>{
      'user_id': uid,
      'user_email': normalizedEmail,
      'activity_type': 'account_created',
      'timestamp': FieldValue.serverTimestamp(),
    });

    await batch.commit();
  }

  Future<void> createCompanyRegistration({
    required String uid,
    required String companyName,
    required String companyEmail,
    required String companyDescription,
    required String companyLogo,
  }) async {
    final WriteBatch batch = firestore.batch();

    batch.set(usersCollection.doc(uid), <String, dynamic>{
      'uid': uid,
      'name': companyName.trim(),
      'email': companyEmail.trim().toLowerCase(),
      'role': AppRole.company.value,
      'createdAt': FieldValue.serverTimestamp(),
    });

    batch.set(companiesCollection.doc(uid), <String, dynamic>{
      'uid': uid,
      'company_name': companyName.trim(),
      'email': companyEmail.trim().toLowerCase(),
      'description': companyDescription.trim(),
      'logo_url': companyLogo.trim(),
      'status': 'pending',
      'created_at': FieldValue.serverTimestamp(),
      'approved_at': null,
    });

    await batch.commit();
  }

  Future<void> logUserActivity({
    required String userId,
    required String userEmail,
    required String activityType,
  }) async {
    final String normalizedActivityType = activityType.trim().toLowerCase();
    if (normalizedActivityType != 'account_created' &&
        normalizedActivityType != 'login') {
      throw FirestoreServiceException(
        'Unsupported user activity type: $activityType.',
      );
    }

    await userActivityReportsCollection.add(<String, dynamic>{
      'user_id': userId,
      'user_email': userEmail.trim().toLowerCase(),
      'activity_type': normalizedActivityType,
      'timestamp': FieldValue.serverTimestamp(),
    });
  }

  Future<void> reviewCompanyRegistration({
    required String companyId,
    required String companyName,
    required String action,
    required String adminId,
  }) async {
    final String normalizedAction = action.trim().toLowerCase();
    if (normalizedAction != 'approved' && normalizedAction != 'rejected') {
      throw FirestoreServiceException(
        'Unsupported company review action: $action.',
      );
    }

    final DocumentReference<Map<String, dynamic>> companyRef =
        companiesCollection.doc(companyId);
    final DocumentSnapshot<Map<String, dynamic>> companySnapshot =
        await companyRef.get();

    if (!companySnapshot.exists) {
      throw const FirestoreServiceException(
        'This company request no longer exists.',
      );
    }

    final Map<String, dynamic> companyData =
        companySnapshot.data() ?? <String, dynamic>{};
    final String currentStatus = _readString(
      companyData['status'],
    ).toLowerCase();

    if (currentStatus != 'pending') {
      throw FirestoreServiceException(
        'Only pending companies can be reviewed. Current status: $currentStatus.',
      );
    }

    final String normalizedCompanyName = companyName.trim().isNotEmpty
        ? companyName.trim()
        : _readString(
            companyData['company_name'] ?? companyData['companyName'],
          );
    final bool isApproval = normalizedAction == 'approved';
    final WriteBatch batch = firestore.batch();
    final DocumentReference<Map<String, dynamic>> reviewReportRef =
        companyReviewReportsCollection.doc();

    batch.update(companyRef, <String, dynamic>{
      'status': normalizedAction,
      'approved_at': isApproval ? FieldValue.serverTimestamp() : null,
      'approvedAt': isApproval ? FieldValue.serverTimestamp() : null,
      'approved_by': isApproval ? adminId : null,
      'approvedBy': isApproval ? adminId : null,
    });

    batch.set(companyReportsCollection.doc(), <String, dynamic>{
      'company_id': companyId,
      'company_name': normalizedCompanyName,
      'action': normalizedAction,
      'admin_id': adminId,
      'timestamp': FieldValue.serverTimestamp(),
    });
    batch.set(reviewReportRef, <String, dynamic>{
      'company_id': companyId,
      'company_name': normalizedCompanyName,
      'decision': normalizedAction,
      'admin_id': adminId,
      'timestamp': FieldValue.serverTimestamp(),
    });

    await batch.commit();
  }

  Future<void> publishCompanyStock({
    required String companyId,
    required String companyName,
    required String stockName,
    required String stockSymbol,
    required double stockPrice,
  }) async {
    final String normalizedStockName = stockName.trim();
    final String normalizedStockSymbol = stockSymbol.trim().toUpperCase();
    final double normalizedStockPrice = double.parse(
      stockPrice.toStringAsFixed(2),
    );

    if (normalizedStockName.isEmpty || normalizedStockSymbol.isEmpty) {
      throw const FirestoreServiceException(
        'Enter a valid stock name and symbol.',
      );
    }

    final DocumentSnapshot<Map<String, dynamic>> companySnapshot =
        await companiesCollection.doc(companyId).get();

    if (!companySnapshot.exists) {
      throw const FirestoreServiceException(
        'Your company profile could not be found. Please sign in again.',
      );
    }

    final Map<String, dynamic> companyData =
        companySnapshot.data() ?? <String, dynamic>{};
    final String companyStatus = _readString(
      companyData['status'],
    ).toLowerCase();
    if (companyStatus != 'approved') {
      throw const FirestoreServiceException(
        'Only approved companies can publish stocks.',
      );
    }

    final String normalizedCompanyName = companyName.trim().isNotEmpty
        ? companyName.trim()
        : _readString(
            companyData['company_name'] ?? companyData['companyName'],
          );
    final DocumentReference<Map<String, dynamic>> stockRef = stocksCollection
        .doc();
    final WriteBatch batch = firestore.batch();

    batch.set(stockRef, <String, dynamic>{
      'stockId': stockRef.id,
      'companyId': companyId,
      'company_id': companyId,
      'companyName': normalizedCompanyName,
      'company_name': normalizedCompanyName,
      'stockName': normalizedStockName,
      'stock_name': normalizedStockName,
      'stockSymbol': normalizedStockSymbol,
      'stock_symbol': normalizedStockSymbol,
      'stockPrice': normalizedStockPrice,
      'stock_price': normalizedStockPrice,
      'price': normalizedStockPrice,
      'current_price': normalizedStockPrice,
      'initial_price': normalizedStockPrice,
      'price_history': <Map<String, dynamic>>[
        <String, dynamic>{
          'price': normalizedStockPrice,
          'time': Timestamp.now(),
        },
      ],
      'createdAt': FieldValue.serverTimestamp(),
      'created_at': FieldValue.serverTimestamp(),
    });

    batch.set(stockPublishReportsCollection.doc(), <String, dynamic>{
      'company_id': companyId,
      'company_name': normalizedCompanyName,
      'stock_id': stockRef.id,
      'stock_symbol': normalizedStockSymbol,
      'stock_name': normalizedStockName,
      'stock_price': normalizedStockPrice,
      'published_at': FieldValue.serverTimestamp(),
    });

    await batch.commit();
  }

  Future<void> addInvestmentToPortfolio({
    required String userId,
    required String stockId,
    required double quantity,
    required double purchasePrice,
  }) async {
    final double normalizedPurchasePrice = _roundCurrency(purchasePrice);
    if (quantity <= 0 || normalizedPurchasePrice <= 0) {
      throw const FirestoreServiceException('Enter a valid quantity.');
    }

    await buyStock(userId: userId, stockId: stockId, quantity: quantity);
  }

  Future<void> buyStock({
    required String userId,
    required String stockId,
    required double quantity,
    double? targetAlertPrice,
  }) async {
    if (quantity <= 0) {
      throw const FirestoreServiceException('Enter a valid quantity.');
    }

    final double? normalizedTargetAlertPrice = targetAlertPrice == null
        ? null
        : _roundCurrency(targetAlertPrice);
    if (normalizedTargetAlertPrice != null && normalizedTargetAlertPrice <= 0) {
      throw const FirestoreServiceException('Enter a valid alert price.');
    }

    final DocumentReference<Map<String, dynamic>> userRef = usersCollection.doc(
      userId,
    );
    final DocumentReference<Map<String, dynamic>> stockRef = stocksCollection
        .doc(stockId);
    final DocumentReference<Map<String, dynamic>> transactionRef =
        transactionsCollection.doc();
    final DocumentReference<Map<String, dynamic>> portfolioRef =
        portfoliosCollection.doc(_portfolioDocumentId(userId, stockId));
    final QuerySnapshot<Map<String, dynamic>> matchingPortfolioQuery =
        await portfoliosCollection
            .where('user_id', isEqualTo: userId)
            .where('stock_id', isEqualTo: stockId)
            .get();
    final DocumentReference<Map<String, dynamic>>? priceAlertRef =
        normalizedTargetAlertPrice == null ? null : priceAlertsCollection.doc();
    final double normalizedQuantity = double.parse(quantity.toString());
    final List<DocumentReference<Map<String, dynamic>>> portfolioRefs =
        <DocumentReference<Map<String, dynamic>>>[
          portfolioRef,
          ...matchingPortfolioQuery.docs.map(
            (QueryDocumentSnapshot<Map<String, dynamic>> doc) => doc.reference,
          ),
        ];

    await firestore.runTransaction((Transaction transaction) async {
      final DocumentSnapshot<Map<String, dynamic>> userSnapshot =
          await transaction.get(userRef);
      final DocumentSnapshot<Map<String, dynamic>> stockSnapshot =
          await transaction.get(stockRef);

      if (!userSnapshot.exists) {
        throw const FirestoreServiceException(
          'Your user profile could not be found. Please sign in again.',
        );
      }

      if (!stockSnapshot.exists) {
        throw const FirestoreServiceException(
          'This stock is no longer available for trading.',
        );
      }

      final Map<String, dynamic> userData =
          userSnapshot.data() ?? <String, dynamic>{};
      final Map<String, dynamic> stockData =
          stockSnapshot.data() ?? <String, dynamic>{};
      final double currentWalletBalance = _readWalletBalance(userData);
      final double currentStockPrice = _readCurrentStockPrice(stockData);

      if (currentStockPrice <= 0) {
        throw const FirestoreServiceException(
          'This stock does not have a valid live price right now.',
        );
      }

      double existingQuantity = 0;
      double existingInvestedAmount = 0;
      Object? createdAtValue;
      final Set<String> visitedPortfolioPaths = <String>{};
      final List<DocumentReference<Map<String, dynamic>>> legacyPortfolioRefs =
          <DocumentReference<Map<String, dynamic>>>[];

      for (final DocumentReference<Map<String, dynamic>> ref in portfolioRefs) {
        if (!visitedPortfolioPaths.add(ref.path)) {
          continue;
        }

        final DocumentSnapshot<Map<String, dynamic>> portfolioSnapshot =
            await transaction.get(ref);
        if (!portfolioSnapshot.exists) {
          continue;
        }

        final Map<String, dynamic> portfolioData =
            portfolioSnapshot.data() ?? <String, dynamic>{};
        final double portfolioQuantity = _readDouble(portfolioData['quantity']);
        if (portfolioQuantity > 0) {
          existingQuantity += portfolioQuantity;
          existingInvestedAmount += _readInvestedAmount(
            portfolioData,
            fallbackQuantity: portfolioQuantity,
          );
        }

        createdAtValue ??=
            portfolioData['created_at'] ?? portfolioData['createdAt'];

        if (ref.path != portfolioRef.path) {
          legacyPortfolioRefs.add(ref);
        }
      }

      final double totalCost = _roundCurrency(
        currentStockPrice * normalizedQuantity,
      );
      if (currentWalletBalance < totalCost) {
        throw const FirestoreServiceException('Insufficient wallet balance.');
      }

      final double updatedQuantity = double.parse(
        (existingQuantity + normalizedQuantity).toString(),
      );
      final double updatedInvestedAmount = _roundCurrency(
        existingInvestedAmount + totalCost,
      );
      final double updatedPurchasePrice = updatedQuantity <= 0
          ? _roundCurrency(currentStockPrice)
          : _roundCurrency(updatedInvestedAmount / updatedQuantity);
      final double updatedWalletBalance = _roundCurrency(
        currentWalletBalance - totalCost,
      );
      final String stockSymbol = _readString(
        stockData['stock_symbol'] ??
            stockData['stockSymbol'] ??
            stockData['symbol'],
      ).toUpperCase();
      final String stockName = _readString(
        stockData['stock_name'] ??
            stockData['stockName'] ??
            stockData['company_name'] ??
            stockData['companyName'],
      );
      final String normalizedStockName = stockName.isEmpty
          ? stockSymbol
          : stockName;

      if (normalizedTargetAlertPrice != null) {
        if (normalizedTargetAlertPrice <= currentStockPrice) {
          throw const FirestoreServiceException(
            'Alert price must be higher than the current stock price.',
          );
        }

        transaction.set(priceAlertRef!, <String, dynamic>{
          'user_id': userId,
          'stock_symbol': stockSymbol,
          'stock_name': normalizedStockName,
          'target_price': normalizedTargetAlertPrice,
          'triggered': false,
          'created_at': FieldValue.serverTimestamp(),
        });
      }

      transaction.set(portfolioRef, <String, dynamic>{
        'user_id': userId,
        'stock_id': stockId,
        'stock_symbol': stockSymbol,
        'stock_name': normalizedStockName,
        'purchase_price': updatedPurchasePrice,
        'quantity': updatedQuantity,
        'invested_amount': updatedInvestedAmount,
        'created_at': createdAtValue ?? FieldValue.serverTimestamp(),
        'updated_at': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      transaction.set(transactionRef, <String, dynamic>{
        'user_id': userId,
        'stock_id': stockId,
        'stock_symbol': stockSymbol,
        'stock_name': normalizedStockName,
        'quantity': normalizedQuantity,
        'price': _roundCurrency(currentStockPrice),
        'type': 'buy',
        'total_amount': totalCost,
        'timestamp': FieldValue.serverTimestamp(),
        'created_at': FieldValue.serverTimestamp(),
      });

      for (final DocumentReference<Map<String, dynamic>> legacyRef
          in legacyPortfolioRefs) {
        transaction.delete(legacyRef);
      }

      transaction.update(userRef, <String, dynamic>{
        'wallet_balance': updatedWalletBalance,
      });
    });
  }

  Future<List<TriggeredPriceAlert>> triggerEligiblePriceAlerts({
    required String userId,
    required String stockSymbol,
    required double currentPrice,
  }) async {
    final String normalizedUserId = userId.trim();
    final String normalizedStockSymbol = stockSymbol.trim().toUpperCase();
    final double normalizedCurrentPrice = _roundCurrency(currentPrice);

    if (normalizedUserId.isEmpty ||
        normalizedStockSymbol.isEmpty ||
        normalizedCurrentPrice <= 0) {
      return const <TriggeredPriceAlert>[];
    }

    final QuerySnapshot<Map<String, dynamic>> snapshot =
        await priceAlertsCollection
            .where('user_id', isEqualTo: normalizedUserId)
            .where('stock_symbol', isEqualTo: normalizedStockSymbol)
            .where('triggered', isEqualTo: false)
            .get();
    if (snapshot.docs.isEmpty) {
      return const <TriggeredPriceAlert>[];
    }

    final WriteBatch batch = firestore.batch();
    final List<TriggeredPriceAlert> triggeredAlerts = <TriggeredPriceAlert>[];

    for (final QueryDocumentSnapshot<Map<String, dynamic>> doc
        in snapshot.docs) {
      final Map<String, dynamic> data = doc.data();
      final double targetPrice = _roundCurrency(
        _readDouble(data['target_price']),
      );
      if (targetPrice <= 0 || normalizedCurrentPrice < targetPrice) {
        continue;
      }

      batch.update(doc.reference, <String, dynamic>{
        'triggered': true,
        'triggered_at': FieldValue.serverTimestamp(),
      });
      triggeredAlerts.add(
        TriggeredPriceAlert(
          id: doc.id,
          stockSymbol: normalizedStockSymbol,
          stockName: _readString(data['stock_name']),
          targetPrice: targetPrice,
        ),
      );
    }

    if (triggeredAlerts.isEmpty) {
      return const <TriggeredPriceAlert>[];
    }

    await batch.commit();
    return triggeredAlerts;
  }

  Future<void> sellStock({
    required String userId,
    required String stockId,
    required double quantity,
  }) async {
    if (quantity <= 0) {
      throw const FirestoreServiceException('Enter a valid quantity.');
    }

    final DocumentReference<Map<String, dynamic>> userRef = usersCollection.doc(
      userId,
    );
    final DocumentReference<Map<String, dynamic>> stockRef = stocksCollection
        .doc(stockId);
    final DocumentReference<Map<String, dynamic>> transactionRef =
        transactionsCollection.doc();
    final DocumentReference<Map<String, dynamic>> portfolioRef =
        portfoliosCollection.doc(_portfolioDocumentId(userId, stockId));
    final QuerySnapshot<Map<String, dynamic>> matchingPortfolioQuery =
        await portfoliosCollection
            .where('user_id', isEqualTo: userId)
            .where('stock_id', isEqualTo: stockId)
            .get();
    final double normalizedQuantity = double.parse(quantity.toString());
    final List<DocumentReference<Map<String, dynamic>>> portfolioRefs =
        <DocumentReference<Map<String, dynamic>>>[
          portfolioRef,
          ...matchingPortfolioQuery.docs.map(
            (QueryDocumentSnapshot<Map<String, dynamic>> doc) => doc.reference,
          ),
        ];

    await firestore.runTransaction((Transaction transaction) async {
      final DocumentSnapshot<Map<String, dynamic>> userSnapshot =
          await transaction.get(userRef);
      final DocumentSnapshot<Map<String, dynamic>> stockSnapshot =
          await transaction.get(stockRef);

      if (!userSnapshot.exists) {
        throw const FirestoreServiceException(
          'Your user profile could not be found. Please sign in again.',
        );
      }

      if (!stockSnapshot.exists) {
        throw const FirestoreServiceException(
          'This stock is no longer available for trading.',
        );
      }

      final Map<String, dynamic> userData =
          userSnapshot.data() ?? <String, dynamic>{};
      final Map<String, dynamic> stockData =
          stockSnapshot.data() ?? <String, dynamic>{};
      final double currentWalletBalance = _readWalletBalance(userData);
      final double currentStockPrice = _readCurrentStockPrice(stockData);

      if (currentStockPrice <= 0) {
        throw const FirestoreServiceException(
          'This stock does not have a valid live price right now.',
        );
      }

      double existingQuantity = 0;
      double existingInvestedAmount = 0;
      Object? createdAtValue;
      final Set<String> visitedPortfolioPaths = <String>{};
      final List<DocumentReference<Map<String, dynamic>>>
      existingPortfolioRefs = <DocumentReference<Map<String, dynamic>>>[];
      final List<DocumentReference<Map<String, dynamic>>> legacyPortfolioRefs =
          <DocumentReference<Map<String, dynamic>>>[];

      for (final DocumentReference<Map<String, dynamic>> ref in portfolioRefs) {
        if (!visitedPortfolioPaths.add(ref.path)) {
          continue;
        }

        final DocumentSnapshot<Map<String, dynamic>> portfolioSnapshot =
            await transaction.get(ref);
        if (!portfolioSnapshot.exists) {
          continue;
        }

        final Map<String, dynamic> portfolioData =
            portfolioSnapshot.data() ?? <String, dynamic>{};
        final double portfolioQuantity = _readDouble(portfolioData['quantity']);
        if (portfolioQuantity > 0) {
          existingQuantity += portfolioQuantity;
          existingInvestedAmount += _readInvestedAmount(
            portfolioData,
            fallbackQuantity: portfolioQuantity,
          );
        }

        createdAtValue ??=
            portfolioData['created_at'] ?? portfolioData['createdAt'];
        existingPortfolioRefs.add(ref);
        if (ref.path != portfolioRef.path) {
          legacyPortfolioRefs.add(ref);
        }
      }

      if (existingQuantity <= 0 || normalizedQuantity > existingQuantity) {
        throw const FirestoreServiceException('Not enough shares to sell.');
      }

      final double averagePurchasePrice = existingQuantity <= 0
          ? 0
          : _roundCurrency(existingInvestedAmount / existingQuantity);
      final double sellValue = _roundCurrency(
        currentStockPrice * normalizedQuantity,
      );
      final double remainingQuantity = double.parse(
        (existingQuantity - normalizedQuantity).toString(),
      );
      final double remainingInvestedAmount = remainingQuantity <= 0
          ? 0
          : _roundCurrency(averagePurchasePrice * remainingQuantity);
      final String stockSymbol = _readString(
        stockData['stock_symbol'] ??
            stockData['stockSymbol'] ??
            stockData['symbol'],
      ).toUpperCase();
      final String stockName = _readString(
        stockData['stock_name'] ??
            stockData['stockName'] ??
            stockData['company_name'] ??
            stockData['companyName'],
      );
      final String normalizedStockName = stockName.isEmpty
          ? stockSymbol
          : stockName;

      if (remainingQuantity > 0) {
        for (final DocumentReference<Map<String, dynamic>> ref
            in legacyPortfolioRefs) {
          transaction.delete(ref);
        }

        transaction.set(portfolioRef, <String, dynamic>{
          'user_id': userId,
          'stock_id': stockId,
          'stock_symbol': stockSymbol,
          'stock_name': stockName,
          'purchase_price': averagePurchasePrice,
          'quantity': remainingQuantity,
          'invested_amount': remainingInvestedAmount,
          'created_at': createdAtValue ?? FieldValue.serverTimestamp(),
          'updated_at': FieldValue.serverTimestamp(),
        });
      } else {
        for (final DocumentReference<Map<String, dynamic>> ref
            in existingPortfolioRefs) {
          transaction.delete(ref);
        }
      }

      transaction.set(transactionRef, <String, dynamic>{
        'user_id': userId,
        'stock_id': stockId,
        'stock_symbol': stockSymbol,
        'stock_name': normalizedStockName,
        'quantity': normalizedQuantity,
        'price': _roundCurrency(currentStockPrice),
        'type': 'sell',
        'total_amount': sellValue,
        'timestamp': FieldValue.serverTimestamp(),
        'created_at': FieldValue.serverTimestamp(),
      });

      transaction.update(userRef, <String, dynamic>{
        'wallet_balance': _roundCurrency(currentWalletBalance + sellValue),
      });
    });
  }

  Future<void> seedTransactionsFromPortfolio(String userId) async {
    final String normalizedUserId = userId.trim();
    if (normalizedUserId.isEmpty) {
      return;
    }

    final QuerySnapshot<Map<String, dynamic>> existingSnapshot =
        await transactionsCollection
            .where('user_id', isEqualTo: normalizedUserId)
            .limit(1)
            .get();
    if (existingSnapshot.docs.isNotEmpty) {
      return;
    }

    final QuerySnapshot<Map<String, dynamic>> portfolioSnapshot =
        await portfoliosCollection
            .where('user_id', isEqualTo: normalizedUserId)
            .get();
    if (portfolioSnapshot.docs.isEmpty) {
      return;
    }

    WriteBatch batch = firestore.batch();
    int pendingWrites = 0;

    for (final QueryDocumentSnapshot<Map<String, dynamic>> doc
        in portfolioSnapshot.docs) {
      final Map<String, dynamic> data = doc.data();
      final double quantity = _readDouble(data['quantity']);
      if (quantity <= 0) {
        continue;
      }

      final double investedAmount = _readInvestedAmount(
        data,
        fallbackQuantity: quantity,
      );
      final double purchasePrice =
          _readNullableDouble(
            data['purchase_price'] ?? data['purchasePrice'],
          ) ??
          (quantity <= 0 ? 0 : investedAmount / quantity);
      final String stockSymbol = _readString(
        data['stock_symbol'] ?? data['stockSymbol'],
      ).toUpperCase();
      final String stockName = _readString(data['stock_name'] ?? data['stockName']);
      final String normalizedStockName = stockName.isEmpty
          ? stockSymbol
          : stockName;
      final Object? createdAt =
          data['created_at'] ?? data['createdAt'] ?? FieldValue.serverTimestamp();

      final DocumentReference<Map<String, dynamic>> transactionRef =
          transactionsCollection.doc('seed_${doc.id}');

      batch.set(transactionRef, <String, dynamic>{
        'user_id': normalizedUserId,
        'stock_id': _readString(data['stock_id'] ?? data['stockId']),
        'stock_symbol': stockSymbol,
        'stock_name': normalizedStockName,
        'quantity': quantity,
        'price': _roundCurrency(purchasePrice),
        'type': 'buy',
        'total_amount': _roundCurrency(investedAmount),
        'timestamp': createdAt,
        'created_at': createdAt,
        'seeded': true,
      });

      pendingWrites += 1;
      if (pendingWrites >= 450) {
        await batch.commit();
        batch = firestore.batch();
        pendingWrites = 0;
      }
    }

    if (pendingWrites > 0) {
      await batch.commit();
    }
  }

  Future<AppUserModel?> getUserByUid(String uid) async {
    final DocumentSnapshot<Map<String, dynamic>> snapshot =
        await usersCollection.doc(uid).get();

    if (!snapshot.exists) {
      return null;
    }

    return AppUserModel.fromSnapshot(snapshot);
  }

  Stream<AppUserModel?> watchUserByUid(String uid) {
    return usersCollection.doc(uid).snapshots().map((snapshot) {
      if (!snapshot.exists) {
        return null;
      }

      return AppUserModel.fromSnapshot(snapshot);
    });
  }

  Stream<CompanyRequestModel?> watchCompanyRequest(String requestId) {
    return companyRequestsCollection.doc(requestId).snapshots().map((snapshot) {
      if (!snapshot.exists) {
        return null;
      }

      return CompanyRequestModel.fromSnapshot(snapshot);
    });
  }

  Stream<CompanyModel?> watchApprovedCompany(String companyId) {
    return companiesCollection.doc(companyId).snapshots().map((snapshot) {
      if (!snapshot.exists) {
        return null;
      }

      return CompanyModel.fromSnapshot(snapshot);
    });
  }

  Stream<List<CompanyRequestModel>> watchPendingCompanyRequests() {
    return companyRequestsCollection
        .where('status', isEqualTo: 'pending')
        .orderBy('requestedAt', descending: true)
        .snapshots()
        .map(
          (QuerySnapshot<Map<String, dynamic>> snapshot) => snapshot.docs
              .map(CompanyRequestModel.fromSnapshot)
              .toList(growable: false),
        );
  }

  Stream<List<CompanyModel>> watchApprovedCompanies() {
    return companiesCollection
        .where('status', isEqualTo: 'approved')
        .snapshots()
        .map((QuerySnapshot<Map<String, dynamic>> snapshot) {
          final List<CompanyModel> companies = snapshot.docs
              .map(CompanyModel.fromSnapshot)
              .toList(growable: false);
          companies.sort((CompanyModel a, CompanyModel b) {
            final DateTime fallback = DateTime.fromMillisecondsSinceEpoch(0);
            return (b.approvedAt ?? fallback).compareTo(
              a.approvedAt ?? fallback,
            );
          });
          return companies;
        });
  }

  Future<void> approveCompanyRequest({
    required String requestId,
    required String adminId,
  }) async {
    final DocumentReference<Map<String, dynamic>> requestRef =
        companyRequestsCollection.doc(requestId);
    final DocumentReference<Map<String, dynamic>> companyRef =
        companiesCollection.doc(requestId);
    final DocumentReference<Map<String, dynamic>> reportRef =
        companyReportsCollection.doc();
    final DocumentReference<Map<String, dynamic>> reviewReportRef =
        companyReviewReportsCollection.doc();

    await firestore.runTransaction((Transaction transaction) async {
      final DocumentSnapshot<Map<String, dynamic>> requestSnapshot =
          await transaction.get(requestRef);

      if (!requestSnapshot.exists) {
        throw const FirestoreServiceException(
          'This company request no longer exists.',
        );
      }

      final CompanyRequestModel request = CompanyRequestModel.fromSnapshot(
        requestSnapshot,
      );

      if (!request.isPending) {
        throw FirestoreServiceException(
          'Only pending requests can be approved. Current status: ${request.status}.',
        );
      }

      final String normalizedCompanyName = request.companyName.trim().isNotEmpty
          ? request.companyName.trim()
          : 'Unknown company';
      final Map<String, dynamic> requestData =
          requestSnapshot.data() ?? <String, dynamic>{};

      // Approval updates the request status and creates the approved company in
      // one transaction so the admin view cannot drift out of sync.
      transaction.update(requestRef, <String, dynamic>{'status': 'approved'});
      transaction.set(companyRef, <String, dynamic>{
        'companyId': requestId,
        'companyName': normalizedCompanyName,
        'companyEmail': request.companyEmail,
        'companyDescription': request.companyDescription,
        'logo': request.companyLogo,
        'requestedAt':
            requestData['requestedAt'] ?? FieldValue.serverTimestamp(),
        'approvedAt': FieldValue.serverTimestamp(),
        'approvedBy': adminId,
      });
      transaction.set(reportRef, <String, dynamic>{
        'company_id': requestId,
        'company_name': normalizedCompanyName,
        'action': 'approved',
        'admin_id': adminId,
        'timestamp': FieldValue.serverTimestamp(),
      });
      transaction.set(reviewReportRef, <String, dynamic>{
        'company_id': requestId,
        'company_name': normalizedCompanyName,
        'decision': 'approved',
        'admin_id': adminId,
        'timestamp': FieldValue.serverTimestamp(),
      });
    });
  }

  Future<void> rejectCompanyRequest({
    required String requestId,
    required String adminId,
  }) async {
    final DocumentReference<Map<String, dynamic>> requestRef =
        companyRequestsCollection.doc(requestId);
    final DocumentReference<Map<String, dynamic>> reportRef =
        companyReportsCollection.doc();
    final DocumentReference<Map<String, dynamic>> reviewReportRef =
        companyReviewReportsCollection.doc();

    await firestore.runTransaction((Transaction transaction) async {
      final DocumentSnapshot<Map<String, dynamic>> requestSnapshot =
          await transaction.get(requestRef);

      if (!requestSnapshot.exists) {
        throw const FirestoreServiceException(
          'This company request no longer exists.',
        );
      }

      final CompanyRequestModel request = CompanyRequestModel.fromSnapshot(
        requestSnapshot,
      );

      if (!request.isPending) {
        throw FirestoreServiceException(
          'Only pending requests can be rejected. Current status: ${request.status}.',
        );
      }

      final String normalizedCompanyName = request.companyName.trim().isNotEmpty
          ? request.companyName.trim()
          : 'Unknown company';
      transaction.update(requestRef, <String, dynamic>{'status': 'rejected'});
      transaction.set(reportRef, <String, dynamic>{
        'company_id': requestId,
        'company_name': normalizedCompanyName,
        'action': 'rejected',
        'admin_id': adminId,
        'timestamp': FieldValue.serverTimestamp(),
      });
      transaction.set(reviewReportRef, <String, dynamic>{
        'company_id': requestId,
        'company_name': normalizedCompanyName,
        'decision': 'rejected',
        'admin_id': adminId,
        'timestamp': FieldValue.serverTimestamp(),
      });
    });
  }

  Future<void> deleteUserAccountFromAdmin({
    required String adminId,
    required AppUserModel user,
  }) async {
    if (user.role != AppRole.user) {
      throw const FirestoreServiceException(
        'Only user accounts can be deleted from User Management.',
      );
    }

    final DocumentReference<Map<String, dynamic>> userRef = usersCollection.doc(
      user.uid,
    );
    final QuerySnapshot<Map<String, dynamic>> portfolioSnapshot =
        await portfoliosCollection.where('user_id', isEqualTo: user.uid).get();
    final List<DocumentReference<Map<String, dynamic>>> portfolioRefs =
        portfolioSnapshot.docs
            .map(
              (QueryDocumentSnapshot<Map<String, dynamic>> doc) =>
                  doc.reference,
            )
            .toList(growable: false);

    const int maxDeletesPerBatch = 425;
    int start = 0;
    bool wrotePrimaryBatch = false;

    while (!wrotePrimaryBatch || start < portfolioRefs.length) {
      final WriteBatch batch = firestore.batch();

      if (!wrotePrimaryBatch) {
        batch.delete(userRef);
        batch.set(adminUserActionsCollection.doc(), <String, dynamic>{
          'admin_id': adminId,
          'user_id': user.uid,
          'user_name': user.name,
          'user_email': user.email,
          'action': 'user_deleted',
          'timestamp': FieldValue.serverTimestamp(),
        });
        wrotePrimaryBatch = true;
      }

      final int end = start + maxDeletesPerBatch < portfolioRefs.length
          ? start + maxDeletesPerBatch
          : portfolioRefs.length;
      for (int index = start; index < end; index += 1) {
        batch.delete(portfolioRefs[index]);
      }
      start = end;

      await batch.commit();
    }
  }

  Future<void> addStock({
    required String companyId,
    required String stockName,
    required String stockSymbol,
    required double stockPrice,
  }) async {
    final DocumentReference<Map<String, dynamic>> stockRef = stocksCollection
        .doc();
    final double normalizedStockPrice = double.parse(
      stockPrice.toStringAsFixed(2),
    );

    String companyName = '';
    try {
      final DocumentSnapshot<Map<String, dynamic>> companySnapshot =
          await companiesCollection.doc(companyId).get();
      if (companySnapshot.exists) {
        final Map<String, dynamic> companyData =
            companySnapshot.data() ?? <String, dynamic>{};
        companyName = _readString(
          companyData['company_name'] ?? companyData['companyName'],
        );
      }
    } catch (_) {}

    if (companyName.trim().isEmpty) {
      try {
        final DocumentSnapshot<Map<String, dynamic>> userSnapshot =
            await usersCollection.doc(companyId).get();
        if (userSnapshot.exists) {
          final Map<String, dynamic> userData =
              userSnapshot.data() ?? <String, dynamic>{};
          companyName = _readString(
            userData['name'] ??
                userData['company_name'] ??
                userData['companyName'],
          );
        }
      } catch (_) {}
    }

    final String normalizedCompanyName = companyName.trim().isNotEmpty
        ? companyName.trim()
        : 'Unknown company';
    final String normalizedStockName = stockName.trim();
    final String normalizedStockSymbol = stockSymbol.trim().toUpperCase();
    final WriteBatch batch = firestore.batch();

    batch.set(stockRef, <String, dynamic>{
      'stockId': stockRef.id,
      'companyId': companyId,
      'company_id': companyId,
      'companyName': normalizedCompanyName,
      'company_name': normalizedCompanyName,
      'stockName': normalizedStockName,
      'stock_name': normalizedStockName,
      'stockSymbol': normalizedStockSymbol,
      'stock_symbol': normalizedStockSymbol,
      'stockPrice': normalizedStockPrice,
      'stock_price': normalizedStockPrice,
      'price_history': <Map<String, dynamic>>[
        <String, dynamic>{
          'price': normalizedStockPrice,
          'time': Timestamp.now(),
        },
      ],
      'createdAt': FieldValue.serverTimestamp(),
      'created_at': FieldValue.serverTimestamp(),
    });

    batch.set(stockPublishReportsCollection.doc(), <String, dynamic>{
      'company_id': companyId,
      'company_name': normalizedCompanyName,
      'stock_id': stockRef.id,
      'stock_symbol': normalizedStockSymbol,
      'stock_name': normalizedStockName,
      'stock_price': normalizedStockPrice,
      'published_at': FieldValue.serverTimestamp(),
    });

    await batch.commit();
  }

  Stream<List<StockModel>> watchStocks() {
    return stocksCollection
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map(
          (QuerySnapshot<Map<String, dynamic>> snapshot) => snapshot.docs
              .map(StockModel.fromSnapshot)
              .toList(growable: false),
        );
  }

  Stream<List<StockModel>> watchStocksByCompany(String companyId) {
    return stocksCollection
        .where('companyId', isEqualTo: companyId)
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map(
          (QuerySnapshot<Map<String, dynamic>> snapshot) => snapshot.docs
              .map(StockModel.fromSnapshot)
              .toList(growable: false),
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
    num number => number.toDouble(),
    String text => double.tryParse(text.replaceAll(',', '').trim()) ?? 0,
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

String _readString(Object? value) {
  return switch (value) {
    String text => text.trim(),
    _ => '',
  };
}

double _readWalletBalance(Map<String, dynamic> userData) {
  final bool hasStoredWalletBalance =
      userData.containsKey('wallet_balance') ||
      userData.containsKey('walletBalance');
  final double annualIncome = _readDouble(
    userData['annual_income'] ?? userData['annualIncome'],
  );

  return hasStoredWalletBalance
      ? _readDouble(userData['wallet_balance'] ?? userData['walletBalance'])
      : _roundCurrency(annualIncome * 0.10);
}

double _readCurrentStockPrice(Map<String, dynamic> stockData) {
  return _firstPositive(<double>[
    _readDouble(stockData['price']),
    _readDouble(stockData['stockPrice']),
    _readDouble(stockData['current_price']),
    _readDouble(stockData['initial_price']),
  ]);
}

double _readInvestedAmount(
  Map<String, dynamic> portfolioData, {
  required double fallbackQuantity,
}) {
  final double explicitInvestedAmount = _readDouble(
    portfolioData['invested_amount'] ?? portfolioData['investedAmount'],
  );
  if (explicitInvestedAmount > 0) {
    return explicitInvestedAmount;
  }

  return _roundCurrency(
    fallbackQuantity * _readDouble(portfolioData['purchase_price']),
  );
}

double _firstPositive(List<double> values) {
  for (final double value in values) {
    if (value > 0) {
      return value;
    }
  }

  return 0;
}

double _roundCurrency(double value) {
  return double.parse(value.toStringAsFixed(2));
}

String _portfolioDocumentId(String userId, String stockId) {
  return '${userId}_$stockId';
}
