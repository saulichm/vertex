import 'package:vertex_math/vertex_math.dart';

import '../state/key_action.dart';

/// Deck pages in tab order.
///
/// The standard page (start page) shows the function rows of a school
/// calculator on 3×6 keys; rarer ones follow on Number systems and More
/// (2×6 each). Second functions via `SHIFT` in the toolbar.
enum DeckPage {
  /// Standard functions (start page, 3×6, school calculator arrangement).
  std,

  /// Number systems (HEX/DEC/OCT/BIN, hex digits).
  sys,

  /// More functions and the user functions `f`/`g`/`h`.
  more,
}

/// Key label: text or math row (concept 6.3).
///
/// Structured labels (`x²`, `ⁿ√x`, `logₙ(x)`, …) are rendered with the
/// math engine and match the expression exactly in typography.
sealed class KeyLabel {
  const KeyLabel();

  /// Text label; [italic] for variable names (italic as in the expression).
  const factory KeyLabel.text(String text, {bool italic}) = TextLabel;

  /// Math label (rendered with [MathView]).
  const factory KeyLabel.math(MathRow row) = MathLabel;
}

/// Text label.
final class TextLabel extends KeyLabel {
  const TextLabel(this.text, {this.italic = false});

  /// Display text.
  final String text;

  /// Italic like variable names in the expression.
  final bool italic;
}

/// Math label.
final class MathLabel extends KeyLabel {
  const MathLabel(this.row);

  /// Row as in the expression (empty slots become placeholders).
  final MathRow row;
}

/// Visual key kind (colors from [VxColors]).
enum KeyKind {
  /// Digit key fill (`keyDigit`).
  digit,

  /// Operator/template fill (`keyOp`).
  op,

  /// The only accent surface (`commit`, inverted).
  commit,

  /// Deck function keys: quiet tone (`deckKey`) so the tap area is
  /// visible without competing with the digits.
  deck,

  /// Toolbar/picker: no filled surface.
  ghost,
}

/// A key: appearance, action, behavior.
final class KeySpec {
  const KeySpec({
    required this.id,
    required this.label,
    this.action,
    this.kind = KeyKind.digit,
    this.repeat = false,
    this.enabled = true,
    this.selected = false,
    this.shifted,
  });

  /// Stable ID (tests, semantics).
  final String id;

  /// Label.
  final KeyLabel label;

  /// Action (`null` = special key, calls `onTap`).
  final KeyAction? action;

  /// Visual kind.
  final KeyKind kind;

  /// Holding repeats the action (⌫, ◀, ▶).
  final bool repeat;

  /// Disabled (`Ans` in the numeric variant, digits outside the
  /// selected number system).
  final bool enabled;

  /// Selected (active number system on the Sys page): signal surface
  /// like an armed SHIFT.
  final bool selected;

  /// `true` for [gapKey] (empty slot in the grid).
  bool get isGap => id.isEmpty;

  /// Second function (SHIFT, concept 6.3): its own ID, label and
  /// action; printed small and golden above the main label. Holding
  /// the key triggers it as well.
  final KeySpec? shifted;
}

// --Math labels (concept 6.2/6.3)--

// A template names its operand `x` and a second parameter `n`, like
// `x²` and `n!`. Only the two fraction templates show empty slots: they
// have no operand to name.

/// `□/□`: fraction template.
const MathRow fracLabel = MathRow([FractionNode()]);

/// Mixed fraction with whole part, numerator and denominator.
const MathRow mixedFracLabel = MathRow([FractionNode(whole: MathRow())]);

/// `xⁿ`: power template.
const MathRow powerLabel = MathRow([
  CharNode('x'),
  SupNode(exponent: MathRow([CharNode('n')])),
]);

/// `√x`: root template.
const MathRow rootLabel = MathRow([
  RootNode(radicand: MathRow([CharNode('x')])),
]);

