import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:investiq/services/auth_service.dart';
import 'package:investiq/services/firestore_service.dart';

class AdminPanelScreen extends StatelessWidget {
  AdminPanelScreen({super.key});

  final DateFormat _dateFormat = DateFormat('dd MMM yyyy, hh:mm a');
  final NumberFormat _currencyFormat = NumberFormat.currency(
    symbol: 'Rs. ',
    decimalDigits: 2,
  );

  @override
  Widget build(BuildContext context) {
    final User? currentUser = FirebaseAuth.instance.currentUser;

    if (currentUser == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) {
          Navigator.of(
            context,
          ).pushNamedAndRemoveUntil('/login', (Route<dynamic> _) => false);
        }
      });
      return const SizedBox.shrink();
    }

    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('users')
          .doc(currentUser.uid)
          .snapshots(),
      builder:
          (
            BuildContext context,
            AsyncSnapshot<DocumentSnapshot<Map<String, dynamic>>> userSnapshot,
          ) {
            if (userSnapshot.connectionState == ConnectionState.waiting &&
                !userSnapshot.hasData) {
              return const Scaffold(
                backgroundColor: Color(0xFF02050B),
                body: Center(child: CircularProgressIndicator()),
              );
            }

            final Map<String, dynamic> userData =
                userSnapshot.data?.data() ?? const <String, dynamic>{};
            final String role = (userData['role'] as String? ?? '')
                .trim()
                .toLowerCase();

            if (role != 'admin') {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (context.mounted) {
                  Navigator.of(context).pushNamedAndRemoveUntil(
                    '/landing',
                    (Route<dynamic> _) => false,
                  );
                }
              });
              return const SizedBox.shrink();
            }

            return Scaffold(
              backgroundColor: const Color(0xFF02050B),
              appBar: AppBar(
                backgroundColor: const Color(0xFF02050B),
                foregroundColor: Colors.white,
                automaticallyImplyLeading: false,
                leading: Navigator.of(context).canPop()
                    ? IconButton(
                        icon: const Icon(
                          Icons.arrow_back_rounded,
                          color: Colors.white,
                        ),
                        onPressed: () {
                          Navigator.pop(context);
                        },
                      )
                    : null,
                title: const Text('Admin Panel'),
                actions: [
                  TextButton.icon(
                    onPressed: () => _confirmAdminLogout(context),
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
                        child: ListView(
                          physics: const BouncingScrollPhysics(),
                          children: [
                            const _AdminHero(),
                            const SizedBox(height: 20),
                            _PendingRequestsSection(
                              adminUid: currentUser.uid,
                              dateFormat: _dateFormat,
                            ),
                            const SizedBox(height: 28),
                            const _SectionHeading(
                              title: 'Approval History',
                              description:
                                  'Company review decisions appear here with their approval or rejection status and review timestamps.',
                            ),
                            const SizedBox(height: 16),
                            _ApprovalHistorySection(dateFormat: _dateFormat),
                            const SizedBox(height: 28),
                            const _SectionHeading(
                              title: 'User Management',
                              description:
                                  'Review registered user accounts, wallet balances, and account creation dates, then remove user access when needed.',
                            ),
                            const SizedBox(height: 16),
                            _UserManagementSection(
                              adminUid: currentUser.uid,
                              dateFormat: _dateFormat,
                              currencyFormat: _currencyFormat,
                            ),
                            const SizedBox(height: 28),
                            const _SectionHeading(
                              title: 'Reports Generated',
                              description:
                                  'Live audit reports for user activity and admin user deletion actions.',
                            ),
                            const SizedBox(height: 16),
                            _ReportsSection(
                              dateFormat: _dateFormat,
                              currencyFormat: _currencyFormat,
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
  }
}

Future<void> _confirmAdminLogout(BuildContext context) async {
  final bool shouldLogout =
      await showDialog<bool>(
        context: context,
        builder: (BuildContext dialogContext) {
          return AlertDialog(
            title: const Text('Confirm Logout'),
            content: const Text(
              'Are you sure you want to logout from the Admin Panel?',
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.of(dialogContext).pop(false);
                },
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () {
                  Navigator.of(dialogContext).pop(true);
                },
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

  await AuthService.instance.signOut();
  if (!context.mounted) {
    return;
  }

  Navigator.of(
    context,
  ).pushNamedAndRemoveUntil('/login', (Route<dynamic> _) => false);
}

class _AdminHero extends StatelessWidget {
  const _AdminHero();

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
            'Admin Controls',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'Review company onboarding, manage user access, and monitor every generated admin report in real time from the same Firestore-backed panel.',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.74),
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}

class _PendingRequestsSection extends StatelessWidget {
  const _PendingRequestsSection({
    required this.adminUid,
    required this.dateFormat,
  });

  final String adminUid;
  final DateFormat dateFormat;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('companies')
          .where('status', isEqualTo: 'pending')
          .snapshots(),
      builder:
          (
            BuildContext context,
            AsyncSnapshot<QuerySnapshot<Map<String, dynamic>>> snapshot,
          ) {
            final List<QueryDocumentSnapshot<Map<String, dynamic>>> requests =
                (snapshot.data?.docs ??
                        const <QueryDocumentSnapshot<Map<String, dynamic>>>[])
                    .toList(growable: false)
                  ..sort((a, b) {
                    final DateTime fallback =
                        DateTime.fromMillisecondsSinceEpoch(0);
                    return (_readDateTime(b.data(), const <String>[
                              'created_at',
                            ]) ??
                            fallback)
                        .compareTo(
                          _readDateTime(a.data(), const <String>[
                                'created_at',
                              ]) ??
                              fallback,
                        );
                  });

            if (snapshot.connectionState == ConnectionState.waiting &&
                requests.isEmpty) {
              return const Padding(
                padding: EdgeInsets.symmetric(vertical: 28),
                child: Center(child: CircularProgressIndicator()),
              );
            }

            if (snapshot.hasError) {
              return const _AdminStateCard(
                title: 'Unable to load pending requests',
                message:
                    'Firestore could not return documents from the companies collection.',
              );
            }

            if (requests.isEmpty) {
              return const _AdminStateCard(
                title: 'No pending company requests',
                message:
                    'New company registrations will appear here as soon as their Firestore documents are created.',
              );
            }

            return ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: requests.length,
              separatorBuilder: (_, __) => const SizedBox(height: 16),
              itemBuilder: (BuildContext context, int index) {
                return _CompanyRequestCard(
                  adminUid: adminUid,
                  companyDoc: requests[index],
                  dateFormat: dateFormat,
                );
              },
            );
          },
    );
  }
}

class _CompanyRequestCard extends StatefulWidget {
  const _CompanyRequestCard({
    required this.adminUid,
    required this.companyDoc,
    required this.dateFormat,
  });

  final String adminUid;
  final QueryDocumentSnapshot<Map<String, dynamic>> companyDoc;
  final DateFormat dateFormat;

  @override
  State<_CompanyRequestCard> createState() => _CompanyRequestCardState();
}

class _CompanyRequestCardState extends State<_CompanyRequestCard> {
  bool _isUpdating = false;

  Map<String, dynamic> get _data => widget.companyDoc.data();

  String get _companyName => _readText(_data, const <String>[
    'company_name',
    'companyName',
  ], fallback: 'Unnamed company');

  @override
  Widget build(BuildContext context) {
    final DateTime? createdAt = _readDateTime(_data, const <String>[
      'created_at',
      'createdAt',
    ]);
    final String email = _readText(_data, const <String>[
      'email',
      'companyEmail',
    ]);
    final String description = (_data['description'] as String? ?? '').trim();

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        color: Colors.white.withValues(alpha: 0.04),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _companyName,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      email,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.72),
                      ),
                    ),
                  ],
                ),
              ),
              if (_isUpdating)
                const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2.2),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            description,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.72),
              height: 1.5,
            ),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              color: Colors.white.withValues(alpha: 0.05),
            ),
            child: Text(
              'Requested At: ${_formatDate(widget.dateFormat, createdAt, fallback: 'Awaiting timestamp')}',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.82),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(height: 18),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              FilledButton.icon(
                onPressed: _isUpdating ? null : _approve,
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF22C55E),
                  foregroundColor: Colors.white,
                ),
                icon: const Icon(Icons.check_circle_outline_rounded),
                label: const Text('Approve'),
              ),
              OutlinedButton.icon(
                onPressed: _isUpdating ? null : _reject,
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFFF87171),
                  side: const BorderSide(color: Color(0xFFF87171)),
                ),
                icon: const Icon(Icons.cancel_outlined),
                label: const Text('Reject'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _approve() async {
    await _review(
      action: 'approved',
      successMessage: 'Company approved successfully.',
    );
  }

  Future<void> _reject() async {
    await _review(
      action: 'rejected',
      successMessage: 'Company request rejected.',
    );
  }

  Future<void> _review({
    required String action,
    required String successMessage,
  }) async {
    setState(() => _isUpdating = true);

    try {
      await FirestoreService.instance.reviewCompanyRegistration(
        companyId: widget.companyDoc.id,
        companyName: _companyName,
        action: action,
        adminId: widget.adminUid,
      );

      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(successMessage)));
    } catch (error) {
      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(readableAuthError(error))));
    } finally {
      if (mounted) {
        setState(() => _isUpdating = false);
      }
    }
  }
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({required this.title, required this.description});

  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
            color: Colors.white,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          description,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.68),
            height: 1.5,
          ),
        ),
      ],
    );
  }
}

