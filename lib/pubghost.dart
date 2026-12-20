import 'dart:convert';
import 'dart:io';
import 'package:yaml/yaml.dart';

import 'src/report.dart';

export 'src/report.dart';

const packageName = 'pubghost';

Future<bool> _printText(Future<CheckResult> analysis) async {
  final result = await analysis;
  print(formatText(result));
  return result.passed;
}

/// Scans `pubspec.yaml` dependencies vs `lib/` imports, prints unused packages
/// and returns whether the check passed. See [analyzeUnusedDependencies].
Future<bool> checkUnusedDependencies() =>
    _printText(analyzeUnusedDependencies());

/// Scans `pubspec.yaml` dependencies vs `lib/` imports to find unused packages.
Future<CheckResult> analyzeUnusedDependencies() async {
  const check = CheckType.deps;
  final projectDir = Directory.current;

  final pubspecFile = File('${projectDir.path}/pubspec.yaml');
  if (!pubspecFile.existsSync()) {
    return const CheckResult.skipped(
        check, 'No pubspec.yaml found in current directory.',
        passed: false);
  }

  final yaml = loadYaml(pubspecFile.readAsStringSync());
  final deps = <String>[...?yaml['dependencies']?.keys];
  final devDeps = <String>[...?yaml['dev_dependencies']?.keys];

  if (deps.isEmpty && devDeps.isEmpty) {
    return const CheckResult.skipped(
        check, 'No dependencies found in pubspec.yaml.');
  }

  final ignoredDeps = yaml[packageName]?['ignore_dependencies'];

  final ignored = <String>{};
  if (ignoredDeps is YamlList) {
    for (final item in ignoredDeps) {
      if (item is String) ignored.add(item);
    }
  }
  deps.removeWhere((dep) => ignored.contains(dep));
  devDeps.removeWhere((dep) => ignored.contains(dep));

  final dartFiles = projectDir
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart'))
      .toList();

  final usedPackages = <String>{};
  final allDependencies = {...deps, ...devDeps}.toList();

  for (final file in dartFiles) {
    final content = await file.readAsString();
    for (final dep in allDependencies) {
      final importPattern = RegExp("import\\s+['\"]package:$dep/");
      if (importPattern.hasMatch(content)) {
        usedPackages.add(dep);
      }
    }
  }

  final unusedDeps = deps.where((d) => !usedPackages.contains(d)).toList()
    ..sort();
  final unusedDevDeps = devDeps.where((d) => !usedPackages.contains(d)).toList()
    ..sort();

  final unused = [
    for (final dep in unusedDeps) UnusedItem(dep, kind: 'dependency'),
    for (final dep in unusedDevDeps) UnusedItem(dep, kind: 'dev_dependency'),
  ];
  return CheckResult(check, passed: unused.isEmpty, unused: unused);
}

/// Scans your project’s `lib/` for class declarations, prints classes never
/// referenced elsewhere and returns whether the check passed.
/// See [analyzeUnusedWidgets].
Future<bool> checkUnusedWidgets() => _printText(analyzeUnusedWidgets());

