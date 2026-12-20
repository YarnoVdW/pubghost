import 'dart:convert';
import 'dart:io';

import 'package:test/expect.dart';
import 'package:test/scaffolding.dart';

import 'test_project.dart';

/// Runs the pubghost CLI as a separate process inside [project].
Future<ProcessResult> runCli(TestProject project, List<String> args) {
  final script = File('bin/pubghost.dart').absolute.path;
  return Process.run(
    Platform.resolvedExecutable,
    [script, ...args],
    workingDirectory: project.root.path,
    stdoutEncoding: utf8,
    stderrEncoding: utf8,
  );
}

void main() {
  group('CLI report output', () {
    late TestProject project;

    setUp(() async {
      project = await TestProject.create();
      await project.writePubspec('''
name: sample
environment:
  sdk: ">=3.0.0 <4.0.0"
dependencies:
  http: ^1.2.0
''');
      await project.writeFile('lib/main.dart', 'void main() {}');
    });
    tearDown(() => project.dispose());

    test('--format json prints only valid JSON on stdout', () async {
      final result = await runCli(project, ['-d', '--format', 'json']);

      final report = jsonDecode(result.stdout as String);
      expect(report['passed'], isFalse);
      expect(report['checks']['deps']['unused'][0]['name'], 'http');
      expect(result.exitCode, 1);
    });

    test('--output with a .json extension writes a JSON report', () async {
      final result = await runCli(project, ['-d', '-o', 'out/report.json']);

      final file = File('${project.root.path}/out/report.json');
      final report = jsonDecode(file.readAsStringSync());
      expect(report['checks']['deps']['passed'], isFalse);
      expect(result.stdout, contains('Report written to out/report.json'));
      expect(result.exitCode, 1);
    });

    test('--output with another extension writes the text report', () async {
      await runCli(project, ['-d', '-o', 'report.txt']);

      final text = File('${project.root.path}/report.txt').readAsStringSync();
      expect(text, contains('⚠️  Unused dependencies (1):'));
      expect(text, contains(' - http'));
    });

    test('exits with 0 when every check passes', () async {
      await project.writePubspec('name: sample');
      final result = await runCli(project, ['-d', '--format', 'json']);

      expect(jsonDecode(result.stdout as String)['passed'], isTrue);
      expect(result.exitCode, 0);
    });
  });
}
