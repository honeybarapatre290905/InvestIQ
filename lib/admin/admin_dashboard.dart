import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:investiq/admin/approval_history.dart';
import 'package:investiq/admin/pending_requests.dart';
import 'package:investiq/models/company_model.dart';
import 'package:investiq/services/auth_service.dart';
import 'package:investiq/services/firestore_service.dart';

class AdminDashboard extends StatefulWidget {
  const AdminDashboard({super.key});

  @override
  State<AdminDashboard> createState() => _AdminDashboardState();
}

enum _AdminSection { pending, approved, history }

class _AdminDashboardState extends State<AdminDashboard> {
  _AdminSection _selectedSection = _AdminSection.pending;

  @override
  Widget build(BuildContext context) {
    final User? currentUser = FirebaseAuth.instance.currentUser;

    if (currentUser == null) {
      _redirectTo('/login');
      return const SizedBox.shrink();
    }

    return StreamBuilder<AppUserModel?>(
      stream: FirestoreService.instance.watchUserByUid(currentUser.uid),
      builder: (BuildContext context, AsyncSnapshot<AppUserModel?> snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const Scaffold(
            backgroundColor: Color(0xFF02050B),
            body: Center(child: CircularProgressIndicator()),
          );
        }

        final AppUserModel? user = snapshot.data;
        if (user == null) {
          return const _AdminStateScaffold(
            title: 'Admin profile unavailable',
            message:
                'The current session exists, but the admin user document is missing in Firestore.',
          );
        }

        if (user.role != AppRole.admin) {
          final String routeName = switch (user.role) {
            AppRole.company => '/company-dashboard',
            AppRole.user => '/user-dashboard',
            AppRole.admin => '/admin-dashboard',
          };
          _redirectTo(routeName);
          return const SizedBox.shrink();
        }

        return LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final bool isWide = constraints.maxWidth >= 960;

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
                title: const Text('InvestIQ Admin Dashboard'),
              ),
              drawer: isWide
                  ? null
                  : Drawer(
                      backgroundColor: const Color(0xFF050B16),
                      child: SafeArea(
                        child: _AdminNavigation(
                          selectedSection: _selectedSection,
                          onSectionSelected: _selectSection,
                          onLogout: _logout,
                        ),
                      ),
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
                  child: Row(
                    children: [
                      if (isWide)
                        SizedBox(
                          width: 280,
                          child: _AdminNavigation(
                            selectedSection: _selectedSection,
                            onSectionSelected: _selectSection,
                            onLogout: _logout,
                          ),
                        ),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _AdminHero(selectedSection: _selectedSection),
                              const SizedBox(height: 20),
                              Expanded(
                                child: AnimatedSwitcher(
                                  duration: const Duration(milliseconds: 220),
                                  child: KeyedSubtree(
                                    key: ValueKey<_AdminSection>(
                                      _selectedSection,
                                    ),
                                    child: _buildSection(user.uid),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildSection(String adminId) {
    return switch (_selectedSection) {
      _AdminSection.pending => PendingRequestsScreen(adminId: adminId),
      _AdminSection.approved => const _ApprovedCompaniesSection(),
      _AdminSection.history => ApprovalHistoryScreen(),
    };
  }

  void _selectSection(_AdminSection section) {
    setState(() => _selectedSection = section);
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

class _AdminNavigation extends StatelessWidget {
  const _AdminNavigation({
    required this.selectedSection,
    required this.onSectionSelected,
    required this.onLogout,
  });

  final _AdminSection selectedSection;
  final ValueChanged<_AdminSection> onSectionSelected;
  final Future<void> Function() onLogout;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Color(0xFF050B16),
        border: Border(right: BorderSide(color: Color(0x1FFFFFFF))),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                color: Colors.white.withValues(alpha: 0.05),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Admin Menu',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Pending requests, approved companies, approval history, and sign-out controls.',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.66),
                      height: 1.45,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            _NavItem(
              label: 'Pending Requests',
              icon: Icons.pending_actions_rounded,
              selected: selectedSection == _AdminSection.pending,
              onTap: () => onSectionSelected(_AdminSection.pending),
            ),
            _NavItem(
              label: 'Approved Companies',
              icon: Icons.domain_verification_outlined,
              selected: selectedSection == _AdminSection.approved,
              onTap: () => onSectionSelected(_AdminSection.approved),
            ),
            _NavItem(
              label: 'Approval History',
              icon: Icons.history_rounded,
              selected: selectedSection == _AdminSection.history,
              onTap: () => onSectionSelected(_AdminSection.history),
            ),
            const Spacer(),
            FilledButton.icon(
              onPressed: onLogout,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                backgroundColor: const Color(0xFFEF4444),
                foregroundColor: Colors.white,
              ),
              icon: const Icon(Icons.logout_rounded),
              label: const Text('Logout'),
            ),
          ],
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: selected
            ? const Color(0xFF1E293B)
            : Colors.white.withValues(alpha: 0.02),
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            child: Row(
              children: [
                Icon(
                  icon,
                  color: selected
                      ? const Color(0xFF38BDF8)
                      : Colors.white.withValues(alpha: 0.72),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    ),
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

class _AdminHero extends StatelessWidget {
  const _AdminHero({required this.selectedSection});

  final _AdminSection selectedSection;

  @override
  Widget build(BuildContext context) {
    final String title = switch (selectedSection) {
      _AdminSection.pending => 'Review company onboarding requests',
      _AdminSection.approved => 'Approved companies on the platform',
      _AdminSection.history => 'Approval audit history',
    };

    final String subtitle = switch (selectedSection) {
      _AdminSection.pending =>
        'Approve requests to create company records and unlock stock publishing for that company account.',
      _AdminSection.approved =>
        'Live list of approved companies from Firestore, including email, description, and approval metadata.',
      _AdminSection.history =>
        'Historical record of approvals with requested time, approved time, and approving admin ID.',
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
            title,
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            subtitle,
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

class _ApprovedCompaniesSection extends StatelessWidget {
  const _ApprovedCompaniesSection();

  @override
  Widget build(BuildContext context) {
    final DateFormat dateFormat = DateFormat('dd MMM yyyy, hh:mm a');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Approved Companies',
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
            color: Colors.white,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'These companies have already passed admin review and can publish stocks to the market.',
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.68),
            height: 1.5,
          ),
        ),
        const SizedBox(height: 20),
        Expanded(
          child: StreamBuilder<List<CompanyModel>>(
            stream: FirestoreService.instance.watchApprovedCompanies(),
            builder: (BuildContext context, AsyncSnapshot<List<CompanyModel>> snapshot) {
              final List<CompanyModel> companies =
                  snapshot.data ?? const <CompanyModel>[];

              if (snapshot.connectionState == ConnectionState.waiting &&
                  companies.isEmpty) {
                return const Center(child: CircularProgressIndicator());
              }

              if (snapshot.hasError) {
                return const _AdminStateScaffold(
                  title: 'Unable to load approved companies',
                  message:
                      'Firestore could not return the companies collection.',
                );
              }

              if (companies.isEmpty) {
                return const _AdminStateScaffold(
                  title: 'No approved companies yet',
                  message:
                      'Approve a request from the pending queue to populate this list.',
                );
              }

              return ListView.separated(
                physics: const BouncingScrollPhysics(),
                itemCount: companies.length,
                separatorBuilder: (_, __) => const SizedBox(height: 14),
                itemBuilder: (BuildContext context, int index) {
                  final CompanyModel company = companies[index];

                  return Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.08),
                      ),
                      color: Colors.white.withValues(alpha: 0.04),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _ApprovedCompanyLogo(logoUrl: company.logo),
                            const SizedBox(width: 16),
                            Expanded(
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
                                  const SizedBox(height: 6),
                                  Text(
                                    company.companyEmail,
                                    style: TextStyle(
                                      color: Colors.white.withValues(
                                        alpha: 0.72,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Text(
                          company.companyDescription,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.74),
                            height: 1.5,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Wrap(
                          spacing: 12,
                          runSpacing: 12,
                          children: [
                            _InfoPill(
                              label:
                                  'Approved ${_formatDate(dateFormat, company.approvedAt)}',
                            ),
                            _InfoPill(label: 'Admin ${company.approvedBy}'),
                          ],
                        ),
                      ],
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

  String _formatDate(DateFormat dateFormat, DateTime? value) {
    if (value == null) {
      return 'Awaiting server timestamp';
    }

    return dateFormat.format(value);
  }
}

class _ApprovedCompanyLogo extends StatelessWidget {
  const _ApprovedCompanyLogo({required this.logoUrl});

  final String logoUrl;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 54,
      height: 54,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        color: Colors.white.withValues(alpha: 0.06),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: logoUrl.isEmpty
            ? const Icon(
                Icons.business_center_outlined,
                color: Color(0xFF22C55E),
              )
            : Image.network(
                logoUrl,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => const Icon(
                  Icons.broken_image_outlined,
                  color: Color(0xFF22C55E),
                ),
              ),
      ),
    );
  }
}

class _InfoPill extends StatelessWidget {
  const _InfoPill({required this.label});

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

class _AdminStateScaffold extends StatelessWidget {
  const _AdminStateScaffold({required this.title, required this.message});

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
                Icons.analytics_outlined,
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
