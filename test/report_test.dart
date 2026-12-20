import 'dart:convert';

import 'package:pubghost/pubghost.dart';
import 'package:test/expect.dart';
import 'package:test/scaffolding.dart';

import 'test_project.dart';

void main() {
  group('analyze* results', () {
    late TestProject project;

    setUp(() async => project = await TestProject.create());
    tearDown(() => project.dispose());

    test('dependencies are tagged with their section', () async {
      await project.writePubspec('''
name: sample
dependencies:
  http: ^1.2.0
dev_dependencies:
  lints: ^5.0.0
''');
      await project.writeFile('lib/main.dart', 'void main() {}');

      final run = await runInProject(project, analyzeUnusedDependencies);

      expect(run.output, isEmpty, reason: 'analyze* must not print');
      expect(run.result.passed, isFalse);
      expect(run.result.unused.map((i) => (i.name, i.kind)), [
        ('http', 'dependency'),
        ('lints', 'dev_dependency'),
      ]);
    });

    test('unused classes carry their location', () async {
      await project.writePubspec('name: sample');
      await project.writeFile('lib/widgets.dart', '\nclass Orphan {}');

      final run = await runInProject(project, analyzeUnusedWidgets);

      final item = run.result.unused.single;
      expect(item.name, 'Orphan');
      expect(item.file, 'lib/widgets.dart');
      expect(item.line, 2);
      expect(item.column, 7);
    });

    test('a skipped check reports its reason', () async {
      await project.writePubspec('name: sample');
      await project.writeFile('lib/main.dart', 'void main() {}');

      final run = await runInProject(project, analyzeUnusedIntlKeys);

      expect(run.result.passed, isTrue);
      expect(run.result.unused, isEmpty);
      expect(run.result.message, contains('No translation files found'));
    });
  });

  group('formatJson', () {
    test('summarises all checks under their id', () {
      final report = jsonDecode(formatJson([
        const CheckResult(CheckType.deps,
            passed: false,
            unused: [UnusedItem('http', kind: 'dependency')]),
        const CheckResult(CheckType.widgets, passed: true),
        const CheckResult.skipped(CheckType.intl, 'No keys.'),
      ])) as Map<String, dynamic>;

      expect(report, {
        'schemaVersion': reportSchemaVersion,
        'passed': false,
        'checks': {
          'deps': {
            'passed': false,
            'unused': [
              {'name': 'http', 'kind': 'dependency'}
            ],
          },
          'widgets': {'passed': true, 'unused': []},
          'intl': {'passed': true, 'message': 'No keys.', 'unused': []},
        },
      });
    });

    test('passes overall when every check passes', () {
      final report = jsonDecode(formatJson([
        const CheckResult(CheckType.deps, passed: true),
      ])) as Map<String, dynamic>;

      expect(report['passed'], isTrue);
    });
  });
}
