import 'package:flutter_test/flutter_test.dart';
import 'package:vsxxoid/main.dart';

void main() {
  testWidgets('welcome screen shows project actions', (tester) async {
    await tester.pumpWidget(const VSxxoidApp());

    expect(find.text('Welcome to VSxxoid'), findsOneWidget);
    expect(find.text('New file'), findsOneWidget);
    expect(find.text('Open folder'), findsOneWidget);
    expect(find.text('Open recent project'), findsOneWidget);
  });
}
