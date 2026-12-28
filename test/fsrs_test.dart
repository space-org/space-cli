import 'package:space_cli/src/utils/fsrs.dart';
import 'package:test/test.dart';

void main() {
  group('calculateRetrievability', () {
    test('returns 1.0 for 0 elapsed days', () {
      expect(calculateRetrievability(10, 0), closeTo(1.0, 0.001));
    });

    test('returns 0.9 at stability days', () {
      // By definition R = 0.9 when t = S
      expect(calculateRetrievability(10, 10), closeTo(0.9, 0.001));
    });

    test('follows the FSRS-6 curve beyond the due date', () {
      expect(calculateRetrievability(10, 50), closeTo(0.761, 0.001));
    });

    test('treats a last review in the future as just reviewed', () {
      expect(calculateRetrievability(1, -5), equals(1.0));
    });

    test('returns 0 for 0 stability', () {
      expect(calculateRetrievability(0, 5), equals(0));
    });

    test('decreases over time', () {
      final r1 = calculateRetrievability(10, 5);
      final r2 = calculateRetrievability(10, 20);
      expect(r1, greaterThan(r2));
    });

    test('higher stability means slower decay', () {
      final rLow = calculateRetrievability(5, 10);
      final rHigh = calculateRetrievability(50, 10);
      expect(rHigh, greaterThan(rLow));
    });
  });

  group('calculateStrength', () {
    test('returns 0 when stability is 0', () {
      expect(calculateStrength(0, 1), equals(0));
    });

    test('returns expected value for known inputs', () {
      // S=20, R=1.0 => 20/(20+20)*1.0 = 0.5
      expect(calculateStrength(20, 1), closeTo(0.5, 0.001));
    });

    test('increases with stability', () {
      final s1 = calculateStrength(10, 0.9);
      final s2 = calculateStrength(100, 0.9);
      expect(s2, greaterThan(s1));
    });

    test('scales linearly with retrievability', () {
      final s1 = calculateStrength(20, 0.5);
      final s2 = calculateStrength(20, 1);
      expect(s2, closeTo(s1 * 2, 0.001));
    });
  });
}
