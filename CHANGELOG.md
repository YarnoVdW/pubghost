## Unreleased
 - Added `--format json` and `--output <file>` to export results, e.g. for dashboards or CI tools.
 - Added `analyzeUnusedDependencies`, `analyzeUnusedWidgets` and `analyzeUnusedIntlKeys`, which return structured results instead of printing.
 - Clarified in the README that any localization class name is supported.

## 1.1.0
 - Fixed a bug where Json keys where wrongfully detected.
 - Added line numbers to output.

## 1.0.8-beta.0
 - Added support for json translations.
 - Added args package for better cli.
 - Ignore comments when scanning files.

## 1.0.7
- Added the ability to chain arguments.
- Added pattern-based ignoring for classes via `ignore_classes` in `pubspec.yaml` (supports exact matches and regex patterns).
- Updated args: (-d (--deps), -t (--intl), -c (--widgets)).

## 1.0.6
- Added the ability to ignore certain dependencies

## 1.0.5
- Fixed a small issue where scanner was also finding translations from dependencies.

## 1.0.4
- Lowered min sdk to >3.0.0 < 4.0.0

## 1.0.3
- Updated pub description.

## 1.0.2
- Added scanning for unused tranlations.
- Updated README.md.

## 1.0.1
- Made test version.
- Added scanning for unused classes.
## 1.0.0

- Initial version.
