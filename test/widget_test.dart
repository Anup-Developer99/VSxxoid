import 'package:flutter_test/flutter_test.dart';
import 'package:vsxxoid/main.dart';

void main() {
  testWidgets('workspace shows its primary actions', (tester) async {
    await tester.pumpWidget(const VSxxoidApp());
    expect(find.text('A quieter place to build.'), findsOneWidget);
    expect(find.text('Open a file'), findsOneWidget);
    expect(find.text('Create new file'), findsOneWidget);
  });
}
