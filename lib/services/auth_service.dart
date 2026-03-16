import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:investiq/services/firestore_service.dart';

class AuthServiceException implements Exception {
  const AuthServiceException(this.message);

  final String message;

  @override
  String toString() => message;
}

class AuthSession {
  const AuthSession({required this.user});

  final AppUserModel user;
}

class AuthService {
  AuthService._();

  static final AuthService instance = AuthService._();

  final FirestoreService _firestoreService = FirestoreService.instance;

  FirebaseAuth get _auth => FirebaseAuth.instance;

  Future<AuthSession> signIn({
    required String email,
    required String password,
  }) async {
    final String normalizedEmail = email.trim().toLowerCase();

    if (normalizedEmail == FirestoreService.adminEmail) {
      await _firestoreService.ensureDefaultAdminAccount();
    }

    final UserCredential credential = await _auth.signInWithEmailAndPassword(
      email: normalizedEmail,
      password: password,
    );
    final User? user = credential.user;

    if (user == null) {
      throw const AuthServiceException(
        'Unable to determine the current account.',
      );
    }

    if ((user.email ?? '').trim().toLowerCase() ==
        FirestoreService.adminEmail) {
      await _firestoreService.syncAdminAccount(user);
    }

    final AppUserModel profile;
    try {
      profile = await _requireUserProfile(user.uid);
    } on AuthServiceException {
      await _auth.signOut();
      rethrow;
    }

    if (profile.role == AppRole.user) {
      try {
        await _firestoreService.logUserActivity(
          userId: profile.uid,
          userEmail: profile.email,
          activityType: 'login',
        );
      } catch (error) {
        debugPrint('InvestIQ user login reporting failed: $error');
      }
    }

    return AuthSession(user: profile);
  }

  Future<AuthSession> signUpUser({
    required String name,
    required String email,
    required String password,
    required double annualIncome,
    required double walletBalance,
  }) async {
    UserCredential? credential;

    try {
      credential = await _auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );

      final User? user = credential.user;
      if (user == null) {
        throw const AuthServiceException('User signup did not return a user.');
      }

      await user.updateDisplayName(name.trim());
      await _firestoreService.createUserProfile(
        uid: user.uid,
        name: name.trim(),
        email: email.trim(),
        role: AppRole.user,
        annualIncome: annualIncome,
        walletBalance: walletBalance,
      );

      return AuthSession(
        user: AppUserModel(
          uid: user.uid,
          name: name.trim(),
          email: email.trim().toLowerCase(),
          role: AppRole.user,
          annualIncome: annualIncome,
          walletBalance: walletBalance,
          createdAt: null,
        ),
      );
    } on FirebaseException {
      await _rollbackUser(credential?.user);
      rethrow;
    } catch (_) {
      await _rollbackUser(credential?.user);
      rethrow;
    }
  }

  Future<AuthSession> registerCompany({
    required String companyName,
    required String email,
    required String password,
    required String description,
    String companyLogo = '',
  }) async {
    UserCredential? credential;

    try {
      credential = await _auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );

      final User? user = credential.user;
      if (user == null) {
        throw const AuthServiceException(
          'Company registration did not return a user.',
        );
      }

      await user.updateDisplayName(companyName.trim());
      await _firestoreService.createCompanyRegistration(
        uid: user.uid,
        companyName: companyName.trim(),
        companyEmail: email.trim(),
        companyDescription: description.trim(),
        companyLogo: companyLogo.trim(),
      );

      return AuthSession(
        user: AppUserModel(
          uid: user.uid,
          name: companyName.trim(),
          email: email.trim().toLowerCase(),
          role: AppRole.company,
          annualIncome: 0,
          walletBalance: 0,
          createdAt: null,
        ),
      );
    } on FirebaseException {
      await _rollbackUser(credential?.user);
      rethrow;
    } catch (_) {
      await _rollbackUser(credential?.user);
      rethrow;
    }
  }

  Future<AuthSession?> currentSession() async {
    final User? user = _auth.currentUser;
    if (user == null) {
      return null;
    }

    try {
      if ((user.email ?? '').trim().toLowerCase() ==
          FirestoreService.adminEmail) {
        await _firestoreService.syncAdminAccount(user);
      }

      return AuthSession(user: await _requireUserProfile(user.uid));
    } on AuthServiceException {
      await _auth.signOut();
      return null;
    }
  }

  Future<void> signOut() {
    return _auth.signOut();
  }

  ({String routeName, Map<String, Object?>? arguments}) destinationForSession(
    AuthSession session,
  ) {
    return switch (session.user.role) {
      AppRole.user => (routeName: '/user-dashboard', arguments: null),
      AppRole.company => (routeName: '/company-dashboard', arguments: null),
      AppRole.admin => (routeName: '/admin-dashboard', arguments: null),
    };
  }

  Future<AppUserModel> _requireUserProfile(String uid) async {
    final AppUserModel? profile = await _firestoreService.getUserByUid(uid);

    if (profile == null) {
      throw const AuthServiceException(
        'Account profile was not found in Firestore.',
      );
    }

    return profile;
  }

  Future<void> _rollbackUser(User? user) async {
    if (user == null) {
      return;
    }

    try {
      await user.delete();
    } catch (_) {
      await _auth.signOut();
    }
  }
}

String readableAuthError(Object error) {
  if (error is AuthServiceException) {
    return error.message;
  }

  if (error is FirestoreServiceException) {
    return error.message;
  }

  if (error is FirebaseAuthException) {
    final String code = error.code.trim().toLowerCase();
    final String message = (error.message ?? '').trim().toLowerCase();

    if (code == 'configuration-not-found' ||
        code == 'operation-not-allowed' ||
        message.contains('configuration_not_found')) {
      return 'Enable Email/Password in Firebase Authentication before using InvestIQ login.';
    }

    return switch (error.code) {
      'email-already-in-use' => 'That email address is already registered.',
      'invalid-email' => 'Enter a valid email address.',
      'weak-password' =>
        'Choose a stronger password with at least 6 characters.',
      'wrong-password' ||
      'invalid-credential' => 'Email or password is incorrect.',
      'user-not-found' => 'No account was found for that email.',
      'network-request-failed' =>
        'Network error. Please check your connection.',
      _ => error.message ?? 'Authentication failed. Please try again.',
    };
  }

  if (error is FirebaseException) {
    return switch (error.code) {
      'permission-denied' =>
        'Firestore rules blocked this request. Verify your Firebase setup.',
      'unavailable' || 'deadline-exceeded' =>
        'Firebase is currently unavailable. Please try again.',
      _ => error.message ?? 'A Firebase error occurred.',
    };
  }

  debugPrint('InvestIQ auth error: $error');
  return 'Something went wrong. Please try again.';
}
