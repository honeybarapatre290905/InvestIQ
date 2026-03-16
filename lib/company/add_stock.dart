import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:investiq/models/company_model.dart';
import 'package:investiq/models/stock_model.dart';
import 'package:investiq/services/auth_service.dart';
import 'package:investiq/services/firestore_service.dart';

class AddStockScreen extends StatefulWidget {
  const AddStockScreen({super.key});

  @override
  State<AddStockScreen> createState() => _AddStockScreenState();
}

class _AddStockScreenState extends State<AddStockScreen> {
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
      _redirectTo('/login');
      return const SizedBox.shrink();
    }

    return StreamBuilder<AppUserModel?>(
      stream: FirestoreService.instance.watchUserByUid(currentUser.uid),
      builder: (BuildContext context, AsyncSnapshot<AppUserModel?> userSnapshot) {
        if (userSnapshot.connectionState == ConnectionState.waiting &&
            !userSnapshot.hasData) {
          return const Scaffold(
            backgroundColor: Color(0xFF02050B),
            body: Center(child: CircularProgressIndicator()),
          );
        }

        final AppUserModel? user = userSnapshot.data;
        if (user == null) {
          return const _CompanyStateCard(
            title: 'Company profile unavailable',
            message:
                'The current account is signed in, but the matching user document is missing in Firestore.',
          );
        }

        if (user.role != AppRole.company) {
          final String routeName = switch (user.role) {
            AppRole.admin => '/admin-dashboard',
            AppRole.user => '/user-dashboard',
            AppRole.company => '/company-dashboard',
          };
          _redirectTo(routeName);
          return const SizedBox.shrink();
        }

        return StreamBuilder<CompanyRequestModel?>(
          stream: FirestoreService.instance.watchCompanyRequest(
            currentUser.uid,
          ),
          builder:
              (
                BuildContext context,
                AsyncSnapshot<CompanyRequestModel?> requestSnapshot,
              ) {
                return StreamBuilder<CompanyModel?>(
                  stream: FirestoreService.instance.watchApprovedCompany(
                    currentUser.uid,
                  ),
                  builder:
                      (
                        BuildContext context,
                        AsyncSnapshot<CompanyModel?> companySnapshot,
                      ) {
                        final CompanyRequestModel? request =
                            requestSnapshot.data;
                        final CompanyModel? company = companySnapshot.data;
                        final String? approvedCompanyId = company?.companyId;
                        final bool canAddStocks = company != null;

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
                              child: SingleChildScrollView(
                                physics: const BouncingScrollPhysics(),
                                padding: const EdgeInsets.all(20),
                                child: Center(
                                  child: ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      maxWidth: 980,
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        _CompanyHero(
                                          companyName:
                                              company?.companyName ??
                                              request?.companyName ??
                                              user.name,
                                          companyEmail:
                                              company?.companyEmail ??
                                              request?.companyEmail ??
                                              user.email,
                                          status: canAddStocks
                                              ? 'approved'
                                              : request?.status ?? 'pending',
                                          approvedAt: company?.approvedAt,
                                        ),
                                        const SizedBox(height: 20),
                                        _ApprovalStatePanel(
                                          request: request,
                                          company: company,
                                          dateFormat: _dateFormat,
                                        ),
                                        const SizedBox(height: 20),
                                        _StockFormCard(
                                          formKey: _formKey,
                                          stockNameController:
                                              _stockNameController,
                                          stockSymbolController:
                                              _stockSymbolController,
                                          stockPriceController:
                                              _stockPriceController,
                                          isSaving: _isSaving,
                                          isEnabled: canAddStocks,
                                          onSubmit:
                                              approvedCompanyId != null &&
                                                  !_isSaving
                                              ? () => _submit(approvedCompanyId)
                                              : null,
                                        ),
                                        const SizedBox(height: 20),
                                        _CompanyStocksCard(
                                          companyId: currentUser.uid,
                                          enabled: canAddStocks,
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
      },
    );
  }

  Future<void> _submit(String companyId) async {
    FocusScope.of(context).unfocus();

    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() => _isSaving = true);

    try {
      await FirestoreService.instance.addStock(
        companyId: companyId,
        stockName: _stockNameController.text.trim(),
        stockSymbol: _stockSymbolController.text.trim(),
        stockPrice: double.parse(_stockPriceController.text.trim()),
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
          const SnackBar(content: Text('Stock added successfully.')),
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

class _CompanyHero extends StatelessWidget {
  const _CompanyHero({
    required this.companyName,
    required this.companyEmail,
    required this.status,
    required this.approvedAt,
  });

  final String companyName;
  final String companyEmail;
  final String status;
  final DateTime? approvedAt;

  @override
  Widget build(BuildContext context) {
    final (Color chipColor, IconData chipIcon) = switch (status) {
      'approved' => (const Color(0xFF22C55E), Icons.verified_rounded),
      'rejected' => (const Color(0xFFEF4444), Icons.cancel_rounded),
      _ => (const Color(0xFFFACC15), Icons.pending_actions_rounded),
    };

    final String statusText = switch (status) {
      'approved' =>
        'Your company is approved. You can now add stocks to the `stocks` collection.',
      'rejected' =>
        'Your request was rejected. Stock publishing is disabled until the admin reviews a new request.',
      _ =>
        'Your request is still pending admin approval. Stock publishing stays disabled until approval.',
    };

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
            chipColor.withValues(alpha: 0.16),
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
                  color: chipColor.withValues(alpha: 0.16),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(chipIcon, size: 18, color: chipColor),
                    const SizedBox(width: 8),
                    Text(
                      status.toUpperCase(),
                      style: TextStyle(
                        color: chipColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            companyEmail,
            style: TextStyle(color: Colors.white.withValues(alpha: 0.70)),
          ),
          const SizedBox(height: 14),
          Text(
            statusText,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.74),
              height: 1.5,
            ),
          ),
          if (approvedAt != null) ...[
            const SizedBox(height: 14),
            Text(
              'Approved on ${DateFormat('dd MMM yyyy, hh:mm a').format(approvedAt!)}',
              style: TextStyle(color: Colors.white.withValues(alpha: 0.62)),
            ),
          ],
        ],
      ),
    );
  }
}

class _ApprovalStatePanel extends StatelessWidget {
  const _ApprovalStatePanel({
    required this.request,
    required this.company,
    required this.dateFormat,
  });

  final CompanyRequestModel? request;
  final CompanyModel? company;
  final DateFormat dateFormat;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        color: Colors.white.withValues(alpha: 0.04),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Approval Status',
            style: TextStyle(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 14),
          _StatusRow(
            label: 'Request ID',
            value: request?.requestId ?? company?.companyId ?? 'Unavailable',
          ),
          const SizedBox(height: 10),
          _StatusRow(
            label: 'Requested At',
            value: _formatDate(request?.requestedAt ?? company?.requestedAt),
          ),
          const SizedBox(height: 10),
          _StatusRow(
            label: 'Approved At',
            value: _formatDate(company?.approvedAt),
          ),
          const SizedBox(height: 10),
          _StatusRow(
            label: 'Approved By',
            value: company?.approvedBy.isNotEmpty == true
                ? company!.approvedBy
                : 'Awaiting admin action',
          ),
        ],
      ),
    );
  }

  String _formatDate(DateTime? value) {
    if (value == null) {
      return 'Awaiting server timestamp';
    }

    return dateFormat.format(value);
  }
}

