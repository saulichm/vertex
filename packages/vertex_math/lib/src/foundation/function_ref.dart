import 'package:meta/meta.dart';

/// Reference to a function in an editor row, a token or an expression:
/// a builtin of the registry ([BuiltinRef]) or a function defined by the
/// user ([UserFunctionRef]).
@immutable
sealed class FunctionRef {
  const FunctionRef();

  /// Reads the one-string form [id] of a reference. Never fails: a
  /// string without the user prefix names a builtin, whether the
  /// registry knows it or not.
  factory FunctionRef.parse(String id) => id.startsWith(_userPrefix)
      ? UserFunctionRef(id.substring(_userPrefix.length))
      : BuiltinRef(id);

  static const _userPrefix = 'user:';

  /// The reference as one string: the registry ID of a builtin (`sin`,
  /// `log_base`), `user:<name>` for a user function. This is the form in
  /// stored documents and in S-expressions; [FunctionRef.parse] reads it.
  String get id;

  @override
  String toString() => id;
}

/// A builtin function by the ID of its registry entry (`sin`, `nCr`).
@immutable
final class BuiltinRef extends FunctionRef {
  /// References the builtin with the registry ID [id].
  const BuiltinRef(this.id);

  @override
  final String id;

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is BuiltinRef && other.id == id);

  @override
  int get hashCode => Object.hash(BuiltinRef, id);
}

/// A function defined by the user, by its name (one lowercase letter).
@immutable
final class UserFunctionRef extends FunctionRef {
  /// References the user function [name].
  const UserFunctionRef(this.name);

  /// Name of the function (`f`).
  final String name;

  @override
  String get id => '${FunctionRef._userPrefix}$name';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is UserFunctionRef && other.name == name);

  @override
  int get hashCode => Object.hash(UserFunctionRef, name);
}