/// `ⁿ√x`: root with index.
const MathRow nthRootLabel = MathRow([
  RootNode(index: MathRow([CharNode('n')]), radicand: MathRow([CharNode('x')])),
]);

/// `×10ⁿ`: scientific notation (renders `×10` itself).
const MathRow sciExpLabel = MathRow([
  SciExpNode(exponent: MathRow([CharNode('n')])),
]);

/// `x²`.
const MathRow squareLabel = MathRow([
  CharNode('x'),
  SupNode(exponent: MathRow([CharNode('2')])),
]);

/// `x³` (second function of `x²`).
const MathRow cubeLabel = MathRow([
  CharNode('x'),
  SupNode(exponent: MathRow([CharNode('3')])),
]);

/// `x⁻¹`.
const MathRow inverseLabel = MathRow([
  CharNode('x'),
  SupNode(exponent: MathRow([CharNode('−'), CharNode('1')])),
]);

/// `eˣ`.
const MathRow expELabel = MathRow([
  SymbolNode(SymbolKind.e),
  SupNode(exponent: MathRow([CharNode('x')])),
]);

/// `10ˣ`.
const MathRow exp10Label = MathRow([
  CharNode('1'),
  CharNode('0'),
  SupNode(exponent: MathRow([CharNode('x')])),
]);

/// `logₙ(x)`: base and argument of the template.
const MathRow logBaseLabel = MathRow([
  FuncNode(
    function: BuiltinRef('log_base'),
    base: MathRow([CharNode('n')]),
    args: [
      MathRow([CharNode('x')]),
    ],
  ),
]);

/// `|x|`.
const MathRow absLabel = MathRow([
  AbsNode(content: MathRow([CharNode('x')])),
]);

/// `n!`.
const MathRow factorialLabel = MathRow([
  CharNode('n'),
  SymbolNode(SymbolKind.factorial),
]);

/// `≔` (composed from `:` + `=` as in the expression).
const MathRow assignLabel = MathRow([SymbolNode(SymbolKind.assign)]);

/// Inverse function label: name + `⁻¹` (`sin⁻¹`, …).
///
/// As text instead of a math row: function names are upright, whereas
/// the math engine sets letters in italics (variables). The raised `⁻¹`
/// are real Inter glyphs (U+207B, U+00B9).
String inverseFuncLabel(String name) => '$name⁻¹';

/// Function call label (`f(x)`, `g(x)`, `h(x)`).
MathRow funcCallLabel(String name) => MathRow([
  FuncNode(
    function: UserFunctionRef(name),
    args: const [
      MathRow([CharNode('x')]),
    ],
  ),
]);

/// Definition head label (`f(x)≔`, second function of the function key).
MathRow defineFuncLabel(String name) => MathRow([
  FuncNode(
    function: UserFunctionRef(name),
    args: const [
      MathRow([CharNode('x')]),
    ],
  ),
  const SymbolNode(SymbolKind.assign),
]);

/// Gap in the grid (no key, e.g. on two-row pages).
const KeySpec gapKey = KeySpec(
  id: '',
  label: KeyLabel.text(''),
  kind: KeyKind.ghost,
  enabled: false,
);

// --Main field (concept 6.2)--

/// ID of the SHIFT key (second function, concept 6.3).
const String shiftKeyId = 'shift';

