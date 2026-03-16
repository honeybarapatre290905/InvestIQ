import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:investiq/services/auth_service.dart';
import 'package:investiq/services/firestore_service.dart';

class CompanyDashboard extends StatefulWidget {
  const CompanyDashboard({super.key});

  @override
  State<CompanyDashboard> createState() => _CompanyDashboardState();
}

class _CompanyDashboardState extends State<CompanyDashboard> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _stockNameController = TextEditingController();
  final TextEditingController _stockSymbolController = TextEditingController();
  final TextEditingController _stockPriceController = TextEditingController();
  final DateFormat _dateFormat = DateFormat('dd MMM yyyy, hh:mm a');

  bool _isSaving = false;

  @override
  void dispose() {
    _stockNameController.dispose();
    _stockSymbolController.dispose();
    _stockPriceController.dispose();
    super.dispose();
  }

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

            if (role != 'company') {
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

            return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
              stream: FirebaseFirestore.instance
                  .collection('companies')
                  .doc(currentUser.uid)
                  .snapshots(),
              builder:
                  (
                    BuildContext context,
                    AsyncSnapshot<DocumentSnapshot<Map<String, dynamic>>>
                    companySnapshot,
                  ) {
                    if (companySnapshot.connectionState ==
                            ConnectionState.waiting &&
                        !companySnapshot.hasData) {
                      return const Scaffold(
                        backgroundColor: Color(0xFF02050B),
                        body: Center(child: CircularProgressIndicator()),
                      );
                    }

                    final Map<String, dynamic> companyData =
                        companySnapshot.data?.data() ??
                        const <String, dynamic>{};
                    final String status =
                        (companyData['status'] as String? ?? 'pending')
                            .trim()
                            .toLowerCase();
                    final bool isApproved = status == 'approved';
                    final String companyName =
                        (companyData['company_name'] as String? ??
                                userData['name'] as String? ??
                                '')
                            .trim();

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
                        title: const Text('Company Dashboard'),
                        actions: [
                          TextButton.icon(
                            onPressed: () async {
                              await AuthService.instance.signOut();
                              if (context.mounted) {
                                Navigator.of(context).pushNamedAndRemoveUntil(
                                  '/landing',
                                  (Route<dynamic> _) => false,
                                );
                              }
                            },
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
                          child: SingleChildScrollView(
                            physics: const BouncingScrollPhysics(),
                            padding: const EdgeInsets.all(20),
                            child: Center(
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 980,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    _CompanyHero(
                                      companyName: companyName,
                                      companyData: companyData,
                                      status: status,
                                      dateFormat: _dateFormat,
                                    ),
                                    const SizedBox(height: 20),
                                    _StockFormCard(
                                      formKey: _formKey,
                                      stockNameController: _stockNameController,
                                      stockSymbolController:
                                          _stockSymbolController,
                                      stockPriceController:
                                          _stockPriceController,
                                      isSaving: _isSaving,
                                      isEnabled: isApproved,
                                      onSubmit: isApproved && !_isSaving
                                          ? () => _submitStock(
                                              currentUser.uid,
                                              companyName,
                                            )
                                          : null,
                                    ),
                                    const SizedBox(height: 20),
                                    _CompanyStocksCard(
                                      companyId: currentUser.uid,
                                      dateFormat: _dateFormat,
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
  }

  Future<void> _submitStock(String companyId, String companyName) async {
    FocusScope.of(context).unfocus();

    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() => _isSaving = true);

    try {
      final double stockPrice = double.parse(_stockPriceController.text.trim());
      await FirestoreService.instance.publishCompanyStock(
        companyId: companyId,
        companyName: companyName,
        stockName: _stockNameController.text.trim(),
        stockSymbol: _stockSymbolController.text.trim(),
        stockPrice: stockPrice,
      );

      _stockNameController.clear();
      _stockSymbolController.clear();
      _stockPriceController.clear();

      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          const SnackBar(content: Text('Stock submitted successfully.')),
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
        setState(() => _isSaving = false);
      }
    }
  }
}

class _CompanyHero extends StatelessWidget {
  const _CompanyHero({
    required this.companyName,
    required this.companyData,
    required this.status,
    required this.dateFormat,
  });

  final String companyName;
  final Map<String, dynamic> companyData;
  final String status;
  final DateFormat dateFormat;

  @override
  Widget build(BuildContext context) {
    final (Color color, IconData icon) = switch (status) {
      'approved' => (const Color(0xFF22C55E), Icons.verified_rounded),
      'rejected' => (const Color(0xFFEF4444), Icons.cancel_rounded),
      _ => (const Color(0xFFFACC15), Icons.pending_actions_rounded),
    };

    final Timestamp? createdAt = companyData['created_at'] as Timestamp?;
    final Timestamp? approvedAt = companyData['approved_at'] as Timestamp?;
    final String description = (companyData['description'] as String? ?? '')
        .trim();
    final String email = (companyData['email'] as String? ?? '').trim();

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
            color.withValues(alpha: 0.16),
            const Color(0xFF08121D),
            const Color(0xFF03060C),
          ],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                companyName,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  color: color.withValues(alpha: 0.16),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 18, color: color),
                    const SizedBox(width: 8),
                    Text(
                      status.toUpperCase(),
                      style: TextStyle(
                        color: color,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (email.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              email,
              style: TextStyle(color: Colors.white.withValues(alpha: 0.72)),
            ),
          ],
          if (description.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text(
              description,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.74),
                height: 1.5,
              ),
            ),
          ],
          const SizedBox(height: 16),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              _MetaChip(
                label: createdAt == null
                    ? 'Requested: Awaiting timestamp'
                    : 'Requested: ${dateFormat.format(createdAt.toDate())}',
              ),
              _MetaChip(
                label: approvedAt == null
                    ? 'Approved: Waiting for admin'
                    : 'Approved: ${dateFormat.format(approvedAt.toDate())}',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MetaChip extends StatelessWidget {
  const _MetaChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        color: Colors.white.withValues(alpha: 0.05),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: Colors.white.withValues(alpha: 0.82),
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _StockFormCard extends StatelessWidget {
  const _StockFormCard({
    required this.formKey,
    required this.stockNameController,
    required this.stockSymbolController,
    required this.stockPriceController,
    required this.isSaving,
    required this.isEnabled,
    required this.onSubmit,
  });

  final GlobalKey<FormState> formKey;
  final TextEditingController stockNameController;
  final TextEditingController stockSymbolController;
  final TextEditingController stockPriceController;
  final bool isSaving;
  final bool isEnabled;
  final VoidCallback? onSubmit;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            const Color(0xFF38BDF8).withValues(alpha: 0.14),
            const Color(0xFF08121D),
            const Color(0xFF03060C),
          ],
        ),
      ),
      child: Form(
        key: formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Submit Stock',
              style: TextStyle(
                color: Colors.white,
                fontSize: 22,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              isEnabled
                  ? 'Your company is approved, so stock submission is enabled.'
                  : 'Stock submission is disabled until the admin changes your company status to approved.',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.70),
                height: 1.5,
              ),
            ),
            const SizedBox(height: 20),
            Wrap(
              spacing: 14,
              runSpacing: 14,
              children: [
                _CompanyInputField(
                  controller: stockNameController,
                  label: 'Stock Name',
                  hintText: 'InvestIQ Holdings',
                  enabled: isEnabled && !isSaving,
                  validator: (String? value) {
                    if (!isEnabled) {
                      return null;
                    }
                    if (value == null || value.trim().isEmpty) {
                      return 'Stock name is required.';
                    }
                    return null;
                  },
                ),
                _CompanyInputField(
                  controller: stockSymbolController,
                  label: 'Stock Symbol',
                  hintText: 'IVIQ',
                  enabled: isEnabled && !isSaving,
                  validator: (String? value) {
                    if (!isEnabled) {
                      return null;
                    }
                    if (value == null || value.trim().isEmpty) {
                      return 'Stock symbol is required.';
                    }
                    return null;
                  },
                ),
                _CompanyInputField(
                  controller: stockPriceController,
                  label: 'Stock Price',
                  hintText: '245.50',
                  enabled: isEnabled && !isSaving,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  validator: (String? value) {
                    if (!isEnabled) {
                      return null;
                    }
                    if (value == null || value.trim().isEmpty) {
                      return 'Stock price is required.';
                    }
                    final double? parsed = double.tryParse(value.trim());
                    if (parsed == null || parsed <= 0) {
                      return 'Enter a valid positive price.';
                    }
                    return null;
                  },
                ),
              ],
            ),
            const SizedBox(height: 20),
            SizedBox(
              height: 54,
              child: FilledButton(
                onPressed: onSubmit,
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF22C55E),
                  foregroundColor: Colors.white,
                ),
                child: isSaving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: Colors.white,
                        ),
                      )
                    : const Text('Submit Stock'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CompanyInputField extends StatelessWidget {
  const _CompanyInputField({
    required this.controller,
    required this.label,
    required this.hintText,
    required this.enabled,
    required this.validator,
    this.keyboardType,
  });

  final TextEditingController controller;
  final String label;
  final String hintText;
  final bool enabled;
  final String? Function(String?) validator;
  final TextInputType? keyboardType;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 280,
      child: TextFormField(
        controller: controller,
        validator: validator,
        keyboardType: keyboardType,
        enabled: enabled,
        style: const TextStyle(color: Colors.white),
        decoration: InputDecoration(
          labelText: label,
          hintText: hintText,
          filled: true,
          fillColor: Colors.white.withValues(alpha: 0.04),
          labelStyle: TextStyle(color: Colors.white.withValues(alpha: 0.66)),
          hintStyle: TextStyle(color: Colors.white.withValues(alpha: 0.30)),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(18),
            borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(18),
            borderSide: const BorderSide(color: Color(0xFF22C55E)),
          ),
          disabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(18),
            borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.06)),
          ),
        ),
      ),
    );
  }
}

