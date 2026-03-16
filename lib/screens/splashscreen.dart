import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:investiq/services/auth_service.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with TickerProviderStateMixin {
  static const Duration _timelineDuration = Duration(milliseconds: 2700);
  static const String _logoAsset = 'images/investiq_logo.png';
  static const String _logoHeroTag = 'investiq-logo-hero';

  late final AnimationController _timelineController;
  late final AnimationController _particleController;
  late final Animation<double> _backgroundOpacity;
  late final Animation<double> _logoScale;
  late final Animation<double> _logoOpacity;
  late final Animation<double> _growthLineProgress;
  late final Animation<double> _glowScale;
  late final Animation<double> _glowOpacity;
  late final Animation<double> _textOpacity;
  late final Animation<double> _textSlideOffset;

  @override
  void initState() {
    super.initState();
    _timelineController = AnimationController(
      vsync: this,
      duration: _timelineDuration,
    );
    _particleController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 7000),
    );

    _backgroundOpacity = CurvedAnimation(
      parent: _timelineController,
      curve: const Interval(0.0, 0.11, curve: Curves.easeOut),
    );

    final CurvedAnimation logoCurve = CurvedAnimation(
      parent: _timelineController,
      curve: const Interval(0.08, 0.37, curve: Curves.easeOutCubic),
    );
    _logoScale = Tween<double>(begin: 0.6, end: 1.0).animate(logoCurve);
    _logoOpacity = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _timelineController,
        curve: const Interval(0.08, 0.28, curve: Curves.easeOut),
      ),
    );

    _growthLineProgress = CurvedAnimation(
      parent: _timelineController,
      curve: const Interval(0.37, 0.67, curve: Curves.easeInOutCubic),
    );

    final CurvedAnimation glowCurve = CurvedAnimation(
      parent: _timelineController,
      curve: const Interval(0.63, 0.81, curve: Curves.easeOutCubic),
    );
    _glowScale = Tween<double>(begin: 0.92, end: 1.14).animate(glowCurve);
    _glowOpacity = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(
          begin: 0.0,
          end: 0.42,
        ).chain(CurveTween(curve: Curves.easeOut)),
        weight: 50,
      ),
      TweenSequenceItem(
        tween: Tween<double>(
          begin: 0.42,
          end: 0.0,
        ).chain(CurveTween(curve: Curves.easeIn)),
        weight: 50,
      ),
    ]).animate(glowCurve);

    _textOpacity = CurvedAnimation(
      parent: _timelineController,
      curve: const Interval(0.73, 0.89, curve: Curves.easeOut),
    );
    _textSlideOffset = Tween<double>(begin: 20, end: 0).animate(
      CurvedAnimation(
        parent: _timelineController,
        curve: const Interval(0.73, 0.89, curve: Curves.easeOutCubic),
      ),
    );

    _startSequence();
  }

  Future<void> _startSequence() async {
    _particleController.repeat();
    await _timelineController.forward();
    if (!mounted) {
      return;
    }
    await _navigateFromAuthState();
  }

  Future<void> _navigateFromAuthState() async {
    String routeName = '/landing';
    Object? arguments;

    try {
      final session = await AuthService.instance.currentSession().timeout(
        const Duration(seconds: 6),
      );
      if (session != null) {
        final destination = AuthService.instance.destinationForSession(session);
        routeName = destination.routeName;
        arguments = destination.arguments;
      }
    } on TimeoutException {
      routeName = '/landing';
    } catch (_) {
      routeName = '/landing';
    }

    if (!mounted) {
      return;
    }

    await Navigator.of(
      context,
    ).pushReplacementNamed(routeName, arguments: arguments);
  }

  @override
  void dispose() {
    _timelineController.dispose();
    _particleController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AnimatedBuilder(
        animation: Listenable.merge([_timelineController, _particleController]),
        builder: (context, _) {
          return DecoratedBox(
            decoration: BoxDecoration(
              color: Colors.black,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  const Color(
                    0xFF08182A,
                  ).withValues(alpha: _backgroundOpacity.value),
                  const Color(
                    0xFF03070E,
                  ).withValues(alpha: _backgroundOpacity.value),
                  const Color(
                    0xFF000000,
                  ).withValues(alpha: _backgroundOpacity.value),
                ],
              ),
            ),
            child: SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final double shortestSide = math.min(
                    constraints.maxWidth,
                    constraints.maxHeight,
                  );
                  final double logoSize = (shortestSide * 0.34).clamp(
                    180.0,
                    220.0,
                  );
                  final double chartWidth = logoSize * 1.34;
                  final double chartHeight = logoSize * 0.62;
                  final double glowSize = logoSize * 1.42;

                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      IgnorePointer(
                        child: CustomPaint(
                          painter: _StockDataParticlePainter(
                            progress: _particleController.value,
                            color: const Color(0xFF2DD4BF),
                          ),
                        ),
                      ),
                      Align(
                        alignment: Alignment.center,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 28),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox(
                                width: chartWidth,
                                height: logoSize * 1.08,
                                child: Stack(
                                  alignment: Alignment.center,
                                  clipBehavior: Clip.none,
                                  children: [
                                    Transform.scale(
                                      scale: _glowScale.value,
                                      child: Opacity(
                                        opacity: _glowOpacity.value,
                                        child: Container(
                                          width: glowSize,
                                          height: glowSize,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            gradient: RadialGradient(
                                              colors: [
                                                const Color(
                                                  0xFF16A34A,
                                                ).withValues(alpha: 0.30),
                                                const Color(
                                                  0xFF2563EB,
                                                ).withValues(alpha: 0.18),
                                                Colors.transparent,
                                              ],
                                              stops: const [0.0, 0.48, 1.0],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    Positioned(
                                      top: logoSize * 0.23,
                                      child: CustomPaint(
                                        size: Size(chartWidth, chartHeight),
                                        painter: _GrowthLinePainter(
                                          progress: _growthLineProgress.value,
                                        ),
                                      ),
                                    ),
                                    Opacity(
                                      opacity: _logoOpacity.value,
                                      child: Transform.scale(
                                        scale: _logoScale.value,
                                        child: Hero(
                                          tag: _logoHeroTag,
                                          child: _LogoOrb(size: logoSize),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 30),
                              Opacity(
                                opacity: _textOpacity.value,
                                child: Transform.translate(
                                  offset: Offset(0, _textSlideOffset.value),
                                  child: Column(
                                    children: [
                                      const Text(
                                        'InvestIQ',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 34,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: 1.2,
                                        ),
                                      ),
                                      const SizedBox(height: 10),
                                      Text(
                                        'STOCK MARKET APP',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          color: const Color(
                                            0xFF94A3B8,
                                          ).withValues(alpha: 0.95),
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          letterSpacing: 4.5,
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
                    ],
                  );
                },
              ),
            ),
          );
        },
      ),
    );
  }
}

class _LogoOrb extends StatelessWidget {
  const _LogoOrb({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.30),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.10),
          width: 1.2,
        ),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: 0.08),
            Colors.white.withValues(alpha: 0.02),
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF16A34A).withValues(alpha: 0.16),
            blurRadius: 30,
            spreadRadius: 2,
          ),
          BoxShadow(
            color: const Color(0xFF2563EB).withValues(alpha: 0.16),
            blurRadius: 40,
            spreadRadius: 1,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(size * 0.30),
        child: Padding(
          padding: EdgeInsets.all(size * 0.18),
          child: Image.asset(
            _SplashScreenState._logoAsset,
            fit: BoxFit.contain,
            filterQuality: FilterQuality.high,
          ),
        ),
      ),
    );
  }
}