class _ApprovalHistorySection extends StatelessWidget {
  const _ApprovalHistorySection({required this.dateFormat});

  final DateFormat dateFormat;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('company_review_reports')
          .orderBy('timestamp', descending: true)
          .snapshots(),
      builder:
          (
            BuildContext context,
            AsyncSnapshot<QuerySnapshot<Map<String, dynamic>>> snapshot,
          ) {
            final List<_ApprovalHistoryRecord> records =
                (snapshot.data?.docs ??
                        const <QueryDocumentSnapshot<Map<String, dynamic>>>[])
                    .map(_ApprovalHistoryRecord.fromSnapshot)
                    .toList(growable: false);
            final int approvedCount =
                records.where((record) => record.isApproved).length;
            final int rejectedCount =
                records.where((record) => record.isRejected).length;

            if (snapshot.connectionState == ConnectionState.waiting &&
                records.isEmpty) {
              return const Padding(
                padding: EdgeInsets.symmetric(vertical: 28),
                child: Center(child: CircularProgressIndicator()),
              );
            }

            if (snapshot.hasError) {
              return const _AdminStateCard(
                title: 'Unable to load approval history',
                message:
                    'Firestore could not return company review reports ordered by timestamp.',
              );
            }

            if (records.isEmpty) {
              return const _AdminStateCard(
                title: 'No approval history available yet',
                message: 'Approval decisions will appear here once recorded.',
              );
            }

            return Column(
              children: [
                _ApprovalHistorySummaryCard(
                  approvedCount: approvedCount,
                  rejectedCount: rejectedCount,
                ),
                const SizedBox(height: 16),
                ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: records.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 16),
                  itemBuilder: (BuildContext context, int index) {
                    return _ApprovalHistoryCard(
                      dateFormat: dateFormat,
                      record: records[index],
                    );
                  },
                ),
              ],
            );
          },
    );
  }
}

