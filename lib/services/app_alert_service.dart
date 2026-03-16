import 'package:flutter/material.dart';

class AppAlertService {
  AppAlertService._();

  static final AppAlertService instance = AppAlertService._();

  final GlobalKey<ScaffoldMessengerState> scaffoldMessengerKey =
      GlobalKey<ScaffoldMessengerState>();
  final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
  bool _isDialogVisible = false;

  void showSnackBar(String message) {
    final NavigatorState? navigatorState = navigatorKey.currentState;
    final BuildContext? context =
        navigatorState?.overlay?.context ??
        navigatorKey.currentContext ??
        scaffoldMessengerKey.currentContext;
    if (context == null || _isDialogVisible) {
      return;
    }

    _isDialogVisible = true;
    showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text('Stock Price Alert'),
          content: Text(message),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('OK'),
            ),
          ],
        );
      },
    ).whenComplete(() {
      _isDialogVisible = false;
    });
  }
}
