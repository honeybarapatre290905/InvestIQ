import 'package:cloud_firestore/cloud_firestore.dart';

/// Mirrors the `company_requests` collection.
class CompanyRequestModel {
  const CompanyRequestModel({
    required this.requestId,
    required this.companyName,
    required this.companyEmail,
    required this.companyDescription,
    required this.companyLogo,
    required this.requestedAt,
    required this.status,
  });

  final String requestId;
  final String companyName;
  final String companyEmail;
  final String companyDescription;
  final String companyLogo;
  final DateTime? requestedAt;
  final String status;

  bool get isPending => status == 'pending';

  factory CompanyRequestModel.fromSnapshot(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
  ) {
    final Map<String, dynamic> data = snapshot.data() ?? <String, dynamic>{};

    return CompanyRequestModel(
      requestId: (data['requestId'] as String? ?? snapshot.id).trim(),
      companyName: (data['companyName'] as String? ?? '').trim(),
      companyEmail: (data['companyEmail'] as String? ?? '')
          .trim()
          .toLowerCase(),
      companyDescription: (data['companyDescription'] as String? ?? '').trim(),
      companyLogo: (data['companyLogo'] as String? ?? '').trim(),
      requestedAt: _readTimestamp(data['requestedAt']),
      status: (data['status'] as String? ?? 'pending').trim().toLowerCase(),
    );
  }
}

/// Mirrors the approved `companies` collection.
///
/// `requestedAt` is intentionally denormalized here so admin history can be
/// rendered from a single collection query.
class CompanyModel {
  const CompanyModel({
    required this.companyId,
    required this.companyName,
    required this.companyEmail,
    required this.companyDescription,
    required this.logo,
    required this.requestedAt,
    required this.approvedAt,
    required this.approvedBy,
  });

  final String companyId;
  final String companyName;
  final String companyEmail;
  final String companyDescription;
  final String logo;
  final DateTime? requestedAt;
  final DateTime? approvedAt;
  final String approvedBy;

  factory CompanyModel.fromSnapshot(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
  ) {
    final Map<String, dynamic> data = snapshot.data() ?? <String, dynamic>{};

    return CompanyModel(
      companyId: (data['companyId'] as String? ??
              data['uid'] as String? ??
              snapshot.id)
          .trim(),
      companyName: (data['companyName'] as String? ??
              data['company_name'] as String? ??
              '')
          .trim(),
      companyEmail: (data['companyEmail'] as String? ??
              data['email'] as String? ??
              '')
          .trim()
          .toLowerCase(),
      companyDescription: (data['companyDescription'] as String? ??
              data['description'] as String? ??
              '')
          .trim(),
      logo: (data['logo'] as String? ?? data['logo_url'] as String? ?? '')
          .trim(),
      requestedAt:
          _readTimestamp(data['requestedAt'] ?? data['created_at'] ?? data['createdAt']),
      approvedAt: _readTimestamp(data['approvedAt'] ?? data['approved_at']),
      approvedBy: (data['approvedBy'] as String? ?? '').trim(),
    );
  }
}

DateTime? _readTimestamp(Object? value) {
  return switch (value) {
    Timestamp timestamp => timestamp.toDate(),
    _ => null,
  };
}
