import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:investiq/models/company_model.dart';
import 'package:investiq/services/firestore_service.dart';

class ApprovalHistoryScreen extends StatelessWidget {
  ApprovalHistoryScreen({super.key});

  final DateFormat _dateFormat = DateFormat('dd MMM yyyy, hh:mm a');

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Admin Approval History',
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
            color: Colors.white,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Audit trail for every approved company, including when the request arrived and which admin approved it.',
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.68),
            height: 1.5,
          ),
        ),
        const SizedBox(height: 20),
        Expanded(
          child: StreamBuilder<List<CompanyModel>>(
            stream: FirestoreService.instance.watchApprovedCompanies(),
            builder: (
              BuildContext context,
              AsyncSnapshot<List<CompanyModel>> snapshot,
            ) {
              final List<CompanyModel> companies =
                  snapshot.data ?? const <CompanyModel>[];

              if (snapshot.connectionState == ConnectionState.waiting &&
                  companies.isEmpty) {
                return const Center(child: CircularProgressIndicator());
              }

              if (snapshot.hasError) {
                return const _HistoryStateCard(
                  title: 'Unable to load approval history',
                  message:
                      'Firestore could not return the approved companies list.',
                );
              }

              if (companies.isEmpty) {
                return const _HistoryStateCard(
                  title: 'No approved companies yet',
                  message:
                      'Approve a pending company request to start building history.',
                );
              }

              return LayoutBuilder(
                builder: (BuildContext context, BoxConstraints constraints) {
                  if (constraints.maxWidth < 760) {
                    return ListView.separated(
                      physics: const BouncingScrollPhysics(),
                      itemCount: companies.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 14),
                      itemBuilder: (BuildContext context, int index) {
                        final CompanyModel company = companies[index];
                        return _HistoryCard(
                          company: company,
                          dateFormat: _dateFormat,
                        );
                      },
                    );
                  }

                  return SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Theme(
                        data: Theme.of(context).copyWith(
                          dividerColor: Colors.white.withValues(alpha: 0.08),
                        ),
                        child: DataTable(
                          columnSpacing: 28,
                          headingTextStyle: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                          ),
                          dataTextStyle: TextStyle(
                            color: Colors.white.withValues(alpha: 0.82),
                          ),
                          columns: const [
                            DataColumn(label: Text('Company Name')),
                            DataColumn(label: Text('Company Email')),
                            DataColumn(label: Text('Requested At')),
                            DataColumn(label: Text('Approved At')),
                            DataColumn(label: Text('Approved By')),
                          ],
                          rows: companies
                              .map(
                                (CompanyModel company) => DataRow(
                                  cells: [
                                    DataCell(Text(company.companyName)),
                                    DataCell(Text(company.companyEmail)),
                                    DataCell(
                                      Text(_formatDate(company.requestedAt)),
                                    ),
                                    DataCell(
                                      Text(_formatDate(company.approvedAt)),
                                    ),
                                    DataCell(Text(company.approvedBy)),
                                  ],
                                ),
                              )
                              .toList(growable: false),
                        ),
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  String _formatDate(DateTime? value) {
    if (value == null) {
      return 'Awaiting server timestamp';
    }

    return _dateFormat.format(value);
  }
}

class _HistoryCard extends StatelessWidget {
  const _HistoryCard({
    required this.company,
    required this.dateFormat,
  });

  final CompanyModel company;
  final DateFormat dateFormat;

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
            company.companyName,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            company.companyEmail,
            style: TextStyle(color: Colors.white.withValues(alpha: 0.72)),
          ),
          const SizedBox(height: 16),
          _HistoryRow(
            label: 'Requested At',
            value: _formatDate(company.requestedAt),
          ),
          const SizedBox(height: 10),
          _HistoryRow(
            label: 'Approved At',
            value: _formatDate(company.approvedAt),
          ),
          const SizedBox(height: 10),
          _HistoryRow(label: 'Approved By', value: company.approvedBy),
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

class _HistoryRow extends StatelessWidget {
  const _HistoryRow({
    required this.label,
    required this.value,
  });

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
          child: Text(
            value,
            style: const TextStyle(color: Colors.white),
          ),
        ),
      ],
    );
  }
}

class _HistoryStateCard extends StatelessWidget {
  const _HistoryStateCard({
    required this.title,
    required this.message,
  });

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
                Icons.history_toggle_off_rounded,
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