class _ApprovalHistoryRecord {
  const _ApprovalHistoryRecord({
    required this.companyId,
    required this.companyName,
    required this.decision,
    required this.adminId,
    required this.timestamp,
  });

  final String companyId;
  final String companyName;
  final String decision;
  final String adminId;
  final DateTime? timestamp;

  bool get isApproved => decision == 'approved';
  bool get isRejected => decision == 'rejected';

  String get decisionLabel {
    if (isApproved) {
      return 'Approved';
    }
    if (isRejected) {
      return 'Rejected';
    }
    if (decision.isEmpty || decision == 'unknown') {
      return 'Unknown';
    }

    return '${decision[0].toUpperCase()}${decision.substring(1)}';
  }

  factory _ApprovalHistoryRecord.fromSnapshot(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
  ) {
    final Map<String, dynamic> data = snapshot.data() ?? <String, dynamic>{};
    final String decision = _readText(
      data,
      const <String>['decision', 'action'],
      fallback: 'unknown',
    ).toLowerCase();

    return _ApprovalHistoryRecord(
      companyId: _readText(data, const <String>[
        'companyId',
        'company_id',
        'uid',
      ], fallback: snapshot.id),
      companyName: _readText(data, const <String>[
        'company_name',
        'companyName',
      ], fallback: 'Unnamed company'),
      decision: decision,
      adminId: _readText(
        data,
        const <String>['admin_id', 'adminId'],
        fallback: 'Admin unavailable',
      ),
      timestamp: _readDateTime(data, const <String>['timestamp']),
    );
  }
}

