import 'package:flutter_test/flutter_test.dart';
import 'package:vsxxoid/main.dart';

void main() {
  testWidgets('Acode-style welcome screen shows workspace actions', (tester) async {
    await tester.pumpWidget(const VSxxoidApp());

    expect(find.text('VSxxoid'), findsNWidgets(2));
    expect(find.text('New File'), findsOneWidget);
    expect(find.text('Open Folder'), findsOneWidget);
    expect(find.text('Recent Folders'), findsOneWidget);
  });
}
