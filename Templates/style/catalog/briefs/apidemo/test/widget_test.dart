import 'package:apidemo/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Starts with a blank screen', (tester) async {
    await tester.pumpWidget(const ApiDemoApp());

    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
    expect(scaffold.appBar, isNull);
    expect(scaffold.body, isNull);
    expect(scaffold.floatingActionButton, isNull);
  });
}
