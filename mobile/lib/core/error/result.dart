import 'package:equatable/equatable.dart';

import 'failure.dart';

/// Success/failure union returned by repositories and usecases (guide §5.3).
sealed class Result<T> extends Equatable {
  const Result();

  /// Success.
  const factory Result.ok(T value) = Ok<T>;

  /// Failure.
  const factory Result.err(Failure failure) = Err<T>;

  /// Folds both cases.
  R when<R>({required R Function(T value) ok, required R Function(Failure failure) err}) =>
      switch (this) {
        Ok<T>(:final value) => ok(value),
        Err<T>(:final failure) => err(failure),
      };

  /// Whether this is [Ok].
  bool get isOk => this is Ok<T>;

  /// The value or null.
  T? get valueOrNull => when(ok: (v) => v, err: (_) => null);

  /// The failure or null.
  Failure? get failureOrNull => when(ok: (_) => null, err: (f) => f);

  /// Transforms the success value.
  Result<R> map<R>(R Function(T value) transform) => when(
    ok: (v) => Result<R>.ok(transform(v)),
    err: (f) => Result<R>.err(f),
  );
}

/// Successful [Result].
final class Ok<T> extends Result<T> {
  /// Wraps [value].
  const Ok(this.value);

  /// The value.
  final T value;

  @override
  List<Object?> get props => [value];
}

/// Failed [Result].
final class Err<T> extends Result<T> {
  /// Wraps [failure].
  const Err(this.failure);

  /// The failure.
  final Failure failure;

  @override
  List<Object?> get props => [failure];
}
