/// Unified domain/data failure hierarchy.
sealed class AppFailure implements Exception {
  const AppFailure(this.message, [this.cause]);

  final String message;
  final Object? cause;

  @override
  String toString() => cause == null ? message : '$message ($cause)';
}

final class StorageFailure extends AppFailure {
  const StorageFailure(super.message, [super.cause]);
}

final class ArchiveFailure extends AppFailure {
  const ArchiveFailure(super.message, [super.cause]);
}

final class ParserFailure extends AppFailure {
  const ParserFailure(super.message, [super.cause]);
}

final class ExternalPlayerFailure extends AppFailure {
  const ExternalPlayerFailure(super.message, [super.cause]);
}
