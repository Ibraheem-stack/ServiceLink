
import 'package:flutter_test/flutter_test.dart';
import 'package:servicelink/main.dart';

void main() {
  testWidgets('ServiceLink splash screen loads',
      (WidgetTester tester) async {
    await tester.pumpWidget(const ServiceLinkApp());

    expect(find.text('ServiceLink'), findsOneWidget);
    expect(find.text('LOGIN AS CUSTOMER'), findsOneWidget);
    expect(find.text('LOGIN AS PROVIDER'), findsOneWidget);
  });
}
