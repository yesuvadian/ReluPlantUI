import 'package:flutter_test/flutter_test.dart';
import 'package:relu_plant/design_system/components/checklist_view.dart';

void main() {
  test('checklist parses the backend readiness shape', () {
    final c = Checklist.fromJson({
      'ready': false,
      'enforced': true,
      'missing': ['PARAMETERS'],
      'steps': [
        {'code': 'SCHEMA', 'name': 'Published data schema', 'required': true, 'done': true, 'detail': 'Version 1 published'},
        {'code': 'PARAMETERS', 'name': 'Parameter metadata', 'required': true, 'done': false, 'detail': 'Fields without metadata: temperature'},
      ],
    });
    expect(c.blocksAction, isTrue);
    expect(c.steps.last.done, isFalse);
  });
}
