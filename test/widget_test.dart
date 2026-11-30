import 'package:flutter_test/flutter_test.dart';
import 'package:vsxxoid/main.dart';

void main() {
  testWidgets('workspace starts with project-opening actions', (tester) async {
    await tester.pumpWidget(const VSxxoidApp());
    expect(find.text('Open a project folder'), findsNWidgets(2));
    expect(find.text('Open folder'), findsNWidgets(2));
  });
}
