import 'dart:math';

/// FSRS-6 forgetting curve constants, matching the app and backend.
const fsrsDecay = -0.1542;
final fsrsFactor = pow(0.9, 1 / fsrsDecay) - 1; // ≈ 0.9804

/// Calculates retrievability using the FSRS
/// power-decay formula.
///
/// R = (1 + FACTOR * t / S)^DECAY
/// where DECAY = -0.1542, FACTOR = 0.9^(1/DECAY) - 1 ≈ 0.9804.
double calculateRetrievability(double stability, double elapsedDays) {
  if (stability <= 0) {
    return 0;
  }
  // Clock skew can put the last review in the future; avoid a negative base.
  final elapsed = max(0, elapsedDays);
  return pow(1 + fsrsFactor * elapsed / stability, fsrsDecay).toDouble();
}

/// Calculates strength (progress) from stability
/// and retrievability.
///
/// Strength = S / (S + K) * R, where K = 20.
double calculateStrength(double stability, double retrievability) {
  return (stability / (stability + 20.0)) * retrievability;
}