class _ApprovalHistorySummaryCard extends StatelessWidget {
  const _ApprovalHistorySummaryCard({
    required this.approvedCount,
    required this.rejectedCount,
  });

  final int approvedCount;
  final int rejectedCount;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        color: Colors.white.withValues(alpha: 0.04),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _HistoryDetail(
            label: 'Approved Companies',
            value: '$approvedCount',
          ),
          const SizedBox(height: 10),
          _HistoryDetail(
            label: 'Rejected Companies',
            value: '$rejectedCount',
          ),
        ],
      ),
    );
  }
}

class _ApprovalHistoryCard extends StatelessWidget {
  const _ApprovalHistoryCard({required this.dateFormat, required this.record});

  final DateFormat dateFormat;
  final _ApprovalHistoryRecord record;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        color: Colors.white.withValues(alpha: 0.04),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            record.companyName,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Status: ${record.decisionLabel}',
            style: TextStyle(color: Colors.white.withValues(alpha: 0.72)),
          ),
          const SizedBox(height: 16),
          _HistoryDetail(
            label: 'Time',
            value: _formatDate(dateFormat, record.timestamp),
          ),
          const SizedBox(height: 10),
          _HistoryDetail(
            label: 'Admin ID',
            value: record.adminId,
          ),
        ],
      ),
    );
  }
}

class _UserManagementSection extends StatelessWidget {
  const _UserManagementSection({
    required this.adminUid,
    required this.dateFormat,
    required this.currencyFormat,
  });

  final String adminUid;
  final DateFormat dateFormat;
  final NumberFormat currencyFormat;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('users')
          .where('role', isEqualTo: AppRole.user.value)
          .snapshots(),
      builder:
          (
            BuildContext context,
            AsyncSnapshot<QuerySnapshot<Map<String, dynamic>>> snapshot,
          ) {
            final List<AppUserModel> users =
                (snapshot.data?.docs ??
                        const <QueryDocumentSnapshot<Map<String, dynamic>>>[])
                    .map(AppUserModel.fromSnapshot)
                    .toList(growable: false)
                  ..sort((AppUserModel a, AppUserModel b) {
                    final DateTime fallback =
                        DateTime.fromMillisecondsSinceEpoch(0);
                    return (b.createdAt ?? fallback).compareTo(
                      a.createdAt ?? fallback,
                    );
                  });

            if (snapshot.connectionState == ConnectionState.waiting &&
                users.isEmpty) {
              return const Padding(
                padding: EdgeInsets.symmetric(vertical: 28),
                child: Center(child: CircularProgressIndicator()),
              );
            }

            if (snapshot.hasError) {
              return const _AdminStateCard(
                title: 'Unable to load users',
                message:
                    'Firestore could not return registered user accounts from the users collection.',
              );
            }

            if (users.isEmpty) {
              return const _AdminStateCard(
                title: 'No registered users',
                message:
                    'User accounts will appear here after they complete signup.',
              );
            }

            return ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: users.length,
              separatorBuilder: (_, __) => const SizedBox(height: 16),
              itemBuilder: (BuildContext context, int index) {
                return _ManagedUserCard(
                  adminUid: adminUid,
                  user: users[index],
                  dateFormat: dateFormat,
                  currencyFormat: currencyFormat,
                );
              },
            );
          },
    );
  }
}

class _ManagedUserCard extends StatefulWidget {
  const _ManagedUserCard({
    required this.adminUid,
    required this.user,
    required this.dateFormat,
    required this.currencyFormat,
  });

  final String adminUid;
  final AppUserModel user;
  final DateFormat dateFormat;
  final NumberFormat currencyFormat;

  @override
  State<_ManagedUserCard> createState() => _ManagedUserCardState();
}

class _ManagedUserCardState extends State<_ManagedUserCard> {
  bool _isDeleting = false;

