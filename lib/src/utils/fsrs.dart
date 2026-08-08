import 'dart:math';

/// FSRS retrievability constants
/// (unchanged across FSRS-5 and FSRS-6).
const fsrsDecay = -0.5;
final fsrsFactor = pow(0.9, 1 / fsrsDecay) - 1; // 19/81

/// Calculates retrievability using the FSRS
/// power-decay formula.
///
/// R = (1 + FACTOR * t / S)^DECAY
/// where DECAY = -0.5, FACTOR = 19/81.
double calculateRetrievability(double stability, double elapsedDays) {
  if (stability <= 0) {
    return 0;
  }
  return pow(1 + fsrsFactor * elapsedDays / stability, fsrsDecay).toDouble();
}

/// Calculates strength (progress) from stability
/// and retrievability.
///
/// Strength = S / (S + K) * R, where K = 20.
double calculateStrength(double stability, double retrievability) {
  return (stability / (stability + 20.0)) * retrievability;
}
