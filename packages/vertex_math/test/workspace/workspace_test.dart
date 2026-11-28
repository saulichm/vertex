import 'package:test/test.dart';
import 'package:vertex_math/src/workspace/definitions.dart';
import 'package:vertex_math/testing.dart';
import 'package:vertex_math/vertex_math.dart';

/// M4: workspace: names, references, environment, cycles (concept 6.8).
void main() {
  MathRow chars(String s) =>
      MathRow([for (final c in s.split('')) CharNode(c)]);

  MathRow call(String name, MathRow arg) => MathRow([
    FuncNode(function: UserFunctionRef(name), args: [arg]),
  ]);

  Workspace wsWith(Map<String, MathRow> bodies) => Workspace(
    functions: {
      for (final entry in bodies.entries)
        entry.key: FunctionDef(
          name: entry.key,
          body: entry.value,
          colorIndex: 0,
          createdAt: DateTime.utc(2026, 1, 1),
          updatedAt: DateTime.utc(2026, 1, 1),
        ),
    },
  );

  group('checkDefinitionName', () {
    test('one lowercase letter except reserved ones', () {
      expect(checkDefinitionName('a'), isNull);
      expect(checkDefinitionName('f'), isNull);
      expect(checkDefinitionName('z'), isNull);
      expect(checkDefinitionName('y'), isNull);
      for (final reserved in ['e', 'x', 't', 'i']) {
        final error = checkDefinitionName(reserved);
        expect(error, isA<ReservedName>());
        expect((error as ReservedName).name, reserved);
      }
      expect(checkDefinitionName(''), isA<InvalidDefinition>());
      expect(checkDefinitionName('ab'), isA<InvalidDefinition>());
      expect(checkDefinitionName('A'), isA<InvalidDefinition>());
      expect(checkDefinitionName('1'), isA<InvalidDefinition>());
    });
  });

  group('references', () {
    test('collectVariableRefs finds letters and calls', () {
      final row = MathRow([
        ...chars('a+2').nodes,
        ...call('g', chars('x')).nodes,
        SupNode(exponent: chars('b')),
      ]);
      expect(collectVariableRefs(row), {'a', 'g', 'x', 'b'});
    });

    test('collectFunctionRefs calls only', () {
      final row = MathRow([
        ...chars('a+').nodes,
        ...call('g', chars('x')).nodes,
      ]);
      expect(collectFunctionRefs(row), {'g'});
    });

    test('usesAngleFunctions: direct, nested, through calls', () {
      final sinX = MathRow([
        FuncNode(function: const BuiltinRef('sin'), args: [chars('x')]),
      ]);
      expect(usesAngleFunctions(sinX), isTrue);
      expect(
        usesAngleFunctions(
          MathRow([FractionNode(numerator: sinX, denominator: chars('2'))]),
        ),
        isTrue,
      );
      // Inverse functions and sinh do not take an angle.
      expect(
        usesAngleFunctions(
          MathRow([
            FuncNode(function: const BuiltinRef('asin'), args: [chars('x')]),
            FuncNode(function: const BuiltinRef('sinh'), args: [chars('x')]),
          ]),
        ),
        isFalse,
      );
      expect(usesAngleFunctions(chars('x+1')), isFalse);
      // Through a user function, finite even with (excluded) cycles.
      expect(
        usesAngleFunctions(call('f', chars('x')), functions: {'f': sinX}),
        isTrue,
      );
      expect(
        usesAngleFunctions(
          call('g', chars('x')),
          functions: {'g': call('g', chars('x'))},
        ),
        isFalse,
      );
    });

    test('freeDefinitionRefs without x', () {
      expect(freeDefinitionRefs(chars('a×x+2')), {'a'});
      expect(freeDefinitionRefs(chars('x+1')), isEmpty);
    });
  });

  group('environmentOf', () {
    test('variables as snapshots, functions parsed', () {
      final workspace = Workspace(
        variables: {
          'a': VariableDef(
            name: 'a',
            source: chars('5'),
            value: RationalValue.fromInt(5),
            updatedAt: DateTime.utc(2026, 1, 1),
          ),
        },
        functions: {
          'f': FunctionDef(
            name: 'f',
            body: chars('a×x'),
            colorIndex: 0,
            createdAt: DateTime.utc(2026, 1, 1),
            updatedAt: DateTime.utc(2026, 1, 1),
          ),
        },
      );
      final env = environmentOf(workspace);
      expect(env.variables['a'], RationalValue.fromInt(5));
      expect(env.functions.keys, {'f'});
      // Late binding: the body contains the raw variable name.
      expect(toSExpr(ExprStatement(env.functions['f']!.body)), '(* a x)');
    });
  });

  group('Dependencies', () {
    test('no cycle for a chain', () {
      final ws = wsWith({'g': chars('x+1')});
      expect(Dependencies.findCycle(ws, 'f', call('g', chars('x'))), isNull);
      expect(Dependencies.checkAcyclic(ws, 'f', chars('x')), isNull);
    });

    test('direct self cycle', () {
      final ws = wsWith({});
      expect(Dependencies.findCycle(ws, 'f', call('f', chars('x'))), [
        'f',
        'f',
      ]);
    });

    test('indirect cycle f → g → f', () {
      final ws = wsWith({'g': call('f', chars('x'))});
      expect(Dependencies.findCycle(ws, 'f', call('g', chars('x'))), [
        'f',
        'g',
        'f',
      ]);
      final error = Dependencies.checkAcyclic(ws, 'f', call('g', chars('x')));
      expect(error, isA<CircularDefinition>());
      expect((error as CircularDefinition).chain, ['f', 'g', 'f']);
    });

    test('undefined names are not edges', () {
      final ws = wsWith({});
      // `h` is not defined → no edge → no cycle.
      expect(Dependencies.findCycle(ws, 'f', call('h', chars('x'))), isNull);
    });

    test('overwriting resolves a cycle', () {
      final ws = wsWith({'g': call('f', chars('x'))});
      // `f` without a call of `g` → no cycle despite the edge g → f.
      expect(Dependencies.findCycle(ws, 'f', chars('x+1')), isNull);
    });
  });

  group('Workspace', () {
    test('equality and revision', () {
      expect(Workspace.empty, Workspace());
      expect(Workspace.empty.revision, 0);
      expect(Workspace(revision: 1), isNot(Workspace.empty));
    });

    test('definitions: equality, hash, copyWith', () {
      final t = DateTime.utc(2026, 1, 1);
      final v1 = VariableDef(
        name: 'a',
        source: chars('1'),
        value: RationalValue.fromInt(1),
        updatedAt: t,
      );
      final v2 = VariableDef(
        name: 'a',
        source: chars('1'),
        value: RationalValue.fromInt(1),
        updatedAt: t,
      );
      expect(v1, v2);
      expect(v1.hashCode, v2.hashCode);
      expect(v1 == ('a' as Object), isFalse);
      expect(
        v1,
        isNot(
          VariableDef(
            name: 'b',
            source: chars('1'),
            value: RationalValue.fromInt(1),
            updatedAt: t,
          ),
        ),
      );

      final f1 = FunctionDef(
        name: 'f',
        body: chars('x'),
        colorIndex: 0,
        createdAt: t,
        updatedAt: t,
      );
      final f2 = FunctionDef(
        name: 'f',
        body: chars('x'),
        colorIndex: 0,
        createdAt: t,
        updatedAt: t,
      );
      expect(f1, f2);
      expect(f1.hashCode, f2.hashCode);
      expect(f1 == ('f' as Object), isFalse);
      expect(f1.copyWith(), f1);
      expect(f1.copyWith(colorIndex: 2).colorIndex, 2);
      expect(f1.copyWith(visible: false).visible, isFalse);

      final w1 = Workspace(
        variables: {'a': v1},
        functions: {'f': f1},
        revision: 3,
      );
      final w2 = Workspace(
        variables: {'a': v2},
        functions: {'f': f2},
        revision: 3,
      );
      expect(w1, w2);
      expect(w1.hashCode, w2.hashCode);
      expect(w1, isNot(Workspace.empty));
      expect(w1 == ('ws' as Object), isFalse);
    });
  });

  group('references complete', () {
    test('walker through all node types', () {
      final body = MathRow([
        FractionNode(numerator: chars('a'), denominator: chars('b')),
        SupNode(exponent: chars('c')),
        RootNode(index: chars('d'), radicand: chars('k')),
        ParenNode(content: chars('m')),
        AbsNode(content: chars('n')),
        FuncNode(function: const UserFunctionRef('f'), args: [chars('o')]),
        FuncNode(
          function: const BuiltinRef('log_base'),
          base: chars('p'),
          args: [chars('q')],
        ),
        FuncNode(function: const BuiltinRef('sin'), args: [chars('r')]),
        SciExpNode(exponent: chars('s')),
        const SymbolNode(SymbolKind.pi),
        ValueChipNode(value: RationalValue.fromInt(1)),
        const CharNode('1'),
      ]);
      expect(collectVariableRefs(body), {
        'a',
        'b',
        'c',
        'd',
        'k',
        'm',
        'n',
        'f',
        'o',
        'p',
        'q',
        'r',
        's',
      });
      expect(collectFunctionRefs(body), {'f'});
    });
  });

  group('Dependencies directly', () {
    test('functionEdges lists calls per function', () {
      final ws = wsWith({
        'f': MathRow([
          ...call('g', chars('x')).nodes,
          ...call('h', chars('x')).nodes,
        ]),
        'g': chars('x'),
      });
      // `h` is undefined → no edge.
      expect(Dependencies.functionEdges(ws), {
        'f': {'g'},
        'g': <String>{},
      });
    });
  });

  group('functionsOnCycles', () {
    test('a workspace without cycles has none', () {
      final ws = wsWith({'f': call('g', chars('x')), 'g': chars('x')});
      expect(Dependencies.functionsOnCycles(ws), isEmpty);
    });

    test('members of a cycle are reported, their callers are not', () {
      final ws = wsWith({
        'f': call('g', chars('x')),
        'g': call('f', chars('x')),
        'h': call('f', chars('x')),
        'k': call('k', chars('x')),
        'm': chars('x'),
      });
      expect(Dependencies.functionsOnCycles(ws), {'f', 'g', 'k'});
    });
  });

  group('environmentOf broken', () {
    // Damaged data must not take the whole environment down: the
    // function is left out, the rest stays usable.
    Workspace wsWithBody(MathRow body) => wsWith({'f': body, 'g': chars('x')});

    void expectLeftOut(MathRow body) {
      final env = environmentOf(wsWithBody(body));
      expect(env.functions.keys, ['g']);
    }

    test('a tokenize error in the body leaves the function out', () {
      expectLeftOut(chars('1,,'));
    });

    test('a parse error in the body leaves the function out', () {
      expectLeftOut(chars('1+'));
    });

    test('an empty body leaves the function out', () {
      expectLeftOut(const MathRow());
    });

    test('an unknown builtin in the body leaves the function out', () {
      expectLeftOut(
        MathRow([
          FuncNode(function: const BuiltinRef('sec'), args: [chars('x')]),
        ]),
      );
    });

    test('a non-expression in the body leaves the function out', () {
      expectLeftOut(
        MathRow([
          const CharNode('a'),
          const SymbolNode(SymbolKind.assign),
          const CharNode('1'),
        ]),
      );
    });

    test('parseFunctionBody returns the expression of a valid body', () {
      expect(parseFunctionBody(chars('x+1')), isNotNull);
      expect(parseFunctionBody(chars('x+')), isNull);
    });
  });
}