  @override
  Widget build(BuildContext context) {
    final String userName = widget.user.name.trim().isEmpty
        ? 'Unnamed user'
        : widget.user.name.trim();
    final String userEmail = widget.user.email.trim().isEmpty
        ? 'Email unavailable'
        : widget.user.email.trim();

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        color: Colors.white.withValues(alpha: 0.04),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      userName,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      userEmail,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.72),
                      ),
                    ),
                  ],
                ),
              ),
              if (_isDeleting)
                const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2.2),
                )
              else
                OutlinedButton.icon(
                  onPressed: _deleteUser,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFF87171),
                    side: const BorderSide(color: Color(0xFFF87171)),
                  ),
                  icon: const Icon(Icons.delete_outline_rounded),
                  label: const Text('Delete User'),
                ),
            ],
          ),
          const SizedBox(height: 16),
          _HistoryDetail(
            label: 'Wallet Balance',
            value: widget.currencyFormat.format(widget.user.walletBalance),
          ),
          const SizedBox(height: 10),
          _HistoryDetail(
            label: 'Account Created',
            value: _formatDate(widget.dateFormat, widget.user.createdAt),
          ),
          const SizedBox(height: 10),
          _HistoryDetail(label: 'User ID', value: widget.user.uid),
        ],
      ),
    );
  }

  Future<void> _deleteUser() async {
    final bool shouldDelete =
        await showDialog<bool>(
          context: context,
          builder: (BuildContext dialogContext) {
            return AlertDialog(
              title: const Text('Delete User'),
              content: const Text(
                'Are you sure you want to permanently delete this user account?',
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.of(dialogContext).pop(false);
                  },
                  child: const Text('Cancel'),
                ),
                TextButton(
                  onPressed: () {
                    Navigator.of(dialogContext).pop(true);
                  },
                  child: const Text('Delete'),
                ),
              ],
            );
          },
        ) ??
        false;

    if (!shouldDelete) {
      return;
    }

    setState(() => _isDeleting = true);

    try {
      await FirestoreService.instance.deleteUserAccountFromAdmin(
        adminId: widget.adminUid,
        user: widget.user,
      );

      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          const SnackBar(content: Text('User account deleted successfully.')),
        );
    } catch (error) {
      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(readableAuthError(error))));
    } finally {
      if (mounted) {
        setState(() => _isDeleting = false);
      }
    }
  }
}

class _ReportsSection extends StatelessWidget {
  const _ReportsSection({
    required this.dateFormat,
    required this.currencyFormat,
  });

  final DateFormat dateFormat;
  final NumberFormat currencyFormat;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _ReportListCard(
          title: 'User Activity Reports',
          description:
              'Account creation and successful user login events stream here with timestamps for admin review.',
          emptyTitle: 'No user activity reports yet',
          emptyMessage:
              'User signup and login activity will populate this report list automatically.',
          stream: FirebaseFirestore.instance
              .collection('user_activity_reports')
              .orderBy('timestamp', descending: true)
              .snapshots(),
          dateFormat: dateFormat,
          mapper: (List<QueryDocumentSnapshot<Map<String, dynamic>>> docs) =>
              docs.map(_userActivityReportEntry).toList(growable: false),
        ),
        const SizedBox(height: 16),
        _ReportListCard(
          title: 'Admin User Deletion Logs',
          description:
              'User account deletions triggered from the admin panel are recorded here with the responsible admin ID.',
          emptyTitle: 'No admin deletion logs yet',
          emptyMessage:
              'Delete a user from User Management to create the first admin action log.',
          stream: FirebaseFirestore.instance
              .collection('admin_user_actions')
              .orderBy('timestamp', descending: true)
              .snapshots(),
          dateFormat: dateFormat,
          mapper: (List<QueryDocumentSnapshot<Map<String, dynamic>>> docs) =>
              docs.map(_adminUserActionEntry).toList(growable: false),
        ),
      ],
    );
  }
}

class _ReportListCard extends StatelessWidget {
  const _ReportListCard({
    required this.title,
    required this.description,
    required this.emptyTitle,
    required this.emptyMessage,
    required this.stream,
    required this.dateFormat,
    required this.mapper,
  });

