import 'package:flutter/material.dart';

class RoleSelectionScreen extends StatefulWidget {
  const RoleSelectionScreen({super.key});

  @override
  State<RoleSelectionScreen> createState() => _RoleSelectionScreenState();
}

class _RoleSelectionScreenState extends State<RoleSelectionScreen>
    with SingleTickerProviderStateMixin {
  static const String _logoAsset = 'images/investiq_logo.png';
  static const String _logoHeroTag = 'investiq-logo-hero';

  late final AnimationController _animationController;
  late final Animation<double> _fadeAnimation;
  late final Animation<Offset> _slideAnimation;

  int? _selectedIndex;

  final List<_AccountRoleOption> _options = const <_AccountRoleOption>[
    _AccountRoleOption(
      title: 'Sign Up as Investor',
      description: 'Track investments and manage stock portfolios.',
      icon: Icons.person_rounded,
      accent: Color(0xFF22C55E),
      routeName: '/user-signup',
      badge: 'Investor',
    ),
    _AccountRoleOption(
      title: 'Register as Company',
      description: 'List your company stocks on the platform.',
      icon: Icons.apartment_rounded,
      accent: Color(0xFF38BDF8),
      routeName: '/company-signup',
      badge: 'Company',
    ),
  ];

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
    _fadeAnimation = CurvedAnimation(
      parent: _animationController,
      curve: Curves.easeOutCubic,
    );
    _slideAnimation =
        Tween<Offset>(begin: const Offset(0, 0.04), end: Offset.zero).animate(
          CurvedAnimation(
            parent: _animationController,
            curve: Curves.easeOutCubic,
          ),
        );

    _animationController.forward();
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  Future<void> _selectRole(int index) async {
    if (_selectedIndex != null) {
      return;
    }

    setState(() => _selectedIndex = index);
    await Future<void>.delayed(const Duration(milliseconds: 140));

    if (!mounted) {
      return;
    }

    await Navigator.of(context).pushNamed(_options[index].routeName);

    if (mounted) {
      setState(() => _selectedIndex = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool isCompact = MediaQuery.sizeOf(context).width < 380;

    return Scaffold(
      backgroundColor: const Color(0xFF02060D),
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF0A1525), Color(0xFF040812), Color(0xFF010203)],
          ),
        ),
        child: SafeArea(
          child: Stack(
            children: [
              Positioned(
                top: 0,
                left: 0,
                child: IconButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(Icons.arrow_back_ios_new_rounded),
                  color: Colors.white,
                ),
              ),
              FadeTransition(
                opacity: _fadeAnimation,
                child: SlideTransition(
                  position: _slideAnimation,
                  child: LayoutBuilder(
                    builder: (BuildContext context, BoxConstraints constraints) {
                      return SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(20, 64, 20, 24),
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight: constraints.maxHeight - 88,
                          ),
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 520),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Hero(
                                    tag: _logoHeroTag,
                                    child: Container(
                                      width: isCompact ? 78 : 88,
                                      height: isCompact ? 78 : 88,
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(26),
                                        border: Border.all(
                                          color: Colors.white.withValues(
                                            alpha: 0.10,
                                          ),
                                        ),
                                        gradient: LinearGradient(
                                          begin: Alignment.topLeft,
                                          end: Alignment.bottomRight,
                                          colors: [
                                            Colors.white.withValues(
                                              alpha: 0.15,
                                            ),
                                            Colors.white.withValues(
                                              alpha: 0.04,
                                            ),
                                          ],
                                        ),
                                        boxShadow: [
                                          BoxShadow(
                                            color: const Color(
                                              0xFF22C55E,
                                            ).withValues(alpha: 0.18),
                                            blurRadius: 24,
                                          ),
                                          BoxShadow(
                                            color: const Color(
                                              0xFF38BDF8,
                                            ).withValues(alpha: 0.16),
                                            blurRadius: 28,
                                          ),
                                        ],
                                      ),
                                      child: Padding(
                                        padding: const EdgeInsets.all(16),
                                        child: Image.asset(
                                          _logoAsset,
                                          fit: BoxFit.contain,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 28),
                                  Text(
                                    'Choose Account Type',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: isCompact ? 30 : 34,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    'Select the onboarding path that matches how you will use InvestIQ.',
                                    style: TextStyle(
                                      color: Colors.white.withValues(
                                        alpha: 0.70,
                                      ),
                                      fontSize: 14,
                                      height: 1.5,
                                    ),
                                  ),
                                  const SizedBox(height: 30),
                                  ...List<Widget>.generate(_options.length, (
                                    int index,
                                  ) {
                                    final _AccountRoleOption option =
                                        _options[index];
                                    final bool isSelected =
                                        _selectedIndex == index;

                                    return Padding(
                                      padding: EdgeInsets.only(
                                        bottom: index == _options.length - 1
                                            ? 0
                                            : 18,
                                      ),
                                      child: _RoleOptionCard(
                                        option: option,
                                        isSelected: isSelected,
                                        onTap: () => _selectRole(index),
                                      ),
                                    );
                                  }),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RoleOptionCard extends StatelessWidget {
  const _RoleOptionCard({
    required this.option,
    required this.isSelected,
    required this.onTap,
  });

  final _AccountRoleOption option;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        border: Border.all(
          color: isSelected
              ? option.accent.withValues(alpha: 0.60)
              : Colors.white.withValues(alpha: 0.08),
        ),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            option.accent.withValues(alpha: isSelected ? 0.20 : 0.08),
            const Color(0xFF08121D),
            const Color(0xFF03060C),
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: option.accent.withValues(alpha: isSelected ? 0.24 : 0.10),
            blurRadius: isSelected ? 28 : 18,
            spreadRadius: 1,
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(28),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Row(
              children: [
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    color: option.accent.withValues(alpha: 0.14),
                    border: Border.all(
                      color: option.accent.withValues(alpha: 0.24),
                    ),
                  ),
                  child: Icon(option.icon, color: option.accent, size: 30),
                ),
                const SizedBox(width: 18),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          color: option.accent.withValues(alpha: 0.14),
                        ),
                        child: Text(
                          option.badge,
                          style: TextStyle(
                            color: option.accent,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        option.title,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        option.description,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.68),
                          fontSize: 14,
                          height: 1.45,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Icon(
                  Icons.arrow_forward_rounded,
                  color: Colors.white.withValues(alpha: 0.88),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AccountRoleOption {
  const _AccountRoleOption({
    required this.title,
    required this.description,
    required this.icon,
    required this.accent,
    required this.routeName,
    required this.badge,
  });

  final String title;
  final String description;
  final IconData icon;
  final Color accent;
  final String routeName;
  final String badge;
}
