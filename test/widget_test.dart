import 'package:flutter_test/flutter_test.dart';
import 'package:kosmos/app.dart';
import 'package:kosmos/data/storage.dart';
import 'package:kosmos/data/store.dart';

void main() {
  testWidgets('first launch shows a recommended next task', (tester) async {
    final store = KosmosStore(storage: MemoryStorage())..seedExamplesOnce();

    await tester.pumpWidget(KosmosApp(store: store));
    await tester.pumpAndSettle();

    expect(find.text('NEXT UP'), findsOneWidget);
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('Areas'), findsWidgets);
  });

  testWidgets('empty store invites the user to add a task', (tester) async {
    final store = KosmosStore(storage: MemoryStorage());

    await tester.pumpWidget(KosmosApp(store: store));
    await tester.pumpAndSettle();

    expect(find.textContaining('Nothing here yet'), findsOneWidget);
  });
}
