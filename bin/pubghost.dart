import 'dart:io';
import 'package:args/args.dart';
import 'package:pubghost/pubghost.dart' as pubghost;
import 'package:pubghost/spinner.dart';

void main(List<String> arguments) async {
  final parser = ArgParser()
    ..addFlag('deps',
        abbr: 'd', negatable: false, help: 'Check for unused dependencies')
    ..addFlag('widgets',
        abbr: 'c', negatable: false, help: 'Check for unused classes/widgets')
    ..addFlag('intl',
        abbr: 't',
        negatable: false,
        help: 'Check ARB intl keys not used in code')
    ..addOption('format',
        abbr: 'f',
        allowed: ['text', 'json'],
        help: 'Output format. Defaults to json when --output ends in .json, '
            'otherwise text.')
    ..addOption('output',
        abbr: 'o',
        valueHelp: 'file',
        help: 'Write the report to <file> instead of stdout.')
    ..addFlag('help',
        abbr: 'h', negatable: false, help: 'Show usage information');

  ArgResults argResults;
  try {
    argResults = parser.parse(arguments);
  } catch (e) {
    print('Error: $e\n');
    printUsage(parser);
    exit(1);
  }

  if (argResults['help'] as bool || argResults.arguments.isEmpty) {
    printUsage(parser);
    exit(0);
  }

  final checks = <String>[];
  if (argResults['deps'] as bool) checks.add('deps');
  if (argResults['widgets'] as bool) checks.add('widgets');
  if (argResults['intl'] as bool) checks.add('intl');

  if (checks.isEmpty) {
    printUsage(parser);
    exit(1);
  }

  final outputPath = argResults['output'] as String?;
  final format = argResults['format'] as String? ??
      (outputPath != null && outputPath.endsWith('.json') ? 'json' : 'text');

  // Plain terminal output: print each check's results as soon as it finishes.
  final streamText = format == 'text' && outputPath == null;
  final showSpinner = streamText || stderr.hasTerminal;

  final results = <pubghost.CheckResult>[];

  for (final check in checks) {
    final (label, analyze) = switch (check) {
      'deps' => (
          'Checking unused dependencies...',
          pubghost.analyzeUnusedDependencies
        ),
      'widgets' => (
          'Checking unused classes...',
          pubghost.analyzeUnusedWidgets
        ),
      _ => ('Checking unused translations...', pubghost.analyzeUnusedIntlKeys),
    };

    final spinner = showSpinner
        ? Spinner(label,
            sink: streamText ? stdout : stderr, clearOnStop: !streamText)
        : null;
    spinner?.start();
    final result = await analyze();
    spinner?.stop();
    results.add(result);

    if (streamText) {
      print(pubghost.formatText(result));
      if (checks.length > 1 && check != checks.last) print('');
    }
  }

  if (!streamText) {
    final report = format == 'json'
        ? pubghost.formatJson(results)
        : results.map(pubghost.formatText).join('\n\n');

    if (outputPath == null) {
      print(report);
    } else {
      try {
        File(outputPath)
          ..parent.createSync(recursive: true)
          ..writeAsStringSync('$report\n');
      } on FileSystemException catch (e) {
        stderr.writeln('Error: could not write report to $outputPath: '
            '${e.osError?.message ?? e.message}');
        exit(1);
      }
      print('Report written to $outputPath');
    }
  }

  exit(results.every((r) => r.passed) ? 0 : 1);
}

void printUsage(ArgParser parser) {
  print('Usage: pubghost [options]');
  print(parser.usage);
}
