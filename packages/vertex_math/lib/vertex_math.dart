/// Vertex math engine: pure Dart, no Flutter dependency.
///
/// The editor model with its operations, the parser, numbers and their
/// formatting, the evaluator and the compiler, the workspace of
/// definitions, and the analysis of functions for graphs (sampling,
/// points of interest, auto-fit). Readable notations for tests are in
/// `testing.dart`.
library;

// Foundation: results, errors, positions, function references.
export 'src/foundation/errors.dart';
export 'src/foundation/function_ref.dart';
export 'src/foundation/path.dart';
export 'src/foundation/result.dart';

// Numbers and their display.
export 'src/number/format.dart';
export 'src/number/value.dart';

// Syntax: builtin registry, linear text, tokens, parser, expressions.
export 'src/syntax/ast.dart';
export 'src/syntax/builtins.dart';
export 'src/syntax/lexer.dart';
export 'src/syntax/parser.dart';
export 'src/syntax/tokens.dart' show Token;

// Editor: rows, cursor, operations, storage, text and speech.
export 'src/editor/base_literal.dart'
    show
        BaseLiteralSpan,
        baseLiteralAt,
        baseLiteralSpans,
        baseOfPrefix,
        isDigitOfBase,
        prefixOfBase;
export 'src/editor/cursor.dart';
export 'src/editor/json.dart';
export 'src/editor/linear.dart';
export 'src/editor/nodes.dart';
export 'src/editor/ops.dart';
export 'src/editor/speech.dart';
export 'src/editor/state.dart';
export 'src/editor/tokenize.dart';

// Evaluation: environment, name resolution, exact values, closures.
export 'src/eval/compiler.dart';
export 'src/eval/constants.dart';
export 'src/eval/environment.dart';
export 'src/eval/evaluator.dart';
export 'src/eval/resolver.dart'
    show ResolvedStatement, Resolver, checkDefinitionName;

// Workspace: definitions, their dependencies, input evaluation.
export 'src/workspace/definitions.dart'
    show
        FunctionDef,
        VariableDef,
        Workspace,
        environmentOf,
        freeDefinitionRefs,
        parseFunctionBody,
        reservedDefinitionNames,
        usesAngleFunctions;
export 'src/workspace/dependencies.dart';
export 'src/workspace/pipeline.dart';

// Analysis for graphs: curves, points of interest, viewport.
export 'src/analysis/fit.dart'
    show
        FitRequest,
        autoFitDefaultSpan,
        autoFitDegreeSpan,
        autoFitEntry,
        autoFitRanges,
        defaultSpanFor,
        runAutoFit;
export 'src/analysis/poi.dart' show Poi, PoiType, findPois;
export 'src/analysis/poi_request.dart';
export 'src/analysis/sampling.dart';