class _CompanyStocksCard extends StatelessWidget {
  const _CompanyStocksCard({required this.companyId, required this.dateFormat});

  final String companyId;
  final DateFormat dateFormat;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        color: Colors.white.withValues(alpha: 0.04),
      ),
      child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance
            .collection('stocks')
            .where('companyId', isEqualTo: companyId)
            .snapshots(),
        builder:
            (
              BuildContext context,
              AsyncSnapshot<QuerySnapshot<Map<String, dynamic>>> snapshot,
            ) {
              final List<QueryDocumentSnapshot<Map<String, dynamic>>> stocks =
                  (snapshot.data?.docs ?? const []).toList(growable: false)
                    ..sort((a, b) {
                      final Timestamp? aCreatedAt =
                          a.data()['createdAt'] as Timestamp?;
                      final Timestamp? bCreatedAt =
                          b.data()['createdAt'] as Timestamp?;
                      final DateTime fallback =
                          DateTime.fromMillisecondsSinceEpoch(0);
                      return (bCreatedAt?.toDate() ?? fallback).compareTo(
                        aCreatedAt?.toDate() ?? fallback,
                      );
                    });

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Submitted Stocks',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (snapshot.connectionState == ConnectionState.waiting &&
                      stocks.isEmpty)
                    const Center(child: CircularProgressIndicator())
                  else if (stocks.isEmpty)
                    Text(
                      'No stocks submitted yet.',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.68),
                      ),
                    )
                  else
                    ...stocks.map((
                      QueryDocumentSnapshot<Map<String, dynamic>> stock,
                    ) {
                      final Map<String, dynamic> data = stock.data();
                      final Timestamp? createdAt =
                          data['createdAt'] as Timestamp?;

                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(20),
                            color: Colors.white.withValues(alpha: 0.04),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      (data['stockName'] as String? ?? '')
                                          .trim(),
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 16,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      (data['stockSymbol'] as String? ?? '')
                                          .trim()
                                          .toUpperCase(),
                                      style: TextStyle(
                                        color: Colors.white.withValues(
                                          alpha: 0.68,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    'Rs. ${((data['stockPrice'] as num?) ?? 0).toStringAsFixed(2)}',
                                    style: const TextStyle(
                                      color: Color(0xFF22C55E),
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    createdAt == null
                                        ? 'Awaiting timestamp'
                                        : dateFormat.format(createdAt.toDate()),
                                    style: TextStyle(
                                      color: Colors.white.withValues(
                                        alpha: 0.56,
                                      ),
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                ],
              );
            },
      ),
    );
  }
}
