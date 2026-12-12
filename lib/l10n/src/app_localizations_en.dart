// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Vertex';

  @override
  String get tabCalculator => 'Calculator';

  @override
  String get tabGraph => 'Graph';

  @override
  String get angleDeg => 'DEG';

  @override
  String get angleRad => 'RAD';

  @override
  String get library => 'Library';

  @override
  String get keypadTabMore => 'More';

  @override
  String get errIncomplete => 'Incomplete expression';

  @override
  String get errUnexpected => 'Unexpected input';

  @override
  String errUnexpectedFound(String found) {
    return 'Unexpected: “$found”';
  }

  @override
  String get errDefLhs => 'Left side must be a name or f(x)';

  @override
  String get errDefParam => 'The parameter must be named x';

  @override
  String get errDefBody => 'Body contains reserved names';

  @override
  String get errDivZero => 'Division by zero';

  @override
  String errDomain(String fn) {
    return '$fn is not defined here';
  }

  @override
  String errDomainRoot(String fn) {
    return '$fn of a negative number is not a real number';
  }

  @override
  String errDomainPositive(String fn) {
    return '$fn needs a positive number';
  }

  @override
  String errDomainLog(String fn) {
    return '$fn needs positive numbers, base ≠ 1';
  }

  @override
  String errDomainUnit(String fn) {
    return '$fn needs a value from −1 to 1';
  }

  @override
  String errUndefined(String fn, String arg) {
    return '$fn($arg) is undefined';
  }

  @override
  String get errOverflow => 'Number too large';

  @override
  String errUnknown(String name) {
    return '“$name” is not defined';
  }

  @override
  String errFuncCall(String name) {
    return '“$name” needs an argument, e.g. $name(2)';
  }

  @override
  String errCircular(String chain) {
    return 'Circular definition: $chain';
  }

  @override
  String errArity(String fn) {
    return 'Wrong argument count for $fn';
  }

  @override
  String errInteger(String fn) {
    return '$fn needs integers';
  }

  @override
  String errRange(String fn) {
    return '$fn: out of range';
  }

  @override
  String errNonzero(String fn) {
    return '$fn must not be zero';
  }

  @override
  String errBase(String fn) {
    return '$fn: invalid base';
  }

  @override
  String errOrder(String fn) {
    return '$fn: k must not exceed n';
  }

  @override
  String errArgOther(String fn) {
    return '$fn: invalid argument';
  }

  @override
  String errReserved(String name) {
    return '“$name” is reserved';
  }

  @override
  String get errRecursion => 'Nesting too deep';

  @override
  String get errInputTooLong => 'Input too long';

  @override
  String get historyKindVariable => 'Variable';

  @override
  String get historyKindFunction => 'Function';

  @override
  String get functionOfX => 'Function of x';

  @override
  String previewDefinesVar(String name) {
    return 'Defines $name';
  }

  @override
  String previewDefinesFunc(String name) {
    return 'Defines $name(x)';
  }

  @override
  String snackOverrideVar(String name, String value) {
    return '“$name” updated (was $value)';
  }

  @override
  String snackOverrideFunc(String name) {
    return '“$name” updated';
  }

  @override
  String get actionUndo => 'Undo';

  @override
  String get tipSupExit => 'Use ▶ to leave the exponent.';

  @override
  String get actionCancel => 'Cancel';

  @override
  String get actionDelete => 'Delete';

  @override
  String get actionReset => 'Reset';

  @override
  String get discardTitle => 'Discard changes?';

  @override
  String get discardMessage =>
      'The changes to this definition have not been saved.';

  @override
  String get actionDiscard => 'Discard';

  @override
  String get actionKeepEditing => 'Keep editing';

  @override
  String get storeAsVariable => 'Save as variable';

  @override
  String get copyFullValue => 'Copy full value';

  @override
  String get storeAsInUse => 'in use';

  @override
  String snackSavedAs(String name) {
    return 'Saved “$name”';
  }

  @override
  String get libraryFunctions => 'Functions';

  @override
  String get libraryVariables => 'Variables';

  @override
  String get libraryNewFunction => 'New function';

  @override
  String get storeAsAllInUse =>
      'All names are in use. Picking one replaces it.';

  @override
  String get libraryNoFreeName =>
      'All names are in use. Delete a definition first.';

  @override
  String get libraryEmptyFunctions => 'No functions defined yet.';

  @override
  String get libraryEmptyVariables => 'No variables saved yet.';

  @override
  String get librarySettings => 'Settings';

  @override
  String get libraryClose => 'Close';

  @override
  String get libraryBack => 'Back';

  @override
  String libraryShow(String name) {
    return 'Show $name in graph';
  }

  @override
  String libraryHide(String name) {
    return 'Hide $name from graph';
  }

  @override
  String snackVarDeleted(String name) {
    return 'Deleted “$name”';
  }

  @override
  String snackFuncDeleted(String name) {
    return 'Deleted “$name(x)”';
  }

  @override
  String get storageProblemNotice =>
      'Saved data could not be loaded and is left untouched. Changes are not kept.';

  @override
  String get storageIncompleteNotice =>
      'Some saved entries could not be read and were left out. A copy of the file was kept.';

  @override
  String get storageWriteFailedNotice =>
      'Changes could not be saved. They are lost when the app closes.';

  @override
  String get snackHistoryCleared => 'History cleared';

  @override
  String varUpdated(String when) {
    return 'Updated $when';
  }

  @override
  String get detailNewFunction => 'New function';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get settingsAppearance => 'Appearance';

  @override
  String get settingsNumbers => 'Numbers';

  @override
  String get settingsCalc => 'Calculation';

  @override
  String get settingsInteraction => 'Interaction';

  @override
  String get settingsData => 'Data';

  @override
  String get settingsInfo => 'Info';

  @override
  String get themeSystem => 'System';

  @override
  String get themeLight => 'Light';

  @override
  String get themeDark => 'Dark';

  @override
  String get themeSystemDefault => 'System default';

  @override
  String get appearanceChoiceMessage =>
      'Choose how Vertex looks. You can change this later in the settings.';

  @override
  String get actionContinue => 'Continue';

  @override
  String get settingsFormat => 'Format';

  @override
  String get formatAuto => 'Auto';

  @override
  String get formatFix => 'Fix';

  @override
  String get formatSci => 'Sci';

  @override
  String get formatEng => 'Eng';

  @override
  String get settingsDigits => 'Digits';

  @override
  String get settingsDigitsFix => 'Decimal places';

  @override
  String get settingsDigitsSci => 'Significant digits';

  @override
  String get settingsDigitsHint => 'Applies to Fix, Sci and Eng';

  @override
  String get settingsFractionsHint => 'Applies to the format Auto';

  @override
  String get settingsBaseHint =>
      'HEX, OCT and BIN results are only shown in the format Auto';

  @override
  String get settingsSeparator => 'Decimal separator';

  @override
  String get baseNotInteger => 'integers only';

  @override
  String get baseTooLong => 'too long';

  @override
  String get sepSystem => 'System';

  @override
  String get sepComma => 'Comma';

  @override
  String get sepPoint => 'Point';

  @override
  String get settingsGrouping => 'Digit grouping';

  @override
  String get settingsFractions => 'Prefer fractions';

  @override
  String get settingsAngleStart => 'Angle mode on launch';

  @override
  String get angleLast => 'Last used';

  @override
  String get settingsHaptics => 'Haptic feedback';

  @override
  String get settingsClearHistory => 'Clear history';

  @override
  String get settingsResetAll => 'Reset all data';

  @override
  String get resetTitle => 'Reset all data?';

  @override
  String get resetMessage =>
      'History, variables, functions and settings will be permanently deleted.';

  @override
  String get settingsAbout => 'About Vertex';

  @override
  String aboutVersion(String version) {
    return 'Version $version';
  }

  @override
  String get aboutLicenses => 'Licenses';

  @override
  String get aboutPrivacy => 'Privacy';

  @override
  String get privacySummary =>
      'Vertex does not collect personal data. There is no account, no advertising, no tracking and no analytics, and the app sends nothing to the developer or to third parties.';

  @override
  String get privacyLocalTitle => 'Data on your device';

  @override
  String privacyLocalBody(String platform) {
    String _temp0 = intl.Intl.selectLogic(platform, {
      'apple': 'iCloud',
      'other': 'Google',
    });
    return 'Vertex stores history, variables, functions and settings only on the device. They are deleted under Settings → Reset all data or when the app is uninstalled. Device backups, for example through $_temp0, may include this data; the operating system controls that.';
  }

  @override
  String privacyStoresTitle(String platform) {
    String _temp0 = intl.Intl.selectLogic(platform, {
      'apple': 'App Store',
      'other': 'Google Play',
    });
    return '$_temp0';
  }

  @override
  String privacyStoresBody(String platform) {
    String _temp0 = intl.Intl.selectLogic(platform, {
      'apple': 'The App Store',
      'other': 'Google Play',
    });
    return '$_temp0 is itself responsible for downloads, updates and ratings, and its privacy policy applies there. The developer only sees aggregated statistics there, such as download and crash counts.';
  }

  @override
  String get privacyContactTitle => 'Contact';

  @override
  String get privacyContactBody =>
      'Responsible: Maximilian Saulich. Please send privacy questions to:';

  @override
  String get privacyEmailCopied => 'Address copied';

  @override
  String get privacyUpdated => 'Last updated: December 2026';

  @override
  String libraryDetail(String name) {
    return 'Open details of $name';
  }

  @override
  String get graphAddFunction => 'Add function';

  @override
  String get graphEmptyList => 'No functions defined yet.';

  @override
  String get graphResetView => 'Reset view';

  @override
  String get graphOptions => 'Graph options';

  @override
  String get graphMenuGrid => 'Grid';

  @override
  String get graphMenuLabels => 'Axis labels';

  @override
  String get graphMenuRange => 'Custom range…';

  @override
  String get graphTooMany => 'At most 10 visible functions';

  @override
  String get graphNotDefined => 'Not defined in the visible range';

  @override
  String get graphDuplicate => 'Duplicate';

  @override
  String get graphEdit => 'Edit';

  @override
  String get graphShow => 'Show';

  @override
  String get graphHide => 'Hide';

  @override
  String get graphRangeTitle => 'Custom range';

  @override
  String get graphRangeXMin => 'x min';

  @override
  String get graphRangeXMax => 'x max';

  @override
  String get graphRangeYMin => 'y min';

  @override
  String get graphRangeYMax => 'y max';

  @override
  String get graphRangeInvalid => 'Min must be less than max';

  @override
  String get graphRangeLimits => 'Range is beyond the zoom limits';

  @override
  String get poiZero => 'Zero';

  @override
  String get poiMinimum => 'Minimum';

  @override
  String get poiMaximum => 'Maximum';

  @override
  String poiIntersection(String other) {
    return 'Intersection with $other';
  }

  @override
  String get poiYIntercept => 'y-intercept';

  @override
  String get pointCardCopy => 'Copy';

  @override
  String get pointCardEnter => 'Enter coordinates';

  @override
  String pointSheetTitle(String name) {
    return 'Point on $name';
  }

  @override
  String get pointSheetHint =>
      'Enter x or y. The other value follows from the curve.';

  @override
  String get pointSheetInvalid => 'Enter a number.';

  @override
  String get pointSheetNoY =>
      'The curve does not reach this y near the visible range.';

  @override
  String get pointCardInsert => 'Insert into calculation';

  @override
  String get pointCardInsertX => 'Insert x value';

  @override
  String get pointCardInsertY => 'Insert y value';

  @override
  String pointCardUndefined(String x) {
    return 'Not defined at x = $x';
  }

  @override
  String get copiedToast => 'Copied';

  @override
  String get graphFitAll => 'Fit all functions';

  @override
  String get graphTable => 'Table';

  @override
  String get tableTitle => 'Table of values';

  @override
  String get tableStart => 'Start';

  @override
  String get tableStep => 'Step';

  @override
  String get tableEarlier => '↑ Earlier values';

  @override
  String get tableStepZero => 'Step must not be 0';

  @override
  String get cardGraph => 'Graph ▸';

  @override
  String get cardTable => 'Table';

  @override
  String get speechFraction => 'fraction';

  @override
  String get speechPower => 'power';

  @override
  String get speechCube => 'cubed';

  @override
  String get speechToggleForm => 'fraction or decimal';

  @override
  String speechDefineFunc(String name) {
    return 'redefine $name';
  }

  @override
  String get baseChipHint => 'Tap: back to decimal';

  @override
  String get speechSquare => 'square';

  @override
  String get speechRoot => 'square root';

  @override
  String get speechNthRoot => 'nth root';

  @override
  String get speechAbs => 'absolute value';

  @override
  String get speechInverse => 'reciprocal';

  @override
  String get speechExpE => 'e to the power of';

  @override
  String get speechExp10 => '10 to the power of';

  @override
  String get speechSciExp => 'times 10 to the';

  @override
  String get speechLParen => 'open parenthesis';

  @override
  String get speechRParen => 'close parenthesis';

  @override
  String get speechEquals => 'equals';

  @override
  String get speechDone => 'done';

  @override
  String get speechClear => 'clear all';

  @override
  String get speechShift => 'shift';

  @override
  String speechWithShift(String primary, String secondary) {
    return '$primary, shift: $secondary';
  }

  @override
  String get speechAns => 'last answer';

  @override
  String get speechRecall => 'recall';

  @override
  String get speechBackspace => 'delete';

  @override
  String get speechLeft => 'move cursor left';

  @override
  String get speechRight => 'move cursor right';

  @override
  String get speechAssign => 'define';

  @override
  String get speechDegree => 'degrees';

  @override
  String get speechPercent => 'percent';

  @override
  String get speechFactorial => 'factorial';

  @override
  String get speechStore => 'store';

  @override
  String get speechUndo => 'undo';

  @override
  String get speechTabMore => 'more';

  @override
  String get speechClose => 'close';

  @override
  String graphSumZeros(String values) {
    return 'zeros at $values';
  }

  @override
  String graphSumZeroOne(String value) {
    return 'zero at $value';
  }

  @override
  String graphSumMin(String value) {
    return 'minimum at $value';
  }

  @override
  String graphSumMax(String value) {
    return 'maximum at $value';
  }

  @override
  String graphSumInter(String other, String values) {
    return 'intersections with $other at $values';
  }

  @override
  String graphSumInterOne(String other, String value) {
    return 'intersection with $other at $value';
  }

  @override
  String graphSumY(String value) {
    return 'y-intercept at $value';
  }

  @override
  String get graphSumAnd => 'and';

  @override
  String get graphSumNone => 'No functions';

  @override
  String get keypadTabStd => 'Basic';

  @override
  String get keypadTabSys => 'Bases';

  @override
  String get speechTabStd => 'basic';

  @override
  String get speechTabSys => 'number systems';

  @override
  String get speechBase2 => 'binary';

  @override
  String get speechBase8 => 'octal';

  @override
  String get speechBase10 => 'decimal';

  @override
  String get speechBase16 => 'hexadecimal';

  @override
  String get constTitle => 'Constants';

  @override
  String get historyTitle => 'History';

  @override
  String get historyShow => 'Show history';

  @override
  String get historyHide => 'Hide history';

  @override
  String get speechMixedFraction => 'mixed fraction';

  @override
  String get speechCloseAllParens => 'close all enclosing parentheses';

  @override
  String get speechToggleSign => 'change sign';

  @override
  String get speechEngineering => 'toggle engineering notation';

  @override
  String get mathConstTitle => 'Mathematical constants';

  @override
  String get mathConstPi => 'Circle constant';

  @override
  String get mathConstE => 'Euler’s number';

  @override
  String get mathConstTau => 'Full turn (2π)';

  @override
  String get mathConstPhi => 'Golden ratio';

  @override
  String mathConstRoot(int n) {
    return 'Square root of $n';
  }

  @override
  String mathConstLog(int n) {
    return 'Natural logarithm of $n';
  }

  @override
  String get speechRedoHint => 'redo';

  @override
  String get speechEmptyInput => 'input, empty';

  @override
  String get pickerStoreTitle => 'Store in';

  @override
  String get pickerRecallTitle => 'Recall';

  @override
  String speechLetterDefined(String name) {
    return '$name, defined';
  }
}