  final String title;
  final String description;
  final String emptyTitle;
  final String emptyMessage;
  final Stream<QuerySnapshot<Map<String, dynamic>>> stream;
  final DateFormat dateFormat;
  final List<_ReportEntry> Function(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
  )
  mapper;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        color: Colors.white.withValues(alpha: 0.04),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            description,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.68),
              height: 1.5,
            ),
          ),
          const SizedBox(height: 16),
          StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: stream,
            builder:
                (
                  BuildContext context,
                  AsyncSnapshot<QuerySnapshot<Map<String, dynamic>>> snapshot,
                ) {
                  final List<_ReportEntry> entries = mapper(
                    snapshot.data?.docs ??
                        const <QueryDocumentSnapshot<Map<String, dynamic>>>[],
                  );

                  if (snapshot.connectionState == ConnectionState.waiting &&
                      entries.isEmpty) {
                    return const Padding(
                      padding: EdgeInsets.symmetric(vertical: 20),
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }

                  if (snapshot.hasError) {
                    return const _InlineSectionState(
                      icon: Icons.error_outline_rounded,
                      title: 'Unable to load reports',
                      message:
                          'Firestore could not return these report documents right now.',
                    );
                  }

                  if (entries.isEmpty) {
                    return _InlineSectionState(
                      icon: Icons.receipt_long_rounded,
                      title: emptyTitle,
                      message: emptyMessage,
                    );
                  }

                  return ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: entries.length,
                    separatorBuilder: (_, __) => Divider(
                      color: Colors.white.withValues(alpha: 0.08),
                      height: 18,
                    ),
                    itemBuilder: (BuildContext context, int index) {
                      return _ReportEntryTile(
                        entry: entries[index],
                        dateFormat: dateFormat,
                      );
                    },
                  );
                },
          ),
        ],
      ),
    );
  }
}

class _ReportEntry {
  const _ReportEntry({
    required this.icon,
    required this.accentColor,
    required this.eventType,
    required this.relatedEntity,
    required this.timestamp,
    this.details = '',
  });

  final IconData icon;
  final Color accentColor;
  final String eventType;
  final String relatedEntity;
  final DateTime? timestamp;
  final String details;
}

class _ReportEntryTile extends StatelessWidget {
  const _ReportEntryTile({required this.entry, required this.dateFormat});

  final _ReportEntry entry;
  final DateFormat dateFormat;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: entry.accentColor.withValues(alpha: 0.14),
          ),
          child: Icon(entry.icon, color: entry.accentColor),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                entry.eventType,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                entry.relatedEntity,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.78),
                  height: 1.4,
                ),
              ),
              if (entry.details.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  entry.details,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.60),
                    height: 1.4,
                  ),
                ),
              ],
              const SizedBox(height: 6),
              Text(
                _formatDate(dateFormat, entry.timestamp),
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.54),
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _InlineSectionState extends StatelessWidget {
  const _InlineSectionState({
    required this.icon,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        color: Colors.white.withValues(alpha: 0.03),
      ),
      child: Column(
        children: [
          Icon(icon, color: const Color(0xFF38BDF8), size: 28),
          const SizedBox(height: 12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.66),
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}

class _HistoryDetail extends StatelessWidget {
  const _HistoryDetail({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 120,
          child: Text(
            label,
            style: TextStyle(color: Colors.white.withValues(alpha: 0.56)),
          ),
        ),
        Expanded(
          child: Text(value, style: const TextStyle(color: Colors.white)),
        ),
      ],
    );
  }
}

class _AdminStateCard extends StatelessWidget {
  const _AdminStateCard({required this.title, required this.message});

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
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
                Icons.admin_panel_settings_outlined,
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
    );
  }
}

_ReportEntry _companyReportEntry(
  QueryDocumentSnapshot<Map<String, dynamic>> snapshot,
) {
  final Map<String, dynamic> data = snapshot.data();
  final String action = _readText(data, const <String>['action']).toLowerCase();
  final bool isApproval = action == 'approved';
  final String companyName = _readText(data, const <String>[
    'company_name',
  ], fallback: 'Unknown company');
  final String adminId = _readText(data, const <String>[
    'admin_id',
  ], fallback: 'Admin unavailable');

  return _ReportEntry(
    icon: isApproval ? Icons.verified_rounded : Icons.cancel_rounded,
    accentColor: isApproval ? const Color(0xFF22C55E) : const Color(0xFFF87171),
    eventType: isApproval ? 'Company approved' : 'Company rejected',
    relatedEntity: companyName,
    details: 'Admin ID: $adminId',
    timestamp: _readDateTime(data, const <String>['timestamp']),
  );
}

