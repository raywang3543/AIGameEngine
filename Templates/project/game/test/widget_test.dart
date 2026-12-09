import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game/main.dart' as app;

void main() {
  testWidgets('App starts with a blank screen', (tester) async {
    app.main();
    await tester.pumpAndSettle();

    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
    expect(scaffold.appBar, isNull);
    expect(scaffold.body, isNull);
    expect(scaffold.floatingActionButton, isNull);
    expect(find.byType(Text), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
