import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mytrack/main.dart';

// The app shell, outside any module.
void main() {
  testWidgets('splash renders', (t) async {
    t.view.physicalSize = const Size(360, 760);
    t.view.devicePixelRatio = 1;
    await t.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: const Scaffold(body: Splash()),
      ),
    );
    await t.pump(const Duration(seconds: 2));
    expect(t.takeException(), isNull);
  });

  testWidgets('splash fills the screen under loose constraints', (t) async {
    t.view.physicalSize = const Size(360, 760);
    t.view.devicePixelRatio = 1;
    // AnimatedSwitcher (as in Shell) centers its child with loose constraints.
    await t.pumpWidget(
      const MaterialApp(
        home: AnimatedSwitcher(duration: Duration.zero, child: Splash()),
      ),
    );
    expect(t.getSize(find.byType(Splash)), const Size(360, 760));
    await t.pump(const Duration(seconds: 2));
  });
}