class _GrowthLinePainter extends CustomPainter {
  _GrowthLinePainter({required this.progress});

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0) {
      return;
    }

    final List<Offset> points = [
      Offset(0, size.height * 0.83),
      Offset(size.width * 0.18, size.height * 0.74),
      Offset(size.width * 0.31, size.height * 0.78),
      Offset(size.width * 0.47, size.height * 0.56),
      Offset(size.width * 0.62, size.height * 0.60),
      Offset(size.width * 0.79, size.height * 0.27),
      Offset(size.width, size.height * 0.08),
    ];

    final Path basePath = Path()..moveTo(points.first.dx, points.first.dy);
    for (int index = 1; index < points.length; index++) {
      basePath.lineTo(points[index].dx, points[index].dy);
    }

    final PathMetrics metrics = basePath.computeMetrics();
    final Path animatedPath = Path();
    for (final PathMetric metric in metrics) {
      animatedPath.addPath(
        metric.extractPath(0, metric.length * progress),
        Offset.zero,
      );
    }

    final Paint glowPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10)
      ..color = const Color(0xFF22C55E).withValues(alpha: 0.45);

    final Paint linePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = const Color(0xFF4ADE80);

    canvas.drawPath(animatedPath, glowPaint);
    canvas.drawPath(animatedPath, linePaint);

    final Offset endPoint = _pointAlongPath(basePath, progress);
    canvas.drawCircle(
      endPoint,
      4.5,
      Paint()
        ..color = Colors.white
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
    );
    canvas.drawCircle(endPoint, 2.2, Paint()..color = const Color(0xFFBBF7D0));
  }

  Offset _pointAlongPath(Path path, double progress) {
    for (final PathMetric metric in path.computeMetrics()) {
      final Tangent? tangent = metric.getTangentForOffset(
        metric.length * progress,
      );
      if (tangent != null) {
        return tangent.position;
      }
    }
    return Offset.zero;
  }

  @override
  bool shouldRepaint(covariant _GrowthLinePainter oldDelegate) {
    return oldDelegate.progress != progress;
  }
}