/// Main field 4×5 like the lower block of a school calculator: digits,
/// `⌫`/`AC`, basic arithmetic, `×10ⁿ`, `Ans`, `=`.
///
/// [separator] is the active decimal separator; [confirmKey] replaces
/// `=` with `✓` (numeric variant, the action stays with the caller) and
/// disables the operators a number field cannot use (`× ÷ + ×10ⁿ`).
/// [doneKey] only changes the glyph of `=` to `✓` (function and
/// definition editors, concept 6.6: commit means "done" there).
/// [xEnabled] `false` (numeric variant, no expression context) disables
/// `Ans`; `x` itself is on the Std page of the deck. [radix] is the
/// number system of the input (Sys page): digits from the base upward,
/// the separator and `×10ⁿ` are then disabled (integers only).
List<List<KeySpec>> mainFieldSpec({
  required String separator,
  bool xEnabled = true,
  bool confirmKey = false,
  bool doneKey = false,
  int radix = 10,
}) => _withDigitsFor(
  radix,
  _numericOnly(confirmKey, [
    [
      const KeySpec(
        id: 'd7',
        label: KeyLabel.text('7'),
        action: InsertCharAction('7'),
      ),
      const KeySpec(
        id: 'd8',
        label: KeyLabel.text('8'),
        action: InsertCharAction('8'),
      ),
      const KeySpec(
        id: 'd9',
        label: KeyLabel.text('9'),
        action: InsertCharAction('9'),
      ),
      const KeySpec(
        id: 'backspace',
        label: KeyLabel.text('⌫'),
        action: BackspaceAction(),
        repeat: true,
      ),
      const KeySpec(
        id: 'clear',
        label: KeyLabel.text('AC'),
        action: ClearAction(),
      ),
    ],
    [
      const KeySpec(
        id: 'd4',
        label: KeyLabel.text('4'),
        action: InsertCharAction('4'),
      ),
      const KeySpec(
        id: 'd5',
        label: KeyLabel.text('5'),
        action: InsertCharAction('5'),
      ),
      const KeySpec(
        id: 'd6',
        label: KeyLabel.text('6'),
        action: InsertCharAction('6'),
      ),
      const KeySpec(
        id: 'mul',
        label: KeyLabel.text('×'),
        action: InsertCharAction('×'),
        kind: KeyKind.op,
      ),
      const KeySpec(
        id: 'div',
        label: KeyLabel.text('÷'),
        action: InsertCharAction('÷'),
        kind: KeyKind.op,
      ),
    ],
    [
      const KeySpec(
        id: 'd1',
        label: KeyLabel.text('1'),
        action: InsertCharAction('1'),
      ),
      const KeySpec(
        id: 'd2',
        label: KeyLabel.text('2'),
        action: InsertCharAction('2'),
      ),
      const KeySpec(
        id: 'd3',
        label: KeyLabel.text('3'),
        action: InsertCharAction('3'),
      ),
      const KeySpec(
        id: 'plus',
        label: KeyLabel.text('+'),
        action: InsertCharAction('+'),
        kind: KeyKind.op,
      ),
      const KeySpec(
        id: 'minus',
        label: KeyLabel.text('−'),
        action: InsertCharAction('−'),
        kind: KeyKind.op,
      ),
    ],
    [
      const KeySpec(
        id: 'd0',
        label: KeyLabel.text('0'),
        action: InsertCharAction('0'),
      ),
      KeySpec(
        id: 'separator',
        label: KeyLabel.text(separator),
        action: InsertCharAction(separator),
      ),
      const KeySpec(
        id: 'sciexp',
        label: KeyLabel.math(sciExpLabel),
        action: SciExpAction(),
        kind: KeyKind.op,
      ),
      KeySpec(
        id: 'ans',
        label: const KeyLabel.text('Ans'),
        action: const InsertSymbolAction(SymbolKind.ans),
        kind: KeyKind.op,
        enabled: xEnabled,
      ),
      if (confirmKey)
        const KeySpec(
          id: 'equals',
          label: KeyLabel.text('✓'),
          kind: KeyKind.commit,
        )
      else
        KeySpec(
          id: 'equals',
          label: KeyLabel.text(doneKey ? '✓' : '='),
          action: const CommitAction(),
          kind: KeyKind.commit,
        ),
    ],
  ]),
);

/// Keys without a meaning in a number field (`× ÷ + ×10ⁿ`); `−` stays
/// as the sign key.
const Set<String> _notNumeric = {'mul', 'div', 'plus', 'sciexp'};