/// Scans your project’s `lib/` for class declarations never referenced
/// elsewhere.
Future<CheckResult> analyzeUnusedWidgets() async {
  const check = CheckType.widgets;
  final projectDir = Directory.current;
  final pubspecFile = File('${projectDir.path}/pubspec.yaml');
  final ignoredExactClasses = <String>{};
  final ignoredPatterns = <RegExp>[];

  if (!pubspecFile.existsSync()) {
    return const CheckResult.skipped(
        check, 'No pubspec.yaml found in current directory.',
        passed: false);
  }

  if (pubspecFile.existsSync()) {
    final yaml = loadYaml(pubspecFile.readAsStringSync());
    final ignoredFromConfig = yaml[packageName]?['ignore_classes'];

    if (ignoredFromConfig is YamlList) {
      for (final ignored in ignoredFromConfig) {
        if (ignored is String) {
          if (_isRegexPattern(ignored)) {
            try {
              ignoredPatterns.add(RegExp(ignored));
            } catch (e) {
              ignoredExactClasses.add(ignored);
            }
          } else {
            ignoredExactClasses.add(ignored);
          }
        }
      }
    }
  }

  final dartFiles = Directory('${projectDir.path}/lib')
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart'))
      .toList();

  final definedClasses = <String, ({String filePath, int line, int column})>{};
  final allContent = <String, String>{};

  for (final file in dartFiles) {
    final content = await file.readAsString();
    allContent[file.path] = content;

    final strippedContent = _stripComments(content);

    final classPattern = RegExp(r'class\s+(\w+)');
    final matches = classPattern.allMatches(strippedContent);
    for (final match in matches) {
      final className = match.group(1)!;
      if (!className.startsWith('_')) {
        final nameStart = match.start + match.group(0)!.indexOf(className);
        final lineStart = strippedContent.lastIndexOf('\n', nameStart) + 1;
        final line =
            '\n'.allMatches(strippedContent.substring(0, nameStart)).length + 1;
        final column = nameStart - lineStart + 1;
        definedClasses[className] =
            (filePath: file.path, line: line, column: column);
      }
    }
  }

  if (definedClasses.isEmpty) {
    return const CheckResult.skipped(check, 'No classes found in the project.');
  }

  final usedClasses = <String>{};
  final combinedContent = allContent.values.join('\n');

  for (final className in definedClasses.keys) {
    final classDefinitionPattern = RegExp(r'class\s+' + className + r'\b');
    final contentWithoutDefinition = combinedContent.replaceAll(
      classDefinitionPattern,
      '',
    );

    final patterns = [
      RegExp('\\b$className\\b'),
      RegExp('<$className>'),
      RegExp('$className\\('),
      RegExp('extends\\s+$className\\b'),
      RegExp('implements\\s+$className\\b'),
      RegExp('with\\s+$className\\b'),
    ];

    for (final pattern in patterns) {
      if (pattern.hasMatch(contentWithoutDefinition)) {
        usedClasses.add(className);
        break;
      }
    }
  }

  final unusedClasses = definedClasses.keys.where((className) {
    if (usedClasses.contains(className)) return false;

    if (ignoredExactClasses.contains(className)) return false;

    for (final pattern in ignoredPatterns) {
      if (pattern.hasMatch(className)) return false;
    }

    return true;
  }).toList();

  final unused = unusedClasses.map((className) {
    final location = definedClasses[className]!;
    final relativePath = location.filePath
        .replaceFirst(projectDir.path, '')
        .replaceFirst('/', '');
    return UnusedItem(className,
        file: relativePath, line: location.line, column: location.column);
  }).toList();
  return CheckResult(check, passed: unused.isEmpty, unused: unused);
}

/// Strips comments from the given code, preserving line breaks inside
/// removed block comments so line numbers of the remaining code stay
/// accurate.
String _stripComments(String code) {
  final blockComments = RegExp(r'/\*[\s\S]*?\*/');
  final lineComments = RegExp(r'//.*$', multiLine: true);
  final withoutBlockComments = code.replaceAllMapped(
    blockComments,
    (match) => '\n' * '\n'.allMatches(match.group(0)!).length,
  );
  return withoutBlockComments.replaceAll(lineComments, '');
}

/// Scans keys from `.arb`/`.json` translation files, prints keys not
/// referenced in code and returns whether the check passed.
/// See [analyzeUnusedIntlKeys].
Future<bool> checkUnusedIntlKeys() => _printText(analyzeUnusedIntlKeys());

