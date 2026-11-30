import 'package:flutter_test/flutter_test.dart';
import 'package:vsxxoid/main.dart';

void main() {
  testWidgets('workspace asks user to open a project folder', (tester) async {
    await tester.pumpWidget(const VSxxoidApp());
    expect(find.text('Open a project folder'), findsOneWidget);
    expect(find.text('Open folder'), findsOneWidget);
  });
}