_ReportEntry _stockPublishReportEntry(
  QueryDocumentSnapshot<Map<String, dynamic>> snapshot,
  NumberFormat currencyFormat,
) {
  final Map<String, dynamic> data = snapshot.data();
  final String companyName = _readText(data, const <String>[
    'company_name',
  ], fallback: 'Unknown company');
  final String stockSymbol = _readText(data, const <String>[
    'stock_symbol',
  ], fallback: 'N/A');
  final String stockName = _readText(data, const <String>[
    'stock_name',
  ], fallback: 'Unnamed stock');

  return _ReportEntry(
    icon: Icons.show_chart_rounded,
    accentColor: const Color(0xFF38BDF8),
    eventType: 'Stock published',
    relatedEntity: '$companyName - $stockSymbol',
    details:
        '$stockName - ${currencyFormat.format(_readNumeric(data, const <String>['stock_price']))}',
    timestamp: _readDateTime(data, const <String>['published_at']),
  );
}

_ReportEntry _userActivityReportEntry(
  QueryDocumentSnapshot<Map<String, dynamic>> snapshot,
) {
  final Map<String, dynamic> data = snapshot.data();
  final String activityType = _readText(data, const <String>[
    'activity_type',
  ]).toLowerCase();
  final bool isAccountCreated = activityType == 'account_created';
  final String userEmail = _readText(data, const <String>[
    'user_email',
  ], fallback: 'Email unavailable');
  final String userId = _readText(data, const <String>[
    'user_id',
  ], fallback: 'User unavailable');

  return _ReportEntry(
    icon: isAccountCreated ? Icons.person_add_alt_1 : Icons.login_rounded,
    accentColor: isAccountCreated
        ? const Color(0xFF22C55E)
        : const Color(0xFFFACC15),
    eventType: isAccountCreated ? 'Account created' : 'User login',
    relatedEntity: userEmail,
    details: 'User ID: $userId',
    timestamp: _readDateTime(data, const <String>['timestamp']),
  );
}

_ReportEntry _adminUserActionEntry(
  QueryDocumentSnapshot<Map<String, dynamic>> snapshot,
) {
  final Map<String, dynamic> data = snapshot.data();
  final String userName = _readText(data, const <String>[
    'user_name',
  ], fallback: 'Deleted user');
  final String userEmail = _readText(data, const <String>['user_email']);
  final String adminId = _readText(data, const <String>[
    'admin_id',
  ], fallback: 'Admin unavailable');

  return _ReportEntry(
    icon: Icons.delete_forever_rounded,
    accentColor: const Color(0xFFF87171),
    eventType: 'User deleted',
    relatedEntity: userEmail.isEmpty ? userName : '$userName - $userEmail',
    details: 'Admin ID: $adminId',
    timestamp: _readDateTime(data, const <String>['timestamp']),
  );
}

String _readText(
  Map<String, dynamic> data,
  List<String> keys, {
  String fallback = '',
}) {
  for (final String key in keys) {
    final String value = (data[key] as String? ?? '').trim();
    if (value.isNotEmpty) {
      return value;
    }
  }

  return fallback;
}

DateTime? _readDateTime(Map<String, dynamic> data, List<String> keys) {
  for (final String key in keys) {
    final Object? value = data[key];
    if (value is Timestamp) {
      return value.toDate();
    }
  }

  return null;
}

double _readNumeric(Map<String, dynamic> data, List<String> keys) {
  for (final String key in keys) {
    final Object? value = data[key];
    if (value is num) {
      return value.toDouble();
    }
    if (value is String) {
      final double? parsed = double.tryParse(value.trim());
      if (parsed != null) {
        return parsed;
      }
    }
  }

  return 0;
}

String _formatDate(
  DateFormat dateFormat,
  DateTime? value, {
  String fallback = 'Awaiting server timestamp',
}) {
  if (value == null) {
    return fallback;
  }

  return dateFormat.format(value);
}
