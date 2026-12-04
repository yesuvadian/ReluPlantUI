import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// One step of a backend setup checklist (architecture document, Appendix C).
class ChecklistStep {
  const ChecklistStep({required this.code, required this.name, required this.required, required this.done, required this.detail});

  factory ChecklistStep.fromJson(Map<String, dynamic> json) => ChecklistStep(
        code: json['code'] as String,
        name: json['name'] as String,
        required: json['required'] as bool,
        done: json['done'] as bool,
        detail: json['detail'] as String? ?? '',
      );

  final String code;
  final String name;
  final bool required;
  final bool done;
  final String detail;
}

/// The readiness response shared by device types, alert types, organizations, device commissioning and the platform.
class Checklist {
  const Checklist({required this.ready, required this.enforced, required this.missing, required this.steps});

  factory Checklist.fromJson(Map<String, dynamic> json) => Checklist(
        ready: json['ready'] as bool,
        enforced: json['enforced'] as bool? ?? false,
        missing: (json['missing'] as List).cast<String>(),
        steps: (json['steps'] as List).map((s) => ChecklistStep.fromJson(s as Map<String, dynamic>)).toList(),
      );

  final bool ready;
  final bool enforced;
  final List<String> missing;
  final List<ChecklistStep> steps;

  /// Activate / enable buttons are disabled while this is true.
  bool get blocksAction => enforced && !ready;
}

/// Required steps as a checklist; advisory steps as warnings that never block.
class ChecklistView extends StatelessWidget {
  const ChecklistView({super.key, required this.checklist, this.onStepTap});

  final Checklist checklist;
  final void Function(ChecklistStep step)? onStepTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.industrial;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final step in checklist.steps)
          ListTile(
            leading: Icon(
              step.done ? Icons.check_circle : (step.required ? Icons.radio_button_unchecked : Icons.info_outline),
              color: step.done ? colors.healthy : (step.required ? colors.critical : colors.warning),
              semanticLabel: step.done ? 'Done' : (step.required ? 'Required' : 'Recommended'),
            ),
            title: Text(step.name),
            subtitle: Text(step.required ? step.detail : 'Recommended: ${step.detail}'),
            onTap: onStepTap == null ? null : () => onStepTap!(step),
          ),
      ],
    );
  }
}
