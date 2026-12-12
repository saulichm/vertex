import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'src/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[Locale('en')];

  /// App name
  ///
  /// In en, this message translates to:
  /// **'Vertex'**
  String get appTitle;

  /// Top-bar segment: calculator area
  ///
  /// In en, this message translates to:
  /// **'Calculator'**
  String get tabCalculator;

  /// Top-bar segment: graph area
  ///
  /// In en, this message translates to:
  /// **'Graph'**
  String get tabGraph;

  /// Angle mode chip: degrees
  ///
  /// In en, this message translates to:
  /// **'DEG'**
  String get angleDeg;

  /// Angle mode chip: radians
  ///
  /// In en, this message translates to:
  /// **'RAD'**
  String get angleRad;

  /// Top-bar button: opens the library sheet
  ///
  /// In en, this message translates to:
  /// **'Library'**
  String get library;

  /// Deck tab: more functions
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get keypadTabMore;

  /// Error: incomplete expression
  ///
  /// In en, this message translates to:
  /// **'Incomplete expression'**
  String get errIncomplete;

  /// Error: unexpected token without details
  ///
  /// In en, this message translates to:
  /// **'Unexpected input'**
  String get errUnexpected;

  /// Error: unexpected token
  ///
  /// In en, this message translates to:
  /// **'Unexpected: “{found}”'**
  String errUnexpectedFound(String found);

  /// Error: invalid definition side
  ///
  /// In en, this message translates to:
  /// **'Left side must be a name or f(x)'**
  String get errDefLhs;

  /// Error: parameter not named x
  ///
  /// In en, this message translates to:
  /// **'The parameter must be named x'**
  String get errDefParam;

  /// Error: reserved names in definition body
  ///
  /// In en, this message translates to:
  /// **'Body contains reserved names'**
  String get errDefBody;

  /// Error: division by zero
  ///
  /// In en, this message translates to:
  /// **'Division by zero'**
  String get errDivZero;

  /// Error: domain violated
  ///
  /// In en, this message translates to:
  /// **'{fn} is not defined here'**
  String errDomain(String fn);

  /// Error: even root of a negative number
  ///
  /// In en, this message translates to:
  /// **'{fn} of a negative number is not a real number'**
  String errDomainRoot(String fn);

  /// Error: natural logarithm of zero or a negative number
  ///
  /// In en, this message translates to:
  /// **'{fn} needs a positive number'**
  String errDomainPositive(String fn);

  /// Error: logarithm with a non-positive argument or an invalid base
  ///
  /// In en, this message translates to:
  /// **'{fn} needs positive numbers, base ≠ 1'**
  String errDomainLog(String fn);

  /// Error: arcsine or arccosine outside −1…1
  ///
  /// In en, this message translates to:
  /// **'{fn} needs a value from −1 to 1'**
  String errDomainUnit(String fn);

  /// Error: point not defined
  ///
  /// In en, this message translates to:
  /// **'{fn}({arg}) is undefined'**
  String errUndefined(String fn, String arg);

  /// Error: overflow
  ///
  /// In en, this message translates to:
  /// **'Number too large'**
  String get errOverflow;

  /// Error: unknown name
  ///
  /// In en, this message translates to:
  /// **'“{name}” is not defined'**
  String errUnknown(String name);

  /// Error: function used without call
  ///
  /// In en, this message translates to:
  /// **'“{name}” needs an argument, e.g. {name}(2)'**
  String errFuncCall(String name);

  /// Error: circular definition
  ///
  /// In en, this message translates to:
  /// **'Circular definition: {chain}'**
  String errCircular(String chain);

  /// Error: wrong argument count
  ///
  /// In en, this message translates to:
  /// **'Wrong argument count for {fn}'**
  String errArity(String fn);

  /// Error: not an integer
  ///
  /// In en, this message translates to:
  /// **'{fn} needs integers'**
  String errInteger(String fn);

  /// Error: argument out of range
  ///
  /// In en, this message translates to:
  /// **'{fn}: out of range'**
  String errRange(String fn);

  /// Error: argument must not be zero
  ///
  /// In en, this message translates to:
  /// **'{fn} must not be zero'**
  String errNonzero(String fn);

  /// Error: invalid logarithm base
  ///
  /// In en, this message translates to:
  /// **'{fn}: invalid base'**
  String errBase(String fn);

  /// Error: k greater than n
  ///
  /// In en, this message translates to:
  /// **'{fn}: k must not exceed n'**
  String errOrder(String fn);

  /// Error: invalid argument (collective text)
  ///
  /// In en, this message translates to:
  /// **'{fn}: invalid argument'**
  String errArgOther(String fn);

  /// Error: reserved definition name
  ///
  /// In en, this message translates to:
  /// **'“{name}” is reserved'**
  String errReserved(String name);

  /// Error: recursion depth exceeded
  ///
  /// In en, this message translates to:
  /// **'Nesting too deep'**
  String get errRecursion;

  /// Error: pasted text exceeds the length limit
  ///
  /// In en, this message translates to:
  /// **'Input too long'**
  String get errInputTooLong;

  /// History: label for variable definition
  ///
  /// In en, this message translates to:
  /// **'Variable'**
  String get historyKindVariable;

  /// History: label for function definition
  ///
  /// In en, this message translates to:
  /// **'Function'**
  String get historyKindFunction;

  /// History/preview: expression with free x
  ///
  /// In en, this message translates to:
  /// **'Function of x'**
  String get functionOfX;

  /// Preview: variable definition
  ///
  /// In en, this message translates to:
  /// **'Defines {name}'**
  String previewDefinesVar(String name);

  /// Preview: function definition
  ///
  /// In en, this message translates to:
  /// **'Defines {name}(x)'**
  String previewDefinesFunc(String name);

  /// Snackbar: variable overwritten
  ///
  /// In en, this message translates to:
  /// **'“{name}” updated (was {value})'**
  String snackOverrideVar(String name, String value);

  /// Snackbar: function overwritten
  ///
  /// In en, this message translates to:
  /// **'“{name}” updated'**
  String snackOverrideFunc(String name);

  /// Snackbar action: revert change
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get actionUndo;

  /// Tip: leave exponent with cursor key
  ///
  /// In en, this message translates to:
  /// **'Use ▶ to leave the exponent.'**
  String get tipSupExit;

  /// General: cancel
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get actionCancel;

  /// General: delete
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get actionDelete;

  /// Dialog: confirm reset
  ///
  /// In en, this message translates to:
  /// **'Reset'**
  String get actionReset;

  /// Dialog: leaving the definition detail with unsaved changes
  ///
  /// In en, this message translates to:
  /// **'Discard changes?'**
  String get discardTitle;

  /// Dialog: message for discarding unsaved changes
  ///
  /// In en, this message translates to:
  /// **'The changes to this definition have not been saved.'**
  String get discardMessage;

  /// Dialog: discard the unsaved changes
  ///
  /// In en, this message translates to:
  /// **'Discard'**
  String get actionDiscard;

  /// Dialog: stay in the definition detail
  ///
  /// In en, this message translates to:
  /// **'Keep editing'**
  String get actionKeepEditing;

  /// UC7: menu entry and title
  ///
  /// In en, this message translates to:
  /// **'Save as variable'**
  String get storeAsVariable;

  /// Result menu: copy the result with all digits
  ///
  /// In en, this message translates to:
  /// **'Copy full value'**
  String get copyFullValue;

  /// UC7: spoken state of a letter that already names a definition
  ///
  /// In en, this message translates to:
  /// **'in use'**
  String get storeAsInUse;

  /// Snackbar: variable saved
  ///
  /// In en, this message translates to:
  /// **'Saved “{name}”'**
  String snackSavedAs(String name);

  /// Library: functions tab
  ///
  /// In en, this message translates to:
  /// **'Functions'**
  String get libraryFunctions;

  /// Library: variables tab
  ///
  /// In en, this message translates to:
  /// **'Variables'**
  String get libraryVariables;

  /// Library: create a new function
  ///
  /// In en, this message translates to:
  /// **'New function'**
  String get libraryNewFunction;

  /// Hint in the variable name picker when none of the 22 names is free
  ///
  /// In en, this message translates to:
  /// **'All names are in use. Picking one replaces it.'**
  String get storeAsAllInUse;

  /// Library: New function, but every allowed name is taken
  ///
  /// In en, this message translates to:
  /// **'All names are in use. Delete a definition first.'**
  String get libraryNoFreeName;

  /// Library: empty text for functions
  ///
  /// In en, this message translates to:
  /// **'No functions defined yet.'**
  String get libraryEmptyFunctions;

  /// Library: empty text for variables
  ///
  /// In en, this message translates to:
  /// **'No variables saved yet.'**
  String get libraryEmptyVariables;

  /// Library: gear semantics
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get librarySettings;

  /// Library: close semantics
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get libraryClose;

  /// Library: back semantics
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get libraryBack;

  /// Library: show
  ///
  /// In en, this message translates to:
  /// **'Show {name} in graph'**
  String libraryShow(String name);

  /// Library: hide
  ///
  /// In en, this message translates to:
  /// **'Hide {name} from graph'**
  String libraryHide(String name);

  /// Snackbar: variable deleted
  ///
  /// In en, this message translates to:
  /// **'Deleted “{name}”'**
  String snackVarDeleted(String name);

  /// Snackbar: function deleted
  ///
  /// In en, this message translates to:
  /// **'Deleted “{name}(x)”'**
  String snackFuncDeleted(String name);

  /// Snackbar at launch: a stored file was unreadable or comes from a newer app version
  ///
  /// In en, this message translates to:
  /// **'Saved data could not be loaded and is left untouched. Changes are not kept.'**
  String get storageProblemNotice;

  /// Snackbar at launch: a stored file was loaded without some definitions or history entries that were damaged
  ///
  /// In en, this message translates to:
  /// **'Some saved entries could not be read and were left out. A copy of the file was kept.'**
  String get storageIncompleteNotice;

  /// Snackbar while the app runs: writing a stored file failed, for example because the storage is full
  ///
  /// In en, this message translates to:
  /// **'Changes could not be saved. They are lost when the app closes.'**
  String get storageWriteFailedNotice;

  /// Snackbar: history cleared
  ///
  /// In en, this message translates to:
  /// **'History cleared'**
  String get snackHistoryCleared;

  /// Library: time of change
  ///
  /// In en, this message translates to:
  /// **'Updated {when}'**
  String varUpdated(String when);

  /// Detail: title for a new function
  ///
  /// In en, this message translates to:
  /// **'New function'**
  String get detailNewFunction;

  /// Settings: title
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settingsTitle;

  /// Settings: appearance group
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get settingsAppearance;

  /// Settings: numbers group
  ///
  /// In en, this message translates to:
  /// **'Numbers'**
  String get settingsNumbers;

  /// Settings: calculation group
  ///
  /// In en, this message translates to:
  /// **'Calculation'**
  String get settingsCalc;

  /// Settings: interaction group
  ///
  /// In en, this message translates to:
  /// **'Interaction'**
  String get settingsInteraction;

  /// Settings: data group
  ///
  /// In en, this message translates to:
  /// **'Data'**
  String get settingsData;

  /// Settings: info group
  ///
  /// In en, this message translates to:
  /// **'Info'**
  String get settingsInfo;

  /// Settings: theme system
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get themeSystem;

  /// Settings: theme light
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get themeLight;

  /// Settings: theme dark
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get themeDark;

  /// First launch: follow the appearance of the system
  ///
  /// In en, this message translates to:
  /// **'System default'**
  String get themeSystemDefault;

  /// First launch: text above the appearance options
  ///
  /// In en, this message translates to:
  /// **'Choose how Vertex looks. You can change this later in the settings.'**
  String get appearanceChoiceMessage;

  /// First launch: confirm the chosen appearance
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get actionContinue;

  /// Settings: number format
  ///
  /// In en, this message translates to:
  /// **'Format'**
  String get settingsFormat;

  /// Settings: format Auto
  ///
  /// In en, this message translates to:
  /// **'Auto'**
  String get formatAuto;

  /// Settings: format Fix
  ///
  /// In en, this message translates to:
  /// **'Fix'**
  String get formatFix;

  /// Settings: format Sci
  ///
  /// In en, this message translates to:
  /// **'Sci'**
  String get formatSci;

  /// Settings: format Eng
  ///
  /// In en, this message translates to:
  /// **'Eng'**
  String get formatEng;

  /// Settings: number of digits
  ///
  /// In en, this message translates to:
  /// **'Digits'**
  String get settingsDigits;

  /// Settings: number of digits in the format Fix
  ///
  /// In en, this message translates to:
  /// **'Decimal places'**
  String get settingsDigitsFix;

  /// Settings: number of digits in the formats Sci and Eng
  ///
  /// In en, this message translates to:
  /// **'Significant digits'**
  String get settingsDigitsSci;

  /// Settings: why the digits are disabled in the format Auto
  ///
  /// In en, this message translates to:
  /// **'Applies to Fix, Sci and Eng'**
  String get settingsDigitsHint;

  /// Settings: why Prefer fractions is disabled in Fix, Sci and Eng
  ///
  /// In en, this message translates to:
  /// **'Applies to the format Auto'**
  String get settingsFractionsHint;

  /// Settings: a number system is active, but the format is not Auto
  ///
  /// In en, this message translates to:
  /// **'HEX, OCT and BIN results are only shown in the format Auto'**
  String get settingsBaseHint;

  /// Settings: decimal separator
  ///
  /// In en, this message translates to:
  /// **'Decimal separator'**
  String get settingsSeparator;

  /// Conversion: value is not an integer
  ///
  /// In en, this message translates to:
  /// **'integers only'**
  String get baseNotInteger;

  /// Conversion: binary representation too long
  ///
  /// In en, this message translates to:
  /// **'too long'**
  String get baseTooLong;

  /// Settings: separator system
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get sepSystem;

  /// Settings: separator comma
  ///
  /// In en, this message translates to:
  /// **'Comma'**
  String get sepComma;

  /// Settings: separator point
  ///
  /// In en, this message translates to:
  /// **'Point'**
  String get sepPoint;

  /// Settings: grouping
  ///
  /// In en, this message translates to:
  /// **'Digit grouping'**
  String get settingsGrouping;

  /// Settings: fractions
  ///
  /// In en, this message translates to:
  /// **'Prefer fractions'**
  String get settingsFractions;

  /// Settings: angle mode on launch
  ///
  /// In en, this message translates to:
  /// **'Angle mode on launch'**
  String get settingsAngleStart;

  /// Settings: last used
  ///
  /// In en, this message translates to:
  /// **'Last used'**
  String get angleLast;

  /// Settings: haptics
  ///
  /// In en, this message translates to:
  /// **'Haptic feedback'**
  String get settingsHaptics;

  /// Settings: clear history
  ///
  /// In en, this message translates to:
  /// **'Clear history'**
  String get settingsClearHistory;

  /// Settings: reset
  ///
  /// In en, this message translates to:
  /// **'Reset all data'**
  String get settingsResetAll;

  /// Dialog: reset title
  ///
  /// In en, this message translates to:
  /// **'Reset all data?'**
  String get resetTitle;

  /// Dialog: reset message
  ///
  /// In en, this message translates to:
  /// **'History, variables, functions and settings will be permanently deleted.'**
  String get resetMessage;

  /// Settings: about
  ///
  /// In en, this message translates to:
  /// **'About Vertex'**
  String get settingsAbout;

  /// About: version
  ///
  /// In en, this message translates to:
  /// **'Version {version}'**
  String aboutVersion(String version);

  /// About: licenses
  ///
  /// In en, this message translates to:
  /// **'Licenses'**
  String get aboutLicenses;

  /// About: privacy
  ///
  /// In en, this message translates to:
  /// **'Privacy'**
  String get aboutPrivacy;

  /// Privacy: summary
  ///
  /// In en, this message translates to:
  /// **'Vertex does not collect personal data. There is no account, no advertising, no tracking and no analytics, and the app sends nothing to the developer or to third parties.'**
  String get privacySummary;

  /// Privacy: heading for local data
  ///
  /// In en, this message translates to:
  /// **'Data on your device'**
  String get privacyLocalTitle;

  /// Privacy: local data
  ///
  /// In en, this message translates to:
  /// **'Vertex stores history, variables, functions and settings only on the device. They are deleted under Settings → Reset all data or when the app is uninstalled. Device backups, for example through {platform, select, apple{iCloud} other{Google}}, may include this data; the operating system controls that.'**
  String privacyLocalBody(String platform);

  /// Privacy: heading for stores
  ///
  /// In en, this message translates to:
  /// **'{platform, select, apple{App Store} other{Google Play}}'**
  String privacyStoresTitle(String platform);

  /// Privacy: stores
  ///
  /// In en, this message translates to:
  /// **'{platform, select, apple{The App Store} other{Google Play}} is itself responsible for downloads, updates and ratings, and its privacy policy applies there. The developer only sees aggregated statistics there, such as download and crash counts.'**
  String privacyStoresBody(String platform);

  /// Privacy: heading for contact
  ///
  /// In en, this message translates to:
  /// **'Contact'**
  String get privacyContactTitle;

  /// Privacy: contact, followed by the email address
  ///
  /// In en, this message translates to:
  /// **'Responsible: Maximilian Saulich. Please send privacy questions to:'**
  String get privacyContactBody;

  /// Privacy: email address was copied
  ///
  /// In en, this message translates to:
  /// **'Address copied'**
  String get privacyEmailCopied;

  /// Privacy: date of this version
  ///
  /// In en, this message translates to:
  /// **'Last updated: December 2026'**
  String get privacyUpdated;

  /// Library: open detail
  ///
  /// In en, this message translates to:
  /// **'Open details of {name}'**
  String libraryDetail(String name);

  /// Graph: add function
  ///
  /// In en, this message translates to:
  /// **'Add function'**
  String get graphAddFunction;

  /// Graph: empty function list
  ///
  /// In en, this message translates to:
  /// **'No functions defined yet.'**
  String get graphEmptyList;

  /// Graph: reset view (⌂)
  ///
  /// In en, this message translates to:
  /// **'Reset view'**
  String get graphResetView;

  /// Graph: options menu (⋯)
  ///
  /// In en, this message translates to:
  /// **'Graph options'**
  String get graphOptions;

  /// Graph: menu: toggle grid
  ///
  /// In en, this message translates to:
  /// **'Grid'**
  String get graphMenuGrid;

  /// Graph: menu: toggle axis labels
  ///
  /// In en, this message translates to:
  /// **'Axis labels'**
  String get graphMenuLabels;

  /// Graph: menu: custom range
  ///
  /// In en, this message translates to:
  /// **'Custom range…'**
  String get graphMenuRange;

  /// Graph: hint: maximum reached
  ///
  /// In en, this message translates to:
  /// **'At most 10 visible functions'**
  String get graphTooMany;

  /// Graph: row hint: undefined
  ///
  /// In en, this message translates to:
  /// **'Not defined in the visible range'**
  String get graphNotDefined;

  /// Graph: row menu: duplicate
  ///
  /// In en, this message translates to:
  /// **'Duplicate'**
  String get graphDuplicate;

  /// Graph: row menu: edit
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get graphEdit;

  /// Graph: row menu: show
  ///
  /// In en, this message translates to:
  /// **'Show'**
  String get graphShow;

  /// Graph: row menu: hide
  ///
  /// In en, this message translates to:
  /// **'Hide'**
  String get graphHide;

  /// Graph: custom range title
  ///
  /// In en, this message translates to:
  /// **'Custom range'**
  String get graphRangeTitle;

  /// Graph: range x minimum
  ///
  /// In en, this message translates to:
  /// **'x min'**
  String get graphRangeXMin;

  /// Graph: range x maximum
  ///
  /// In en, this message translates to:
  /// **'x max'**
  String get graphRangeXMax;

  /// Graph: range y minimum
  ///
  /// In en, this message translates to:
  /// **'y min'**
  String get graphRangeYMin;

  /// Graph: range y maximum
  ///
  /// In en, this message translates to:
  /// **'y max'**
  String get graphRangeYMax;

  /// Graph: range invalid
  ///
  /// In en, this message translates to:
  /// **'Min must be less than max'**
  String get graphRangeInvalid;

  /// Custom range: the entered range is too large or too small for the zoom limits
  ///
  /// In en, this message translates to:
  /// **'Range is beyond the zoom limits'**
  String get graphRangeLimits;

  /// POI: zero
  ///
  /// In en, this message translates to:
  /// **'Zero'**
  String get poiZero;

  /// POI: minimum
  ///
  /// In en, this message translates to:
  /// **'Minimum'**
  String get poiMinimum;

  /// POI: maximum
  ///
  /// In en, this message translates to:
  /// **'Maximum'**
  String get poiMaximum;

  /// POI: intersection
  ///
  /// In en, this message translates to:
  /// **'Intersection with {other}'**
  String poiIntersection(String other);

  /// POI: intercept
  ///
  /// In en, this message translates to:
  /// **'y-intercept'**
  String get poiYIntercept;

  /// Point card: copy
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get pointCardCopy;

  /// Point card: open the sheet to type x or y
  ///
  /// In en, this message translates to:
  /// **'Enter coordinates'**
  String get pointCardEnter;

  /// Point sheet: title with the function name
  ///
  /// In en, this message translates to:
  /// **'Point on {name}'**
  String pointSheetTitle(String name);

  /// Point sheet: what the two fields do
  ///
  /// In en, this message translates to:
  /// **'Enter x or y. The other value follows from the curve.'**
  String get pointSheetHint;

  /// Point sheet: the active field holds no number
  ///
  /// In en, this message translates to:
  /// **'Enter a number.'**
  String get pointSheetInvalid;

  /// Point sheet: no x found for the entered y
  ///
  /// In en, this message translates to:
  /// **'The curve does not reach this y near the visible range.'**
  String get pointSheetNoY;

  /// Point card: insert
  ///
  /// In en, this message translates to:
  /// **'Insert into calculation'**
  String get pointCardInsert;

  /// Point card: choose x
  ///
  /// In en, this message translates to:
  /// **'Insert x value'**
  String get pointCardInsertX;

  /// Point card: choose y
  ///
  /// In en, this message translates to:
  /// **'Insert y value'**
  String get pointCardInsertY;

  /// Point card: undefined
  ///
  /// In en, this message translates to:
  /// **'Not defined at x = {x}'**
  String pointCardUndefined(String x);

  /// Toast: copied
  ///
  /// In en, this message translates to:
  /// **'Copied'**
  String get copiedToast;

  /// Graph: fit all
  ///
  /// In en, this message translates to:
  /// **'Fit all functions'**
  String get graphFitAll;

  /// Graph: table
  ///
  /// In en, this message translates to:
  /// **'Table'**
  String get graphTable;

  /// Table: title
  ///
  /// In en, this message translates to:
  /// **'Table of values'**
  String get tableTitle;

  /// Table: start
  ///
  /// In en, this message translates to:
  /// **'Start'**
  String get tableStart;

  /// Table: step
  ///
  /// In en, this message translates to:
  /// **'Step'**
  String get tableStep;

  /// Table: earlier
  ///
  /// In en, this message translates to:
  /// **'↑ Earlier values'**
  String get tableEarlier;

  /// Table of values: hint shown instead of the rows when the step is 0 or empty
  ///
  /// In en, this message translates to:
  /// **'Step must not be 0'**
  String get tableStepZero;

  /// Function card: graph
  ///
  /// In en, this message translates to:
  /// **'Graph ▸'**
  String get cardGraph;

  /// Function card: table
  ///
  /// In en, this message translates to:
  /// **'Table'**
  String get cardTable;

  /// Speech label: speechFraction
  ///
  /// In en, this message translates to:
  /// **'fraction'**
  String get speechFraction;

  /// Speech label: speechPower
  ///
  /// In en, this message translates to:
  /// **'power'**
  String get speechPower;

  /// Speech label: x³
  ///
  /// In en, this message translates to:
  /// **'cubed'**
  String get speechCube;

  /// Speech label: S⇔D
  ///
  /// In en, this message translates to:
  /// **'fraction or decimal'**
  String get speechToggleForm;

  /// Speech label: f(x) ≔
  ///
  /// In en, this message translates to:
  /// **'redefine {name}'**
  String speechDefineFunc(String name);

  /// Number system chip: hint
  ///
  /// In en, this message translates to:
  /// **'Tap: back to decimal'**
  String get baseChipHint;

  /// Speech label: speechSquare
  ///
  /// In en, this message translates to:
  /// **'square'**
  String get speechSquare;

  /// Speech label: speechRoot
  ///
  /// In en, this message translates to:
  /// **'square root'**
  String get speechRoot;

  /// Speech label: speechNthRoot
  ///
  /// In en, this message translates to:
  /// **'nth root'**
  String get speechNthRoot;

  /// Speech label: speechAbs
  ///
  /// In en, this message translates to:
  /// **'absolute value'**
  String get speechAbs;

  /// Speech label: speechInverse
  ///
  /// In en, this message translates to:
  /// **'reciprocal'**
  String get speechInverse;

  /// Speech label: speechExpE
  ///
  /// In en, this message translates to:
  /// **'e to the power of'**
  String get speechExpE;

  /// Speech label: speechExp10
  ///
  /// In en, this message translates to:
  /// **'10 to the power of'**
  String get speechExp10;

  /// Speech label: speechSciExp
  ///
  /// In en, this message translates to:
  /// **'times 10 to the'**
  String get speechSciExp;

  /// Speech label: speechLParen
  ///
  /// In en, this message translates to:
  /// **'open parenthesis'**
  String get speechLParen;

  /// Speech label: speechRParen
  ///
  /// In en, this message translates to:
  /// **'close parenthesis'**
  String get speechRParen;

  /// Speech label: speechEquals
  ///
  /// In en, this message translates to:
  /// **'equals'**
  String get speechEquals;

  /// Speech label: speechDone
  ///
  /// In en, this message translates to:
  /// **'done'**
  String get speechDone;

  /// Speech label: speechClear
  ///
  /// In en, this message translates to:
  /// **'clear all'**
  String get speechClear;

  /// Speech label: SHIFT key (second function)
  ///
  /// In en, this message translates to:
  /// **'shift'**
  String get speechShift;

  /// Speech label: key with a second function
  ///
  /// In en, this message translates to:
  /// **'{primary}, shift: {secondary}'**
  String speechWithShift(String primary, String secondary);

  /// Speech label: Ans key (last result)
  ///
  /// In en, this message translates to:
  /// **'last answer'**
  String get speechAns;

  /// Speech label: RCL (recall a variable)
  ///
  /// In en, this message translates to:
  /// **'recall'**
  String get speechRecall;

  /// Speech label: speechBackspace
  ///
  /// In en, this message translates to:
  /// **'delete'**
  String get speechBackspace;

  /// Speech label: speechLeft
  ///
  /// In en, this message translates to:
  /// **'move cursor left'**
  String get speechLeft;

  /// Speech label: speechRight
  ///
  /// In en, this message translates to:
  /// **'move cursor right'**
  String get speechRight;

  /// Speech label: speechAssign
  ///
  /// In en, this message translates to:
  /// **'define'**
  String get speechAssign;

  /// Speech label: speechDegree
  ///
  /// In en, this message translates to:
  /// **'degrees'**
  String get speechDegree;

  /// Speech label: speechPercent
  ///
  /// In en, this message translates to:
  /// **'percent'**
  String get speechPercent;

  /// Speech label: speechFactorial
  ///
  /// In en, this message translates to:
  /// **'factorial'**
  String get speechFactorial;

  /// Speech label: speechStore
  ///
  /// In en, this message translates to:
  /// **'store'**
  String get speechStore;

  /// Speech label: speechUndo
  ///
  /// In en, this message translates to:
  /// **'undo'**
  String get speechUndo;

  /// Speech label: speechTabMore
  ///
  /// In en, this message translates to:
  /// **'more'**
  String get speechTabMore;

  /// Speech label: speechClose
  ///
  /// In en, this message translates to:
  /// **'close'**
  String get speechClose;

  /// Graph summary: graphSumZeros
  ///
  /// In en, this message translates to:
  /// **'zeros at {values}'**
  String graphSumZeros(String values);

  /// Graph summary: graphSumZeroOne
  ///
  /// In en, this message translates to:
  /// **'zero at {value}'**
  String graphSumZeroOne(String value);

  /// Graph summary: graphSumMin
  ///
  /// In en, this message translates to:
  /// **'minimum at {value}'**
  String graphSumMin(String value);

  /// Graph summary: graphSumMax
  ///
  /// In en, this message translates to:
  /// **'maximum at {value}'**
  String graphSumMax(String value);

  /// Graph summary: graphSumInter
  ///
  /// In en, this message translates to:
  /// **'intersections with {other} at {values}'**
  String graphSumInter(String other, String values);

  /// Graph summary: graphSumInterOne
  ///
  /// In en, this message translates to:
  /// **'intersection with {other} at {value}'**
  String graphSumInterOne(String other, String value);

  /// Graph summary: graphSumY
  ///
  /// In en, this message translates to:
  /// **'y-intercept at {value}'**
  String graphSumY(String value);

  /// Graph summary: graphSumAnd
  ///
  /// In en, this message translates to:
  /// **'and'**
  String get graphSumAnd;

  /// Graph summary: graphSumNone
  ///
  /// In en, this message translates to:
  /// **'No functions'**
  String get graphSumNone;

  /// Deck tab: standard functions
  ///
  /// In en, this message translates to:
  /// **'Basic'**
  String get keypadTabStd;

  /// Deck tab: number systems
  ///
  /// In en, this message translates to:
  /// **'Bases'**
  String get keypadTabSys;

  /// Speech label: speechTabStd
  ///
  /// In en, this message translates to:
  /// **'basic'**
  String get speechTabStd;

  /// Speech label: speechTabSys
  ///
  /// In en, this message translates to:
  /// **'number systems'**
  String get speechTabSys;

  /// Speech label: speechBase2
  ///
  /// In en, this message translates to:
  /// **'binary'**
  String get speechBase2;

  /// Speech label: speechBase8
  ///
  /// In en, this message translates to:
  /// **'octal'**
  String get speechBase8;

  /// Speech label: speechBase10
  ///
  /// In en, this message translates to:
  /// **'decimal'**
  String get speechBase10;

  /// Speech label: speechBase16
  ///
  /// In en, this message translates to:
  /// **'hexadecimal'**
  String get speechBase16;

  /// Constants picker: title
  ///
  /// In en, this message translates to:
  /// **'Constants'**
  String get constTitle;

  /// History sheet: title
  ///
  /// In en, this message translates to:
  /// **'History'**
  String get historyTitle;

  /// History: show
  ///
  /// In en, this message translates to:
  /// **'Show history'**
  String get historyShow;

  /// History: hide
  ///
  /// In en, this message translates to:
  /// **'Hide history'**
  String get historyHide;

  /// Speech label: mixed fraction key
  ///
  /// In en, this message translates to:
  /// **'mixed fraction'**
  String get speechMixedFraction;

  /// Speech label: close all open parentheses
  ///
  /// In en, this message translates to:
  /// **'close all enclosing parentheses'**
  String get speechCloseAllParens;

  /// Speech label: change the sign (+/−)
  ///
  /// In en, this message translates to:
  /// **'change sign'**
  String get speechToggleSign;

  /// Speech label: toggle engineering notation of the result
  ///
  /// In en, this message translates to:
  /// **'toggle engineering notation'**
  String get speechEngineering;

  /// Constants picker: title of the mathematical constants
  ///
  /// In en, this message translates to:
  /// **'Mathematical constants'**
  String get mathConstTitle;

  /// Constants picker: name of π
  ///
  /// In en, this message translates to:
  /// **'Circle constant'**
  String get mathConstPi;

  /// Constants picker: name of e
  ///
  /// In en, this message translates to:
  /// **'Euler’s number'**
  String get mathConstE;

  /// Constants picker: name of τ
  ///
  /// In en, this message translates to:
  /// **'Full turn (2π)'**
  String get mathConstTau;

  /// Constants picker: name of φ
  ///
  /// In en, this message translates to:
  /// **'Golden ratio'**
  String get mathConstPhi;

  /// Constants picker: name of √n
  ///
  /// In en, this message translates to:
  /// **'Square root of {n}'**
  String mathConstRoot(int n);

  /// Constants picker: name of ln n
  ///
  /// In en, this message translates to:
  /// **'Natural logarithm of {n}'**
  String mathConstLog(int n);

  /// Speech label: long-press action of the undo key
  ///
  /// In en, this message translates to:
  /// **'redo'**
  String get speechRedoHint;

  /// Speech label: the empty input row
  ///
  /// In en, this message translates to:
  /// **'input, empty'**
  String get speechEmptyInput;

  /// Title of the letter picker in store mode (STO)
  ///
  /// In en, this message translates to:
  /// **'Store in'**
  String get pickerStoreTitle;

  /// Title of the letter picker in insert mode (RCL)
  ///
  /// In en, this message translates to:
  /// **'Recall'**
  String get pickerRecallTitle;

  /// Speech label: a letter in the picker that already has a definition
  ///
  /// In en, this message translates to:
  /// **'{name}, defined'**
  String speechLetterDefined(String name);
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
