import 'package:meta/meta.dart';

/// Lean result type: [Ok] carries a value, [Err] an error.
///
/// Expected math errors are returned as values, never as exceptions.
@immutable
sealed class Result<T, E> {
  const Result();

  /// `true` if there is a value.
  bool get isOk => this is Ok<T, E>;

  /// `true` if there is an error.
  bool get isErr => this is Err<T, E>;
}

/// Successful outcome with the value [value].
@immutable
final class Ok<T, E> extends Result<T, E> {
  /// Creates a successful result.
  const Ok(this.value);

  /// The result value.
  final T value;

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is Ok<T, E> && other.value == value);

  @override
  int get hashCode => Object.hash(Ok, value);

  @override
  String toString() => 'Ok($value)';
}

/// Failed outcome with the error [error].
@immutable
final class Err<T, E> extends Result<T, E> {
  /// Creates an error result.
  const Err(this.error);

  /// The error.
  final E error;

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is Err<T, E> && other.error == error);

  @override
  int get hashCode => Object.hash(Err, error);

  @override
  String toString() => 'Err($error)';
}

/// Functional helpers for [Result].
extension ResultOps<T, E> on Result<T, E> {
  /// Maps the value, leaves errors unchanged.
  Result<U, E> map<U>(U Function(T value) f) => switch (this) {
    Ok(:final value) => Ok(f(value)),
    Err(:final error) => Err(error),
  };

  /// Chains another [Result].
  Result<U, E> flatMap<U>(Result<U, E> Function(T value) f) => switch (this) {
    Ok(:final value) => f(value),
    Err(:final error) => Err(error),
  };

  /// Returns the value or [defaultValue].
  T unwrapOr(T defaultValue) => switch (this) {
    Ok(:final value) => value,
    Err() => defaultValue,
  };
}
