import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:investiq/firebase_options.dart';
import 'package:investiq/screens/admin_panel_screen.dart';
import 'package:investiq/screens/auth/login_screen.dart';
import 'package:investiq/screens/company_dashboard.dart';
import 'package:investiq/screens/company_signup_screen.dart';
import 'package:investiq/screens/landing_page.dart';
import 'package:investiq/screens/role_selection_screen.dart';
import 'package:investiq/screens/splashscreen.dart';
import 'package:investiq/screens/user_dashboard.dart';
import 'package:investiq/screens/user_signup_screen.dart';
import 'package:investiq/services/app_alert_service.dart';
import 'package:investiq/services/firestore_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  try {
    await Firebase.initializeApp(
      options: kIsWeb ? DefaultFirebaseOptions.currentPlatform : null,
    );
    runApp(const MyApp());
    unawaited(_warmUpAppServices());
  } catch (error, stackTrace) {
    FlutterError.reportError(
      FlutterErrorDetails(exception: error, stack: stackTrace),
    );
    runApp(BootstrapErrorApp(error: error));
  }
}

Future<void> _warmUpAppServices() async {
  try {
    await FirestoreService.instance.initialize();
  } catch (error, stackTrace) {
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: error,
        stack: stackTrace,
        context: ErrorDescription('while warming InvestIQ services'),
      ),
    );
  }
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'InvestIQ',
      navigatorKey: AppAlertService.instance.navigatorKey,
      scaffoldMessengerKey: AppAlertService.instance.scaffoldMessengerKey,
      theme: _buildTheme(),
      initialRoute: '/',
      onGenerateRoute: _onGenerateRoute,
      debugShowCheckedModeBanner: false,
    );
  }

  ThemeData _buildTheme() {
    final ColorScheme colorScheme =
        ColorScheme.fromSeed(
          seedColor: const Color(0xFF22C55E),
          brightness: Brightness.dark,
        ).copyWith(
          primary: const Color(0xFF22C55E),
          secondary: const Color(0xFF38BDF8),
          surface: const Color(0xFF08111F),
        );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: const Color(0xFF03060C),
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: Color(0xFF0F172A),
        contentTextStyle: TextStyle(color: Colors.white),
      ),
    );
  }

  Route<dynamic> _onGenerateRoute(RouteSettings settings) {
    final Widget page = switch (settings.name) {
      '/' => const SplashScreen(),
      '/landing' => const LandingPage(),
      '/role-selection' => const RoleSelectionScreen(),
      '/login' => const LoginScreen(),
      '/user-signup' => const UserSignupScreen(),
      '/company-signup' => const CompanySignupScreen(),
      '/user-dashboard' => const UserDashboard(),
      '/company-dashboard' => const CompanyDashboard(),
      '/admin-dashboard' => AdminPanelScreen(),
      _ => const LandingPage(),
    };

    return PageRouteBuilder<void>(
      settings: settings,
      transitionDuration: const Duration(milliseconds: 340),
      reverseTransitionDuration: const Duration(milliseconds: 240),
      pageBuilder: (_, animation, __) => page,
      transitionsBuilder: (_, animation, __, child) {
        final Animation<double> fade = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
        );
        final Animation<Offset> slide =
            Tween<Offset>(
              begin: const Offset(0, 0.035),
              end: Offset.zero,
            ).animate(
              CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
            );

        return FadeTransition(
          opacity: fade,
          child: SlideTransition(position: slide, child: child),
        );
      },
    );
  }
}

class BootstrapErrorApp extends StatelessWidget {
  const BootstrapErrorApp({super.key, required this.error});

  final Object error;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        backgroundColor: const Color(0xFF02050B),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.08),
                  ),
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
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.error_outline_rounded,
                      color: Color(0xFFF87171),
                      size: 34,
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'InvestIQ failed to start',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'The app hit a startup error instead of rendering a blank screen.',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.72),
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 18),
                    SelectableText(
                      error.toString(),
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.88),
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
