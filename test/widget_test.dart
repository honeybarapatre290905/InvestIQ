import 'package:flutter_test/flutter_test.dart';
import 'package:investiq/main.dart';
import 'package:investiq/screens/splashscreen.dart';

void main() {
  testWidgets('MyApp boots into the InvestIQ splash screen', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MyApp());

    expect(find.byType(SplashScreen), findsOneWidget);
    expect(find.text('InvestIQ'), findsOneWidget);
    expect(find.text('STOCK MARKET APP'), findsOneWidget);
  });
}
