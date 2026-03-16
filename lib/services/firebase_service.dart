import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

enum AppRole {
  user,
  company,
  admin;

  String get value => name;

  static AppRole fromString(String value) {
    return switch (value.trim().toLowerCase()) {
      'company' => AppRole.company,
      'admin' => AppRole.admin,
      _ => AppRole.user,
    };
  }
}

class AccountProfile {
  const AccountProfile({
    required this.uid,
    required this.name,
    required this.email,
    required this.role,
    required this.createdAt,
  });

  final String uid;
  final String name;
  final String email;
  final AppRole role;
  final DateTime? createdAt;

  factory AccountProfile.fromSnapshot(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
  ) {
    final Map<String, dynamic> data = snapshot.data() ?? <String, dynamic>{};

    return AccountProfile(
      uid: snapshot.id,
      name: (data['name'] as String? ?? '').trim(),
      email: (data['email'] as String? ?? '').trim().toLowerCase(),
      role: AppRole.fromString(data['role'] as String? ?? ''),
      createdAt: _readTimestamp(data['created_at']),
    );
  }
}

class CompanyProfile {
  const CompanyProfile({
    required this.id,
    required this.uid,
    required this.companyName,
    required this.description,
    required this.industry,
    required this.website,
    required this.location,
    required this.contactNumber,
    required this.status,
    required this.createdAt,
    required this.approvedAt,
    required this.stocksPublishedAt,
  });

  final String id;
  final String uid;
  final String companyName;
  final String description;
  final String industry;
  final String website;
  final String location;
  final String contactNumber;
  final String status;
  final DateTime? createdAt;
  final DateTime? approvedAt;
  final DateTime? stocksPublishedAt;

  bool get isApproved => status == 'approved';
  bool get isPending => status == 'pending';
  bool get isRejected => status == 'rejected';

  factory CompanyProfile.fromSnapshot(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
  ) {
    final Map<String, dynamic> data = snapshot.data() ?? <String, dynamic>{};

    return CompanyProfile(
      id: snapshot.id,
      uid: (data['uid'] as String? ?? '').trim(),
      companyName: (data['company_name'] as String? ?? '').trim(),
      description: (data['description'] as String? ?? '').trim(),
      industry: (data['industry'] as String? ?? '').trim(),
      website: (data['website'] as String? ?? '').trim(),
      location: (data['location'] as String? ?? '').trim(),
      contactNumber: (data['contact_number'] as String? ?? '').trim(),
      status: (data['status'] as String? ?? 'pending').trim().toLowerCase(),
      createdAt: _readTimestamp(data['created_at']),
      approvedAt: _readTimestamp(data['approved_at']),
      stocksPublishedAt: _readTimestamp(data['stocks_published_at']),
    );
  }
}

class StockRecord {
  const StockRecord({
    required this.id,
    required this.companyId,
    required this.stockSymbol,
    required this.initialPrice,
    required this.description,
    required this.createdAt,
  });

  final String id;
  final String companyId;
  final String stockSymbol;
  final double initialPrice;
  final String description;
  final DateTime? createdAt;

  factory StockRecord.fromSnapshot(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
  ) {
    final Map<String, dynamic> data = snapshot.data() ?? <String, dynamic>{};

    return StockRecord(
      id: snapshot.id,
      companyId: (data['company_id'] as String? ?? '').trim(),
      stockSymbol: (data['stock_symbol'] as String? ?? '').trim().toUpperCase(),
      initialPrice: _readDouble(data['initial_price']),
      description: (data['description'] as String? ?? '').trim(),
      createdAt: _readTimestamp(data['created_at']),
    );
  }
}

class AuthSession {
  const AuthSession({required this.account, this.company});

  final AccountProfile account;
  final CompanyProfile? company;
}

class FirebaseService {
  FirebaseService._();

  static final FirebaseService instance = FirebaseService._();

  static const String adminEmail = 'admin@investiq.com';
  static const String adminPassword = 'Admin@123';
  static const String adminDisplayName = 'InvestIQ Admin';

  FirebaseAuth get auth => FirebaseAuth.instance;
  FirebaseFirestore get firestore => FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get accounts =>
      firestore.collection('accounts');

  CollectionReference<Map<String, dynamic>> get companies =>
      firestore.collection('companies');

  CollectionReference<Map<String, dynamic>> get stocks =>
      firestore.collection('stocks');

  CollectionReference<Map<String, dynamic>> get portfolios =>
      firestore.collection('portfolios');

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
      final UserCredential createdCredential = await auth
          .createUserWithEmailAndPassword(
            email: adminEmail,
            password: adminPassword,
          );