/// Disables the keys a number field cannot use (numeric variant).
List<List<KeySpec>> _numericOnly(bool numeric, List<List<KeySpec>> rows) {
  if (!numeric) return rows;
  return [
    for (final row in rows)
      [
        for (final spec in row)
          _notNumeric.contains(spec.id) ? _disabled(spec) : spec,
      ],
  ];
}

/// Disables digits from [radix] upward, the separator and `×10ⁿ`
/// (radix ≠ 10).
List<List<KeySpec>> _withDigitsFor(int radix, List<List<KeySpec>> rows) {
  if (radix == 10) return rows;
  bool allowed(KeySpec spec) {
    if (spec.id == 'separator' || spec.id == 'sciexp') return false;
    final digit = RegExp(r'^d(\d)$').firstMatch(spec.id);
    return digit == null || int.parse(digit.group(1)!) < radix;
  }

  return [
    for (final row in rows)
      [for (final spec in row) allowed(spec) ? spec : _disabled(spec)],
  ];
}

KeySpec _disabled(KeySpec spec) => KeySpec(
  id: spec.id,
  label: spec.label,
  action: spec.action,
  kind: spec.kind,
  repeat: spec.repeat,
  enabled: false,
  shifted: spec.shifted,
);

// --Deck pages (concept 6.3)--

KeySpec _func(String id, String label, String builtinId, {KeySpec? shifted}) =>
    KeySpec(
      id: id,
      label: KeyLabel.text(label),
      action: FuncAction(BuiltinRef(builtinId)),
      kind: KeyKind.deck,
      shifted: shifted,
    );

/// Inverse function as second function (`sin⁻¹`, …).
KeySpec _inverseFunc(String name) => KeySpec(
  id: 'a$name',
  label: KeyLabel.text(inverseFuncLabel(name)),
  action: FuncAction(BuiltinRef('a$name')),
  kind: KeyKind.deck,
);