class _StockDataParticlePainter extends CustomPainter {
  _StockDataParticlePainter({required this.progress, required this.color});

  final double progress;
  final Color color;

  static const List<_ParticleSpec> _particles = [
    _ParticleSpec(x: 0.10, offset: 0.02, radius: 2.2, drift: 10, speed: 0.62),
    _ParticleSpec(x: 0.18, offset: 0.21, radius: 1.6, drift: 16, speed: 0.52),
    _ParticleSpec(x: 0.26, offset: 0.42, radius: 2.5, drift: 14, speed: 0.48),
    _ParticleSpec(x: 0.34, offset: 0.63, radius: 1.9, drift: 18, speed: 0.58),
    _ParticleSpec(x: 0.44, offset: 0.11, radius: 2.0, drift: 12, speed: 0.40),
    _ParticleSpec(x: 0.56, offset: 0.34, radius: 2.8, drift: 20, speed: 0.50),
    _ParticleSpec(x: 0.66, offset: 0.73, radius: 1.7, drift: 14, speed: 0.55),
    _ParticleSpec(x: 0.74, offset: 0.53, radius: 2.4, drift: 12, speed: 0.46),
    _ParticleSpec(x: 0.83, offset: 0.86, radius: 2.0, drift: 18, speed: 0.60),
    _ParticleSpec(x: 0.92, offset: 0.27, radius: 1.5, drift: 10, speed: 0.44),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    for (final _ParticleSpec particle in _particles) {
      final double cycle = (progress * particle.speed + particle.offset) % 1.0;
      final double y = size.height * (1.1 - (cycle * 1.15));
      final double x =
          (size.width * particle.x) +
          math.sin((cycle + particle.offset) * math.pi * 2) * particle.drift;
      final double opacity = (1.0 - cycle).clamp(0.0, 1.0) * 0.18;

      final Paint dotPaint = Paint()
        ..color = color.withValues(alpha: opacity)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);

      canvas.drawCircle(Offset(x, y), particle.radius, dotPaint);
    }

    final Paint barPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = const Color(0xFF38BDF8).withValues(alpha: 0.06);

    for (int column = 0; column < 4; column++) {
      final double x = size.width * (0.18 + (column * 0.19));
      final double phase = ((progress + (column * 0.11)) % 1.0);
      final double top = size.height * (0.18 + phase * 0.12);
      final double bottom = size.height * (0.76 - phase * 0.10);
      canvas.drawLine(Offset(x, top), Offset(x, bottom), barPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _StockDataParticlePainter oldDelegate) {
    return oldDelegate.progress != progress || oldDelegate.color != color;
  }
}

class _ParticleSpec {
  const _ParticleSpec({
    required this.x,
    required this.offset,
    required this.radius,
    required this.drift,
    required this.speed,
  });

  final double x;
  final double offset;
  final double radius;
  final double drift;
  final double speed;
}