/// Scans keys from `.arb`/`.json` translation files that are not referenced
/// in code via member access (e.g. `S.of(context).keyName`,
/// `context.l10n.keyName`) or a translation accessor (e.g. `'keyName'.tr`).
Future<CheckResult> analyzeUnusedIntlKeys() async {
  const check = CheckType.intl;
  final projectDir = Directory.current;
  final pubspecFile = File('${projectDir.path}/pubspec.yaml');

  String? jsonPath;
  String? jsonTranslationAccessor;

  if (pubspecFile.existsSync()) {
    final yaml = loadYaml(pubspecFile.readAsStringSync());
    jsonPath = yaml[packageName]?['json_intl_path'] as String?;
    jsonTranslationAccessor =
        yaml[packageName]?['translation_accessor'] as String?;
  }

  final arbFiles = Directory('${projectDir.path}/lib')
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('.arb'))
      .toList();

  final jsonFiles = [];
  if (jsonPath != null) {
    final jsonDir = Directory(
        jsonPath.startsWith('/') ? jsonPath : '${projectDir.path}/$jsonPath');
    if (jsonDir.existsSync()) {
      jsonFiles.addAll(jsonDir
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.json'))
          .toList());
    }
  }

  if (arbFiles.isEmpty && jsonPath == null) {
    return const CheckResult.skipped(
        check, 'No translation files found. Skipping intl key check.');
  }

  if (jsonFiles.isEmpty && jsonPath != null) {
    return const CheckResult.skipped(
        check, 'No JSON files found. Skipping intl key check.');
  }

  final allKeys = <String>{};
  for (final file in arbFiles) {
    try {
      final content = await file.readAsString();
      final Map<String, dynamic> data =
          jsonDecode(content) as Map<String, dynamic>;
      for (final key in data.keys) {
        if (!key.startsWith('@')) {
          allKeys.add(key);
        }
      }
    } catch (_) {}
  }

  for (final file in jsonFiles) {
    try {
      final content = await file.readAsString();
      final Map<String, dynamic> data =
          jsonDecode(content) as Map<String, dynamic>;
      _extractKeysFromJson(data, allKeys);
    } catch (_) {}
  }

  if (allKeys.isEmpty) {
    return const CheckResult.skipped(
        check, 'No intl keys found in ARB or JSON files.');
  }

  final dartFiles = projectDir
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart'))
      .where((f) {
    final p = f.path;
    if (p.contains('/test/')) return false;
    if (p.contains('/.dart_tool/')) return false;
    if (p.contains('/build/')) return false;
    if (p.contains('/gen_l10n/')) return false;
    if (p.contains('/l10n/generated/')) return false;
    return true;
  }).toList();

  if (dartFiles.isEmpty) {
    return const CheckResult.skipped(
        check, 'No Dart files to scan for intl usage.');
  }

  final buffer = StringBuffer();
  for (final file in dartFiles) {
    try {
      buffer.writeln(await file.readAsString());
    } catch (_) {}
  }
  final code = buffer.toString();

  final usedKeys = <String>{};
  for (final key in allKeys) {
    final escapedKey = RegExp.escape(key);
    final patterns = [
      RegExp(
          '["\']$escapedKey["\']\\.tr|["\']$escapedKey["\']\\.$jsonTranslationAccessor'),
      RegExp('\\.$escapedKey(\\b|\\()'),
      RegExp('\\b(tr|translations|$jsonTranslationAccessor)\\.$escapedKey\\b'),
      RegExp('(translate|$jsonTranslationAccessor)\\(["\']$escapedKey["\']\\)'),
    ];
    for (final pattern in patterns) {
      if (pattern.hasMatch(code)) {
        usedKeys.add(key);
        break;
      }
    }
  }

  for (final key in allKeys) {
    if (usedKeys.contains(key)) continue;
    final childPrefix = '$key.';
    final hasUsedChild = allKeys.any(
        (other) => other.startsWith(childPrefix) && usedKeys.contains(other));
    if (hasUsedChild) {
      usedKeys.add(key);
    }
  }

  final unusedTranslations =
      allKeys.where((key) => !usedKeys.contains(key)).toList();

  final unused = [
    for (final key in unusedTranslations..sort()) UnusedItem(key),
  ];
  return CheckResult(check, passed: unused.isEmpty, unused: unused);
}

/// Checks if a string looks like a regex pattern.
bool _isRegexPattern(String s) {
  final regexChars = [
    '.*',
    '^',
    r'$',
    '+',
    '*',
    '?',
    '|',
    '(',
    ')',
    '[',
    ']',
    '{',
    '}',
    '\\'
  ];
  return regexChars.any((char) => s.contains(char));
}

void _extractKeysFromJson(Map<String, dynamic> json, Set<String> keys,
    {String prefix = ''}) {
  for (final entry in json.entries) {
    final key = entry.key;
    final value = entry.value;

    if (key.startsWith('@')) continue;

    final fullKey = prefix.isEmpty ? key : '$prefix.$key';

    if (value is Map<String, dynamic>) {
      _extractKeysFromJson(value, keys, prefix: fullKey);

      final allChildrenAreStrings = value.values.every((v) => v is String);
      if (allChildrenAreStrings && value.isNotEmpty) {
        keys.add(fullKey);
      }
    } else if (value is String) {
      keys.add(fullKey);
    }
  }
}
