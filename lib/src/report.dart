import 'dart:convert';

enum CheckType {
  deps,
  widgets,
  intl;

  String get id => name;
}

class UnusedItem {
  final String name;

  /// Optional sub-category, e.g. `dependency` or `dev_dependency`.
  final String? kind;

  final String? file;
  final int? line;
  final int? column;

  const UnusedItem(this.name, {this.kind, this.file, this.line, this.column});

  Map<String, Object> toJson() => {
        'name': name,
        if (kind != null) 'kind': kind!,
        if (file != null) 'file': file!,
        if (line != null) 'line': line!,
        if (column != null) 'column': column!,
      };
}

class CheckResult {
  final CheckType check;
  final bool passed;
  final List<UnusedItem> unused;
  final String? message;

  const CheckResult(
    this.check, {
    required this.passed,
    this.unused = const [],
    this.message,
  });

  const CheckResult.skipped(this.check, this.message, {this.passed = true})
      : unused = const [];

  Map<String, Object> toJson() => {
        'passed': passed,
        if (message != null) 'message': message!,
        'unused': [for (final item in unused) item.toJson()],
      };
}

const reportSchemaVersion = 1;

String formatJson(List<CheckResult> results) {
  final report = {
    'schemaVersion': reportSchemaVersion,
    'passed': results.every((r) => r.passed),
    'checks': {for (final r in results) r.check.id: r.toJson()},
  };
  return const JsonEncoder.withIndent('  ').convert(report);
}

String formatText(CheckResult result) {
  final lines = <String>[];

  void section(String title, Iterable<UnusedItem> items) {
    final list = items.toList();
    if (list.isEmpty) return;
    lines.add('⚠️  $title (${list.length}):');
    for (final item in list) {
      final location = item.file == null
          ? ''
          : ' (${item.file}:${item.line}:${item.column})';
      lines.add(' - ${item.name}$location');
    }
  }

  if (result.message != null) {
    lines.add(result.message!);
  } else if (result.unused.isEmpty) {
    lines.add(switch (result.check) {
      CheckType.deps => '✅ All packages are used.',
      CheckType.widgets => '✅ All classes are used.',
      CheckType.intl => '✅ All intl keys are used.',
    });
  } else {
    switch (result.check) {
      case CheckType.deps:
        section('Unused dependencies',
            result.unused.where((i) => i.kind == 'dependency'));
        section('Unused dev_dependencies',
            result.unused.where((i) => i.kind == 'dev_dependency'));
      case CheckType.widgets:
        section('Unused classes', result.unused);
      case CheckType.intl:
        section('Unused intl keys', result.unused);
    }
  }

  return lines.join('\n');
}