/// Deck page "Basic" (3×6, start page): function rows of a school
/// calculator.
///
/// Every second function ([KeySpec.shifted], `SHIFT` in the toolbar or
/// holding) is related to its key: inverse (`log`/`10ˣ` sits on `xⁿ`,
/// `ln`/`eˣ`, `sin`/`sin⁻¹`), generalization (`√x`/`ⁿ√x`,
/// `log`/`logₙ(x)`, `x²`/`x³`) or counterpart (`STO`/`RCL`, `π`/`e`,
/// `(`/`|x|`, physical/mathematical constants, standard/engineering
/// notation). `SHIFT + )` changes the sign as an extra calculation aid.
List<List<KeySpec>> get stdPage => [
  [
    const KeySpec(
      id: 'frac',
      label: KeyLabel.math(fracLabel),
      action: FractionAction(),
      kind: KeyKind.deck,
      shifted: KeySpec(
        id: 'mixedfrac',
        label: KeyLabel.math(mixedFracLabel),
        action: MixedFractionAction(),
        kind: KeyKind.deck,
      ),
    ),
    const KeySpec(
      id: 'root',
      label: KeyLabel.math(rootLabel),
      action: RootAction(),
      kind: KeyKind.deck,
      shifted: KeySpec(
        id: 'nthroot',
        label: KeyLabel.math(nthRootLabel),
        action: NthRootAction(),
        kind: KeyKind.deck,
      ),
    ),
    const KeySpec(
      id: 'square',
      label: KeyLabel.math(squareLabel),
      action: SquareAction(),
      kind: KeyKind.deck,
      shifted: KeySpec(
        id: 'cube',
        label: KeyLabel.math(cubeLabel),
        action: CubeAction(),
        kind: KeyKind.deck,
      ),
    ),
    const KeySpec(
      id: 'power',
      label: KeyLabel.math(powerLabel),
      action: PowerAction(),
      kind: KeyKind.deck,
      shifted: KeySpec(
        id: 'exp10',
        label: KeyLabel.math(exp10Label),
        action: Exp10Action(),
        kind: KeyKind.deck,
      ),
    ),
    _func(
      'log',
      'log',
      'log',
      shifted: const KeySpec(
        id: 'logbase',
        label: KeyLabel.math(logBaseLabel),
        action: FuncAction(BuiltinRef('log_base')),
        kind: KeyKind.deck,
      ),
    ),
    _func(
      'ln',
      'ln',
      'ln',
      shifted: const KeySpec(
        id: 'expe',
        label: KeyLabel.math(expELabel),
        action: ExpEAction(),
        kind: KeyKind.deck,
      ),
    ),
  ],
  [
    const KeySpec(
      id: 'x',
      label: KeyLabel.text('x', italic: true),
      action: InsertCharAction('x'),
      kind: KeyKind.deck,
      shifted: KeySpec(
        id: 'assign',
        label: KeyLabel.math(assignLabel),
        action: InsertSymbolAction(SymbolKind.assign),
        kind: KeyKind.deck,
      ),
    ),
    const KeySpec(
      id: 'y',
      label: KeyLabel.text('y', italic: true),
      action: InsertCharAction('y'),
      kind: KeyKind.deck,
      shifted: KeySpec(
        id: 'degree',
        label: KeyLabel.text('°'),
        action: InsertSymbolAction(SymbolKind.degree),
        kind: KeyKind.deck,
      ),
    ),
    const KeySpec(
      id: 'inverse',
      label: KeyLabel.math(inverseLabel),
      action: InverseAction(),
      kind: KeyKind.deck,
      shifted: KeySpec(
        id: 'percent',
        label: KeyLabel.text('%'),
        action: InsertSymbolAction(SymbolKind.percent),
        kind: KeyKind.deck,
      ),
    ),
    _func('sin', 'sin', 'sin', shifted: _inverseFunc('sin')),
    _func('cos', 'cos', 'cos', shifted: _inverseFunc('cos')),
    _func('tan', 'tan', 'tan', shifted: _inverseFunc('tan')),
  ],
  [
    const KeySpec(
      id: 'sto',
      label: KeyLabel.text('STO'),
      kind: KeyKind.deck,
      shifted: KeySpec(
        id: 'rcl',
        label: KeyLabel.text('RCL'),
        kind: KeyKind.deck,
      ),
    ),
    const KeySpec(
      id: 'const',
      label: KeyLabel.text('CONST'),
      kind: KeyKind.deck,
      shifted: KeySpec(
        id: 'mathconst',
        label: KeyLabel.text('MATH'),
        kind: KeyKind.deck,
      ),
    ),
    const KeySpec(
      id: 'lparen',
      label: KeyLabel.text('('),
      action: OpenParenAction(),
      kind: KeyKind.deck,
      shifted: KeySpec(
        id: 'abs',
        label: KeyLabel.math(absLabel),
        action: AbsAction(),
        kind: KeyKind.deck,
      ),
    ),
    const KeySpec(
      id: 'rparen',
      label: KeyLabel.text(')'),
      action: CloseParenAction(),
      kind: KeyKind.deck,
      shifted: KeySpec(
        id: 'sign',
        label: KeyLabel.text('±'),
        action: ToggleSignAction(),
        kind: KeyKind.deck,
      ),
    ),
    const KeySpec(
      id: 'sd',
      label: KeyLabel.text('S⇔D'),
      action: ToggleResultFormAction(),
      kind: KeyKind.deck,
      shifted: KeySpec(
        id: 'engineering',
        label: KeyLabel.text('ENG'),
        action: ToggleEngineeringFormAction(),
        kind: KeyKind.deck,
      ),
    ),
    const KeySpec(
      id: 'pi',
      label: KeyLabel.text('π'),
      action: InsertSymbolAction(SymbolKind.pi),
      kind: KeyKind.deck,
      shifted: KeySpec(
        id: 'e',
        label: KeyLabel.text('e'),
        action: InsertSymbolAction(SymbolKind.e),
        kind: KeyKind.deck,
      ),
    ),
  ],
];

