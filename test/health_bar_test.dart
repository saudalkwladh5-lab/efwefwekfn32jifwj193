import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import '../lib/health_bar.dart';

void main() {
  testWidgets('frame stays fixed, only fill shrinks', (t) async {
    final fill = find.descendant(
        of: find.byType(FractionallySizedBox),
        matching: find.byType(DecoratedBox));
    double? frame;
    for (final hp in [500, 375, 250, 125, 0]) {
      await t.pumpWidget(MaterialApp(home: Center(child: HpBar(hp))));
      await t.pumpAndSettle();
      final width = t.getSize(find.byType(Container)).width;
      frame ??= width;
      expect(width, frame);
      expect(t.getSize(fill).width, closeTo((frame - 10) * hp / 500, 0.5));
      expect(find.text('$hp'), findsOneWidget);
    }
  });
}
