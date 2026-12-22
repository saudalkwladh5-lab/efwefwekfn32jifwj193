import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../lib/progress.dart';

void main() {
  test('award once, save, restore', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    final a = Progress();
    expect((await a.record('m1', won: true)).length, 2);
    expect(await a.record('m1', won: true), isEmpty);
    await a.record('m2', won: true);
    expect(a.rank, 1);
    final b = Progress();
    await b.load();
    expect([b.xp, b.wins, b.rank], [300, 2, 1]);
    expect(b.medals, {0, 1});
  });
}