class _StatusRow extends StatelessWidget {
  const _StatusRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 110,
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
              'Add Stock',
              style: TextStyle(
                color: Colors.white,
                fontSize: 22,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              isEnabled
                  ? 'Create stock documents with real-time visibility for investors.'
                  : 'The form unlocks automatically after an admin approval creates your company record.',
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
                _CompanyTextField(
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
                _CompanyTextField(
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
                _CompanyTextField(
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
                    : const Text('Save Stock'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CompanyTextField extends StatelessWidget {
  const _CompanyTextField({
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
  const _CompanyStocksCard({
    required this.companyId,
    required this.enabled,
    required this.dateFormat,
  });

  final String companyId;
  final bool enabled;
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Published Stocks',
            style: TextStyle(
              color: Colors.white,
              fontSize: 22,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 16),
          if (!enabled)
            Text(
              'This list appears after approval and after the first stock is created.',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.68),
                height: 1.5,
              ),
            )
          else
            StreamBuilder<List<StockModel>>(
              stream: FirestoreService.instance.watchStocksByCompany(companyId),
              builder:
                  (
                    BuildContext context,
                    AsyncSnapshot<List<StockModel>> snapshot,
                  ) {
                    final List<StockModel> stocks =
                        snapshot.data ?? const <StockModel>[];

                    if (snapshot.connectionState == ConnectionState.waiting &&
                        stocks.isEmpty) {
                      return const Center(child: CircularProgressIndicator());
                    }

                    if (snapshot.hasError) {
                      return Text(
                        'Unable to load company stocks.',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.70),
                        ),
                      );
                    }

                    if (stocks.isEmpty) {
                      return Text(
                        'No stocks added yet.',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.70),
                        ),
                      );
                    }

                    return Column(
                      children: stocks
                          .map(
                            (StockModel stock) => Padding(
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
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            stock.stockName,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 16,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          const SizedBox(height: 6),
                                          Text(
                                            stock.stockSymbol,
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
                                      crossAxisAlignment:
                                          CrossAxisAlignment.end,
                                      children: [
                                        Text(
                                          'Rs. ${stock.stockPrice.toStringAsFixed(2)}',
                                          style: const TextStyle(
                                            color: Color(0xFF22C55E),
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          _formatDate(stock.createdAt),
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
                            ),
                          )
                          .toList(growable: false),
                    );
                  },
            ),
        ],
      ),
    );
  }

  String _formatDate(DateTime? value) {
    if (value == null) {
      return 'Awaiting timestamp';
    }

    return dateFormat.format(value);
  }
}

class _CompanyStateCard extends StatelessWidget {
  const _CompanyStateCard({required this.title, required this.message});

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
                  Icons.corporate_fare_outlined,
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
