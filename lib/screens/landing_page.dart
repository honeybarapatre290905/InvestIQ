import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';

class LandingPage extends StatefulWidget {
  const LandingPage({super.key});

  @override
  State<LandingPage> createState() => _LandingPageState();
}

class _LandingPageState extends State<LandingPage>
    with TickerProviderStateMixin {
  static const String _logoAsset = 'images/investiq_logo.png';
  static const String _logoHeroTag = 'investiq-logo-hero';

  late final AnimationController _entryController;
  late final AnimationController _ambientController;
  late final Animation<double> _logoOpacity;
  late final Animation<double> _logoScale;
  late final Animation<double> _heroOpacity;
  late final Animation<double> _heroSlide;
  late final Animation<double> _chartProgress;
  late final Animation<double> _ctaOpacity;

  final List<_FeatureItem> _features = const [
    _FeatureItem(
      icon: Icons.travel_explore_rounded,
      title: 'Explore Stocks',
      description:
          'Browse and search companies with detailed stock information.',
      accent: Color(0xFF38BDF8),
    ),
    _FeatureItem(
      icon: Icons.pie_chart_rounded,
      title: 'Portfolio Tracking',
      description:
          'Add stocks to your portfolio and monitor investment performance.',
      accent: Color(0xFF22C55E),
    ),
    _FeatureItem(
      icon: Icons.auto_graph_rounded,
      title: 'Smart Insights',
      description: 'Understand profit, loss, and portfolio value instantly.',
      accent: Color(0xFFFFFFFF),
    ),
  ];

  @override
  void initState() {
    super.initState();
    // Entry timeline handles the staged reveal of the landing sections.
    _entryController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    );
    // Ambient loop keeps the chart highlight and floating icons feeling live.
    _ambientController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 7200),
    );

    _logoOpacity = CurvedAnimation(
      parent: _entryController,
      curve: const Interval(0.0, 0.22, curve: Curves.easeOut),
    );
    _logoScale = Tween<double>(begin: 0.9, end: 1.0).animate(
      CurvedAnimation(
        parent: _entryController,
        curve: const Interval(0.0, 0.28, curve: Curves.easeOutBack),
      ),
    );
    _heroOpacity = CurvedAnimation(
      parent: _entryController,
      curve: const Interval(0.18, 0.58, curve: Curves.easeOut),
    );
    _heroSlide = Tween<double>(begin: 32, end: 0).animate(
      CurvedAnimation(
        parent: _entryController,
        curve: const Interval(0.18, 0.58, curve: Curves.easeOutCubic),
      ),
    );
    _chartProgress = CurvedAnimation(
      parent: _entryController,
      curve: const Interval(0.24, 0.76, curve: Curves.easeInOutCubic),
    );
    _ctaOpacity = CurvedAnimation(
      parent: _entryController,
      curve: const Interval(0.62, 1.0, curve: Curves.easeOut),
    );

    _entryController.forward();
    _ambientController.repeat();
  }

  @override
  void dispose() {
    _entryController.dispose();
    _ambientController.dispose();
    super.dispose();
  }

  void _goToSignup() {
    Navigator.of(context).pushNamed('/role-selection');
  }

  void _goToLogin() {
    Navigator.of(context).pushNamed('/login');
  }

  @override
  Widget build(BuildContext context) {
    final double screenWidth = MediaQuery.sizeOf(context).width;
    final bool isCompact = screenWidth < 380;

    return Scaffold(
      backgroundColor: const Color(0xFF01040A),
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF08111F), Color(0xFF040812), Color(0xFF010203)],
          ),
        ),
        child: SafeArea(
          child: AnimatedBuilder(
            animation: Listenable.merge([_entryController, _ambientController]),
            builder: (context, _) {
              return SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 480),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _buildHeader(isCompact),
                        SizedBox(height: isCompact ? 28 : 36),
                        _buildHeroSection(isCompact),
                        SizedBox(height: isCompact ? 28 : 36),
                        _buildFeaturesSection(),
                        SizedBox(height: isCompact ? 28 : 34),
                        _buildCallToAction(),
                        const SizedBox(height: 28),
                        Text(
                          'InvestIQ – Stock Market Portfolio Tracker',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.48),
                            fontSize: 12,
                            letterSpacing: 0.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(bool isCompact) {
    return Opacity(
      opacity: _logoOpacity.value,
      child: Transform.scale(
        scale: _logoScale.value,
        child: Column(
          children: [
            Hero(
              tag: _logoHeroTag,
              child: _LogoBadge(
                assetPath: _logoAsset,
                size: isCompact ? 88 : 98,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'InvestIQ',
              style: TextStyle(
                color: Colors.white,
                fontSize: isCompact ? 30 : 34,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.6,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Smart Investing. Intelligent Decisions.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.74),
                fontSize: isCompact ? 13 : 14,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeroSection(bool isCompact) {
    return Opacity(
      opacity: _heroOpacity.value,
      child: Transform.translate(
        offset: Offset(0, _heroSlide.value),
        child: Container(
          padding: EdgeInsets.all(isCompact ? 20 : 24),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(30),
            border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Colors.white.withValues(alpha: 0.08),
                const Color(0xFF081321).withValues(alpha: 0.92),
                const Color(0xFF03060C),
              ],
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF22C55E).withValues(alpha: 0.10),
                blurRadius: 26,
                spreadRadius: 1,
              ),
              BoxShadow(
                color: const Color(0xFF38BDF8).withValues(alpha: 0.10),
                blurRadius: 34,
                spreadRadius: 1,
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Hero visual combines the animated chart and floating finance cues.
              SizedBox(
                height: isCompact ? 220 : 250,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: CustomPaint(
                        painter: _GrowthChartPainter(
                          progress: _chartProgress.value,
                          pulse: _ambientController.value,
                        ),
                      ),
                    ),
                    _buildFloatingIcon(
                      top: 16,
                      left: 16,
                      icon: Icons.show_chart_rounded,
                      color: const Color(0xFF22C55E),
                      phase: 0.0,
                    ),
                    _buildFloatingIcon(
                      top: 28,
                      right: 24,
                      icon: Icons.attach_money_rounded,
                      color: const Color(0xFFFFFFFF),
                      phase: 1.4,
                    ),
                    _buildFloatingIcon(
                      bottom: 20,
                      right: 46,
                      icon: Icons.analytics_outlined,
                      color: const Color(0xFF38BDF8),
                      phase: 2.4,
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: Row(
                        children: [
                          _MetricChip(
                            label: 'P&L',
                            value: '+18.42%',
                            accent: const Color(0xFF22C55E),
                          ),
                          const SizedBox(width: 12),
                          _MetricChip(
                            label: 'Insights',
                            value: 'Live',
                            accent: const Color(0xFF38BDF8),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'Track your investments with intelligence',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: isCompact ? 25 : 28,
                  height: 1.15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'InvestIQ helps you explore stocks, manage portfolios, and track '
                'profit or loss with real-time insights.',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.72),
                  fontSize: isCompact ? 14 : 15,
                  height: 1.6,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFeaturesSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Why InvestIQ',
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.86),
            fontSize: 14,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.2,
          ),
        ),
        const SizedBox(height: 16),
        ...List<Widget>.generate(_features.length, (index) {
          final _FeatureItem feature = _features[index];
          final double start = 0.38 + (index * 0.10);
          final double end = 0.70 + (index * 0.08);
          final double progress = CurvedAnimation(
            parent: _entryController,
            curve: Interval(
              start.clamp(0.0, 1.0).toDouble(),
              end.clamp(0.0, 1.0).toDouble(),
              curve: Curves.easeOutCubic,
            ),
          ).value;

          return Padding(
            padding: EdgeInsets.only(
              bottom: index == _features.length - 1 ? 0 : 14,
            ),
            child: Opacity(
              opacity: progress,
              child: Transform.translate(
                offset: Offset(0, (1 - progress) * 26),
                child: _FeatureCard(feature: feature),
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget _buildCallToAction() {
    return Opacity(
      opacity: _ctaOpacity.value,
      child: Transform.translate(
        offset: Offset(0, (1 - _ctaOpacity.value) * 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Start with a clearer view of your market moves.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.9),
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 18),
            _GlowActionButton(
              label: 'Get Started',
              isPrimary: true,
              onTap: _goToSignup,
            ),
            const SizedBox(height: 14),
            _GlowActionButton(
              label: 'Login',
              isPrimary: false,
              onTap: _goToLogin,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFloatingIcon({
    double? top,
    double? left,
    double? right,
    double? bottom,
    required IconData icon,
    required Color color,
    required double phase,
  }) {
    final double wave =
        math.sin((_ambientController.value * math.pi * 2) + phase) * 6;

    return Positioned(
      top: top == null ? null : top + wave,
      left: left == null ? null : left + (wave * 0.45),
      right: right == null ? null : right - (wave * 0.35),
      bottom: bottom == null ? null : bottom - (wave * 0.45),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: const Color(0xFF09111D).withValues(alpha: 0.88),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: color.withValues(alpha: 0.28)),
          boxShadow: [
            BoxShadow(
              color: color.withValues(alpha: 0.20),
              blurRadius: 18,
              spreadRadius: 1,
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Icon(icon, color: color, size: 20),
        ),
      ),
    );
  }
}

class _LogoBadge extends StatelessWidget {
  const _LogoBadge({required this.assetPath, required this.size});

  final String assetPath;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.28),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: 0.14),
            Colors.white.withValues(alpha: 0.03),
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF22C55E).withValues(alpha: 0.16),
            blurRadius: 24,
            spreadRadius: 1,
          ),
          BoxShadow(
            color: const Color(0xFF38BDF8).withValues(alpha: 0.18),
            blurRadius: 28,
            spreadRadius: 1,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(size * 0.28),
        child: Padding(
          padding: EdgeInsets.all(size * 0.18),
          child: Image.asset(assetPath, fit: BoxFit.contain),
        ),
      ),
    );
  }
}

class _MetricChip extends StatelessWidget {
  const _MetricChip({
    required this.label,
    required this.value,
    required this.accent,
  });

  final String label;
  final String value;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          color: const Color(0xFF07111D).withValues(alpha: 0.92),
          border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        ),
        child: Row(
          children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: accent,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: accent.withValues(alpha: 0.45),
                    blurRadius: 12,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.58),
                    fontSize: 11,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _FeatureCard extends StatelessWidget {
  const _FeatureCard({required this.feature});

  final _FeatureItem feature;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withValues(alpha: 0.07)),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            feature.accent.withValues(alpha: 0.14),
            const Color(0xFF07101A).withValues(alpha: 0.96),
            const Color(0xFF03060C),
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: feature.accent.withValues(alpha: 0.10),
            blurRadius: 24,
            spreadRadius: 1,
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              color: Colors.black.withValues(alpha: 0.18),
              border: Border.all(color: feature.accent.withValues(alpha: 0.24)),
            ),
            child: Icon(feature.icon, color: feature.accent, size: 24),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  feature.title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  feature.description,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.68),
                    fontSize: 13.5,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _GlowActionButton extends StatefulWidget {
  const _GlowActionButton({
    required this.label,
    required this.isPrimary,
    required this.onTap,
  });

  final String label;
  final bool isPrimary;
  final VoidCallback onTap;

  @override
  State<_GlowActionButton> createState() => _GlowActionButtonState();
}

class _GlowActionButtonState extends State<_GlowActionButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pressController;
  late final Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _pressController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 120),
      reverseDuration: const Duration(milliseconds: 120),
    );
    _scale = Tween<double>(
      begin: 1.0,
      end: 0.97,
    ).animate(CurvedAnimation(parent: _pressController, curve: Curves.easeOut));
  }

  @override
  void dispose() {
    _pressController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Color accent = widget.isPrimary
        ? const Color(0xFF22C55E)
        : const Color(0xFF38BDF8);

    return AnimatedBuilder(
      animation: _pressController,
      builder: (context, child) {
        return Transform.scale(scale: _scale.value, child: child);
      },
      child: Container(
        height: 58,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: widget.isPrimary
              ? const LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  colors: [Color(0xFF1EBE66), Color(0xFF17A0E7)],
                )
              : LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Colors.white.withValues(alpha: 0.08),
                    const Color(0xFF08121D).withValues(alpha: 0.96),
                  ],
                ),
          border: widget.isPrimary
              ? null
              : Border.all(color: Colors.white.withValues(alpha: 0.10)),
          boxShadow: [
            BoxShadow(
              color: accent.withValues(alpha: widget.isPrimary ? 0.28 : 0.18),
              blurRadius: 26,
              spreadRadius: 1,
            ),
          ],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(22),
            onTap: widget.onTap,
            onTapDown: (_) => _pressController.forward(),
            onTapCancel: () => _pressController.reverse(),
            onTapUp: (_) => _pressController.reverse(),
            child: Center(
              child: Text(
                widget.label,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.3,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GrowthChartPainter extends CustomPainter {
  _GrowthChartPainter({required this.progress, required this.pulse});

  final double progress;
  final double pulse;

  @override
  void paint(Canvas canvas, Size size) {
    final double baseline = size.height * 0.88;
    final Paint gridPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = Colors.white.withValues(alpha: 0.06);

    for (int index = 1; index <= 4; index++) {
      final double y = size.height * (0.18 + (index * 0.15));
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    for (int index = 1; index <= 4; index++) {
      final double x = size.width * (index / 5);
      canvas.drawLine(
        Offset(x, size.height * 0.10),
        Offset(x, baseline),
        gridPaint,
      );
    }

    final double wave = math.sin(pulse * math.pi * 2) * 0.02;
    final List<Offset> points = [
      Offset(size.width * 0.04, size.height * 0.78),
      Offset(size.width * 0.16, size.height * (0.74 - wave)),
      Offset(size.width * 0.28, size.height * (0.68 + (wave * 0.5))),
      Offset(size.width * 0.42, size.height * (0.59 - wave)),
      Offset(size.width * 0.56, size.height * (0.54 + (wave * 0.6))),
      Offset(size.width * 0.72, size.height * (0.34 - wave)),
      Offset(size.width * 0.88, size.height * (0.20 + (wave * 0.4))),
      Offset(size.width * 0.97, size.height * 0.12),
    ];

    final Path chartPath = Path()..moveTo(points.first.dx, points.first.dy);
    for (int index = 1; index < points.length; index++) {
      chartPath.lineTo(points[index].dx, points[index].dy);
    }

    final Path animatedPath = _extractAnimatedPath(chartPath, progress);
    final Offset currentPoint = _pointAlongPath(chartPath, progress);
    final Path areaPath = Path.from(animatedPath)
      ..lineTo(currentPoint.dx, baseline)
      ..lineTo(points.first.dx, baseline)
      ..close();

    final Rect shaderBounds = Rect.fromLTWH(
      0,
      size.height * 0.12,
      size.width,
      size.height,
    );
    final Paint areaPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          const Color(0xFF22C55E).withValues(alpha: 0.28),
          const Color(0xFF38BDF8).withValues(alpha: 0.10),
          Colors.transparent,
        ],
      ).createShader(shaderBounds);

    final Paint glowPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12)
      ..color = const Color(0xFF22C55E).withValues(alpha: 0.24);

    final Paint linePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..shader = const LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: [Color(0xFF22C55E), Color(0xFF38BDF8)],
      ).createShader(shaderBounds);

    canvas.drawPath(areaPath, areaPaint);
    canvas.drawPath(animatedPath, glowPaint);
    canvas.drawPath(animatedPath, linePaint);

    final double pulseGlow = 8 + (math.sin(pulse * math.pi * 2) * 2);
    canvas.drawCircle(
      currentPoint,
      pulseGlow,
      Paint()
        ..color = const Color(0xFF38BDF8).withValues(alpha: 0.18)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14),
    );
    canvas.drawCircle(currentPoint, 5, Paint()..color = Colors.white);
    canvas.drawCircle(
      currentPoint,
      2.5,
      Paint()..color = const Color(0xFF22C55E),
    );
  }

  Path _extractAnimatedPath(Path path, double animationProgress) {
    final Path animatedPath = Path();
    final double clampedProgress = animationProgress.clamp(0.0, 1.0);

    for (final PathMetric metric in path.computeMetrics()) {
      animatedPath.addPath(
        metric.extractPath(0, metric.length * clampedProgress),
        Offset.zero,
      );
    }

    return animatedPath;
  }

  Offset _pointAlongPath(Path path, double animationProgress) {
    final double clampedProgress = animationProgress.clamp(0.0, 1.0);

    for (final PathMetric metric in path.computeMetrics()) {
      final Tangent? tangent = metric.getTangentForOffset(
        metric.length * clampedProgress,
      );
      if (tangent != null) {
        return tangent.position;
      }
    }

    return Offset.zero;
  }

  @override
  bool shouldRepaint(covariant _GrowthChartPainter oldDelegate) {
    return oldDelegate.progress != progress || oldDelegate.pulse != pulse;
  }
}

class _FeatureItem {
  const _FeatureItem({
    required this.icon,
    required this.title,
    required this.description,
    required this.accent,
  });

  final IconData icon;
  final String title;
  final String description;
  final Color accent;
}
