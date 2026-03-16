import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:investiq/models/company_model.dart';
import 'package:investiq/services/auth_service.dart';
import 'package:investiq/services/firestore_service.dart';

class PendingRequestsScreen extends StatelessWidget {
  PendingRequestsScreen({
    super.key,
    required this.adminId,
  });

  final String adminId;
  final DateFormat _dateFormat = DateFormat('dd MMM yyyy, hh:mm a');

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Pending Company Requests',
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
            color: Colors.white,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Review every company request in real time and either approve it into the `companies` collection or reject it.',
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.68),
            height: 1.5,
          ),
        ),
        const SizedBox(height: 20),
        Expanded(
          child: StreamBuilder<List<CompanyRequestModel>>(
            stream: FirestoreService.instance.watchPendingCompanyRequests(),
            builder: (
              BuildContext context,
              AsyncSnapshot<List<CompanyRequestModel>> snapshot,
            ) {
              final List<CompanyRequestModel> requests =
                  snapshot.data ?? const <CompanyRequestModel>[];

              if (snapshot.connectionState == ConnectionState.waiting &&
                  requests.isEmpty) {
                return const Center(child: CircularProgressIndicator());
              }

              if (snapshot.hasError) {
                return const _RequestStateCard(
                  icon: Icons.error_outline_rounded,
                  title: 'Unable to load requests',
                  message:
                      'Firestore could not return pending company requests.',
                );
              }

              if (requests.isEmpty) {
                return const _RequestStateCard(
                  icon: Icons.mark_email_read_outlined,
                  title: 'No pending requests',
                  message:
                      'All current company registrations have already been reviewed.',
                );
              }

              return ListView.separated(
                physics: const BouncingScrollPhysics(),
                itemCount: requests.length,
                separatorBuilder: (_, __) => const SizedBox(height: 16),
                itemBuilder: (BuildContext context, int index) {
                  return PendingRequestCard(
                    request: requests[index],
                    adminId: adminId,
                    dateFormat: _dateFormat,
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

class PendingRequestCard extends StatefulWidget {
  const PendingRequestCard({
    super.key,
    required this.request,
    required this.adminId,
    required this.dateFormat,
  });

  final CompanyRequestModel request;
  final String adminId;
  final DateFormat dateFormat;

  @override
  State<PendingRequestCard> createState() => _PendingRequestCardState();
}

class _PendingRequestCardState extends State<PendingRequestCard> {
  bool _isUpdating = false;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: 0.08),
            const Color(0xFF08121D),
            const Color(0xFF03060C),
          ],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _CompanyLogo(logoUrl: widget.request.companyLogo),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.request.companyName,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      widget.request.companyEmail,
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
          const SizedBox(height: 18),
          Text(
            widget.request.companyDescription,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.74),
              height: 1.55,
            ),
          ),
          const SizedBox(height: 18),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              _MetaChip(
                icon: Icons.schedule_rounded,
                label: 'Requested ${_formatDate(widget.request.requestedAt)}',
              ),
              _MetaChip(
                icon: Icons.pending_actions_rounded,
                label: widget.request.status.toUpperCase(),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              FilledButton.icon(
                onPressed: _isUpdating ? null : _approve,
                icon: const Icon(Icons.check_circle_outline_rounded),
                label: const Text('Approve'),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF22C55E),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 14,
                  ),
                ),
              ),
              OutlinedButton.icon(
                onPressed: _isUpdating ? null : _reject,
                icon: const Icon(Icons.cancel_outlined),
                label: const Text('Reject'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFFF87171),
                  side: const BorderSide(color: Color(0xFFF87171)),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 14,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _approve() async {
    await _runAction(
      () => FirestoreService.instance.approveCompanyRequest(
        requestId: widget.request.requestId,
        adminId: widget.adminId,
      ),
      successMessage:
          '${widget.request.companyName} was approved and moved to companies.',
    );
  }

  Future<void> _reject() async {
    await _runAction(
      () => FirestoreService.instance.rejectCompanyRequest(
        requestId: widget.request.requestId,
        adminId: widget.adminId,
      ),
      successMessage: '${widget.request.companyName} was rejected.',
    );
  }

  Future<void> _runAction(
    Future<void> Function() action, {
    required String successMessage,
  }) async {
    setState(() => _isUpdating = true);

    try {
      await action();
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

  String _formatDate(DateTime? value) {
    if (value == null) {
      return 'Awaiting server timestamp';
    }

    return widget.dateFormat.format(value);
  }
}

class _CompanyLogo extends StatelessWidget {
  const _CompanyLogo({required this.logoUrl});

  final String logoUrl;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 56,
      height: 56,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        color: Colors.white.withValues(alpha: 0.06),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: logoUrl.isEmpty
            ? const Icon(
                Icons.apartment_rounded,
                color: Color(0xFF38BDF8),
              )
            : Image.network(
                logoUrl,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => const Icon(
                  Icons.broken_image_outlined,
                  color: Color(0xFF38BDF8),
                ),
              ),
      ),
    );
  }
}

class _MetaChip extends StatelessWidget {
  const _MetaChip({
    required this.icon,
    required this.label,
  });

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        color: Colors.white.withValues(alpha: 0.05),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: const Color(0xFF38BDF8)),
          const SizedBox(width: 8),
          Text(
            label,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.80),
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _RequestStateCard extends StatelessWidget {
  const _RequestStateCard({
    required this.icon,
    required this.title,
    required this.message,
  });

  final IconData icon;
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
              Icon(icon, color: const Color(0xFF38BDF8), size: 32),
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
