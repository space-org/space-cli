import '../utils/utc_datetime.dart';

class LearningState {
  const LearningState({
    required this.id,
    required this.cardId,
    required this.streakKnown,
    required this.createdAt,
    this.userId,
    this.nextDueDate,
    this.fsrsStability,
    this.fsrsDifficulty,
    this.fsrsState,
    this.fsrsReps,
    this.fsrsLapses,
    this.fsrsLastReview,
  });

  factory LearningState.fromRow(Map<String, dynamic> row) {
    return LearningState(
      id: row['id'] as String,
      userId: row['userId'] as String?,
      cardId: (row['cardId'] as String?) ?? '',
      nextDueDate:
          row['nextDueDate'] != null
              ? parseUtcDateTime(row['nextDueDate'] as String)
              : null,
      streakKnown: (row['streakKnown'] as int?) ?? 0,
      fsrsStability:
          row['fsrsStability'] != null
              ? (row['fsrsStability'] as num).toDouble()
              : null,
      fsrsDifficulty:
          row['fsrsDifficulty'] != null
              ? (row['fsrsDifficulty'] as num).toDouble()
              : null,
      fsrsState: row['fsrsState'] as int?,
      fsrsReps: row['fsrsReps'] as int?,
      fsrsLapses: row['fsrsLapses'] as int?,
      fsrsLastReview:
          row['fsrsLastReview'] != null
              ? parseUtcDateTime(row['fsrsLastReview'] as String)
              : null,
      createdAt:
          row['createdAt'] != null
              ? parseUtcDateTime(row['createdAt'] as String)
              : DateTime.now(),
    );
  }

  final String id;
  final String? userId;
  final String cardId;
  final DateTime? nextDueDate;
  final int streakKnown;
  final double? fsrsStability;
  final double? fsrsDifficulty;
  final int? fsrsState;
  final int? fsrsReps;
  final int? fsrsLapses;
  final DateTime? fsrsLastReview;
  final DateTime createdAt;
}
