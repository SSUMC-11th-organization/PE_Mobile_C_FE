// mapBounded: 동시 요청 수 제한 테스트
import 'package:flutter_test/flutter_test.dart';
import 'package:movielog/core/utils/map_bounded.dart';

void main() {
  test(
    'runs at most concurrency tasks at once and keeps the input order',
    () async {
      var running = 0;
      var maxRunning = 0;

      final results = await mapBounded(List.generate(12, (i) => i), 5, (
        int i,
      ) async {
        running++;
        if (running > maxRunning) maxRunning = running;
        await Future<void>.delayed(Duration(milliseconds: 12 - i));
        running--;
        return i * 10;
      });

      expect(maxRunning, 5);
      expect(results, [for (var i = 0; i < 12; i++) i * 10]);
    },
  );

  test('an empty input returns an empty list', () async {
    expect(await mapBounded(<int>[], 5, (int i) async => i), isEmpty);
  });

  test('concurrency must be positive', () {
    expect(() => mapBounded([1], 0, (int i) async => i), throwsArgumentError);
  });
}