      final User? adminUser = createdCredential.user;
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
    final DocumentReference<Map<String, dynamic>> accountRef = accounts.doc(
      user.uid,
    );
    final DocumentSnapshot<Map<String, dynamic>> accountSnapshot =
        await accountRef.get();

    final Map<String, dynamic> payload = <String, dynamic>{
      'name': (user.displayName ?? '').trim().isEmpty
          ? adminDisplayName
          : user.displayName!.trim(),
      'email': adminEmail,
      'role': AppRole.admin.value,
    };

    if (!accountSnapshot.exists) {
      payload['created_at'] = FieldValue.serverTimestamp();
    }

    await accountRef.set(payload, SetOptions(merge: true));
  }

  Future<AccountProfile?> getAccountByUid(String uid) async {
    final DocumentSnapshot<Map<String, dynamic>> snapshot = await accounts
        .doc(uid)
        .get();

    if (!snapshot.exists) {
      return null;
    }

    return AccountProfile.fromSnapshot(snapshot);
  }

  Stream<AccountProfile?> watchAccountByUid(String uid) {
    return accounts.doc(uid).snapshots().map((snapshot) {
      if (!snapshot.exists) {
        return null;
      }

      return AccountProfile.fromSnapshot(snapshot);
    });
  }

  Future<CompanyProfile?> getCompanyByUid(String uid) async {
    final QuerySnapshot<Map<String, dynamic>> query = await companies
        .where('uid', isEqualTo: uid)
        .limit(1)
        .get();

    if (query.docs.isEmpty) {
      return null;
    }

    return CompanyProfile.fromSnapshot(query.docs.first);
  }

  Stream<CompanyProfile?> watchCompanyByUid(String uid) {
    return companies.where('uid', isEqualTo: uid).limit(1).snapshots().map((
      QuerySnapshot<Map<String, dynamic>> snapshot,
    ) {
      if (snapshot.docs.isEmpty) {
        return null;
      }

      return CompanyProfile.fromSnapshot(snapshot.docs.first);
    });
  }

  Stream<List<CompanyProfile>> watchPendingCompanies() {
    return companies
        .where('status', isEqualTo: 'pending')
        .orderBy('created_at')
        .snapshots()
        .map(
          (QuerySnapshot<Map<String, dynamic>> snapshot) => snapshot.docs
              .map(CompanyProfile.fromSnapshot)
              .toList(growable: false),
        );
  }

  Stream<List<CompanyProfile>> watchAllCompanies() {
    return companies
        .orderBy('created_at', descending: true)
        .snapshots()
        .map(
          (QuerySnapshot<Map<String, dynamic>> snapshot) => snapshot.docs
              .map(CompanyProfile.fromSnapshot)
              .toList(growable: false),
        );
  }

  Stream<List<StockRecord>> watchCompanyStocks(String companyId) {
    return stocks
        .where('company_id', isEqualTo: companyId)
        .orderBy('created_at', descending: true)
        .snapshots()
        .map(
          (QuerySnapshot<Map<String, dynamic>> snapshot) => snapshot.docs
              .map(StockRecord.fromSnapshot)
              .toList(growable: false),
        );
  }

  Future<void> updateCompanyStatus({
    required String companyId,
    required String status,
  }) async {
    final Map<String, dynamic> payload = <String, dynamic>{'status': status};

    if (status == 'approved') {
      payload['approved_at'] = FieldValue.serverTimestamp();
    }

    await companies.doc(companyId).update(payload);
  }

  Future<void> publishStock({
    required String companyId,
    required String stockSymbol,
    required double initialPrice,
    required String description,
  }) async {
    final DocumentReference<Map<String, dynamic>> stockRef = stocks.doc();
    final WriteBatch batch = firestore.batch();
    final double normalizedInitialPrice = double.parse(
      initialPrice.toStringAsFixed(2),
    );

    batch.set(stockRef, <String, dynamic>{
      'company_id': companyId,
      'stock_symbol': stockSymbol.trim().toUpperCase(),
      'initial_price': normalizedInitialPrice,
      'price_history': <Map<String, dynamic>>[
        <String, dynamic>{
          'price': normalizedInitialPrice,
          'time': Timestamp.now(),
        },
      ],
      'description': description.trim(),
      'created_at': FieldValue.serverTimestamp(),
    });

    batch.update(companies.doc(companyId), <String, dynamic>{
      'stocks_published_at': FieldValue.serverTimestamp(),
    });

    await batch.commit();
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
