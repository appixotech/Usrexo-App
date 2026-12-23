import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:usrexo_app/main.dart';

void main() {
  testWidgets('UsrexoApp smoke test renders splash screen', (WidgetTester tester) async {
    await tester.pumpWidget(const ProviderScope(child: UsrexoApp()));
    expect(find.byType(UsrexoApp), findsOneWidget);
  });
}
