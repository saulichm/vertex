import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/features/shared/error_messages.dart';
import 'package:vertex/l10n/src/app_localizations_en.dart';
import 'package:vertex_math/vertex_math.dart';

void main() {
  final en = AppLocalizationsEn();

  test('all error types have a text', () {
    final cases = <MathError, String>{
      const IncompleteExpression(): 'Incomplete expression',
      const UnexpectedToken(): 'Unexpected input',
      const UnexpectedToken(found: ')'): 'Unexpected: “)”',
      const InvalidDefinition(reason: 'lhs'):
          'Left side must be a name or f(x)',
      const InvalidDefinition(reason: 'param'): 'The parameter must be named x',
      const InvalidDefinition(reason: 'body'): 'Body contains reserved names',
      const DivisionByZero(): 'Division by zero',
      const DomainError(fn: 'ln'): 'ln needs a positive number',
      const DomainError(fn: 'tan'): 'tan is not defined here',
      const DomainError(fn: 'asin'): 'asin needs a value from −1 to 1',
      const DomainError(fn: 'log'): 'log needs positive numbers, base ≠ 1',
      const DomainError(fn: 'sqrt'):
          '√ of a negative number is not a real number',
      const InvalidArgument(fn: 'log_base', reason: 'base'):
          'log: invalid base',
      const UndefinedError(fn: 'tan', arg: '90°'): 'tan(90°) is undefined',
      const OverflowError(): 'Number too large',
      const UnknownName(name: 'a'): '“a” is not defined',
      const FunctionWithoutCall(name: 'f'): '“f” needs an argument, e.g. f(2)',
      CircularDefinition(chain: ['f', 'g', 'f']):
          'Circular definition: f → g → f',
      const InvalidArgument(fn: 'nCr', reason: 'arity'):
          'Wrong argument count for nCr',
      const InvalidArgument(fn: 'nCr', reason: 'integer'): 'nCr needs integers',
      const InvalidArgument(fn: 'mod', reason: 'range'): 'mod: out of range',
      const InvalidArgument(fn: 'x⁻¹', reason: 'nonzero'):
          'x⁻¹ must not be zero',
      const InvalidArgument(fn: 'log', reason: 'base'): 'log: invalid base',
      const InvalidArgument(fn: 'nCr', reason: 'order'):
          'nCr: k must not exceed n',
      const InvalidArgument(fn: 'gcd', reason: 'tomorrow'):
          'gcd: invalid argument',
      const ReservedName(name: 'x'): '“x” is reserved',
      const RecursionTooDeep(): 'Nesting too deep',
      const InputTooLong(): 'Input too long',
    };
    for (final entry in cases.entries) {
      expect(errorMessage(en, entry.key), entry.value, reason: '${entry.key}');
    }
  });
}