/// All keys of a page including second functions (tests, search),
/// without gaps ([gapKey]).
Iterable<KeySpec> withShifted(List<List<KeySpec>> rows) sync* {
  for (final spec in rows.expand((r) => r)) {
    if (spec.isGap) continue;
    yield spec;
    if (spec.shifted case final shifted?) yield shifted;
  }
}

/// Deck page "Number systems" (2×6): number system and hex digits.
///
/// `HEX`/`DEC`/`OCT`/`BIN` select the system for input and display
/// ([radix] is highlighted); it is kept when the page changes. In
/// HEX/OCT/BIN the digits type a base literal (`0x…`, prefix added
/// automatically). `A`–`F` are only active in HEX (otherwise they would
/// be variables or Euler's `e`). No second functions.
List<List<KeySpec>> sysPage({required int radix}) => [
  [
    for (final (id, label, base) in const [
      ('hex', 'HEX', 16),
      ('dec', 'DEC', 10),
      ('oct', 'OCT', 8),
      ('bin', 'BIN', 2),
    ])
      KeySpec(
        id: id,
        label: KeyLabel.text(label),
        action: DisplayBaseAction(base),
        kind: KeyKind.deck,
        selected: radix == base,
      ),
    gapKey,
    gapKey,
  ],
  [
    for (final d in const ['a', 'b', 'c', 'd', 'e', 'f'])
      KeySpec(
        id: 'h$d',
        label: KeyLabel.text(d.toUpperCase()),
        action: BaseDigitAction(d),
        kind: KeyKind.deck,
        enabled: radix == 16,
      ),
  ],
];

/// Deck page "More" (2×6): rarer functions, every key a pair.
///
/// `nCr`/`nPr`, `gcd`/`lcm`, `mod`/`div` (remainder and integer
/// quotient), `floor`/`ceil`, `min`/`max`, hyperbolic functions with
/// their inverses and `f(x)` (call) / `f(x) ≔` (redefine). `round`
/// remains reachable by typing its name (no key).
List<List<KeySpec>> get morePage => [
  [
    _func('ncr', 'nCr', 'nCr', shifted: _func('npr', 'nPr', 'nPr')),
    _func('gcd', 'gcd', 'gcd', shifted: _func('lcm', 'lcm', 'lcm')),
    _func('mod', 'mod', 'mod', shifted: _func('div', 'div', 'div')),
    _func('floor', 'floor', 'floor', shifted: _func('ceil', 'ceil', 'ceil')),
    _func('min', 'min', 'min', shifted: _func('max', 'max', 'max')),
    KeySpec(
      id: 'factorial',
      label: const KeyLabel.math(factorialLabel),
      action: const InsertSymbolAction(SymbolKind.factorial),
      kind: KeyKind.deck,
      shifted: _func('rand', 'rand', 'rand'),
    ),
  ],
  [
    _func('sinh', 'sinh', 'sinh', shifted: _inverseFunc('sinh')),
    _func('cosh', 'cosh', 'cosh', shifted: _inverseFunc('cosh')),
    _func('tanh', 'tanh', 'tanh', shifted: _inverseFunc('tanh')),
    for (final name in ['f', 'g', 'h'])
      KeySpec(
        id: 'func$name',
        label: KeyLabel.math(funcCallLabel(name)),
        action: FunctionKeyAction(name),
        kind: KeyKind.deck,
        shifted: KeySpec(
          id: 'define$name',
          label: KeyLabel.math(defineFuncLabel(name)),
          action: DefineFunctionAction(name),
          kind: KeyKind.deck,
        ),
      ),
  ],
];
