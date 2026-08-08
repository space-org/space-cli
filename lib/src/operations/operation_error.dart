enum SpaceOperationErrorCode {
  invalidArgument('invalid_argument'),
  limitExceeded('limit_exceeded'),
  notFound('not_found'),
  ambiguousId('ambiguous_id'),
  writeFailed('write_failed');

  const SpaceOperationErrorCode(this.value);

  final String value;
}

class SpaceOperationException implements Exception {
  const SpaceOperationException(this.code, this.message);

  final SpaceOperationErrorCode code;
  final String message;

  @override
  String toString() => message;
}
