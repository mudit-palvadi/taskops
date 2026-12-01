import 'package:flutter_test/flutter_test.dart';
import 'package:player/main.dart';

void main() {
  testWidgets('player shell renders the phase 0 scaffold', (tester) async {
    await tester.pumpWidget(const TaskOpsPlayerApp());

    expect(find.text('Task Ops 5'), findsOneWidget);
    expect(find.text('Phase 0 scaffold'), findsOneWidget);
  });
}
