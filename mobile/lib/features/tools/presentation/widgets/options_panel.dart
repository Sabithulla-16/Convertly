import 'package:convertly_mobile/core/constants/app_radius.dart';
import 'package:convertly_mobile/core/constants/app_spacing.dart';
import 'package:convertly_mobile/core/theme/app_colors.dart';
import 'package:convertly_mobile/features/tools/domain/tool_operation.dart';
import 'package:convertly_mobile/features/tools/presentation/widgets/page_range_field.dart';
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

/// Renders only the options for a given [ToolOptionField] schema.
class OptionsPanel extends StatefulWidget {
  const OptionsPanel({
    required this.fields,
    required this.values,
    required this.onChanged,
    this.totalPages,
    super.key,
  });

  final List<ToolOptionField> fields;
  final Map<String, dynamic> values;
  final ValueChanged<Map<String, dynamic>> onChanged;
  final int? totalPages;

  @override
  State<OptionsPanel> createState() => _OptionsPanelState();
}

class _OptionsPanelState extends State<OptionsPanel> {
  final Set<String> _revealedPasswords = {};

  void _updateValue(String key, Object? value) {
    final next = Map<String, dynamic>.from(widget.values);
    if (value == null || (value is String && value.trim().isEmpty)) {
      next.remove(key);
    } else {
      next[key] = value;
    }
    widget.onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.fields.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: widget.fields.map((field) {
        return Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.md),
          child: _buildField(context, field),
        );
      }).toList(),
    );
  }

  Widget _buildField(BuildContext context, ToolOptionField field) {
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;
    final current = widget.values[field.key] ?? field.defaultValue;

    switch (field.type) {
      case ToolOptionType.toggle:
        final boolVal = current is bool && current;
        return SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(field.label, style: textTheme.titleMedium),
          subtitle: field.helperText != null
              ? Text(field.helperText!, style: textTheme.bodySmall)
              : null,
          value: boolVal,
          onChanged: (v) => _updateValue(field.key, v),
        );

      case ToolOptionType.choice:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(field.label, style: textTheme.labelMedium),
            if (field.helperText != null) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(field.helperText!, style: textTheme.bodySmall),
            ],
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: field.choices.map((choice) {
                final selected = current == choice.value;
                return InkWell(
                  onTap: () => _updateValue(field.key, choice.value),
                  borderRadius: AppRadius.mdAll,
                  child: Container(
                    constraints: const BoxConstraints(
                      minWidth: 72,
                      minHeight: AppSpacing.minTouchTarget,
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: AppSpacing.sm,
                    ),
                    decoration: BoxDecoration(
                      color: selected ? colors.primary : colors.cardBackground,
                      borderRadius: AppRadius.mdAll,
                      border: Border.all(
                        color: selected ? colors.primary : colors.border,
                      ),
                    ),
                    child: Center(
                      widthFactor: 1,
                      child: Text(
                        choice.label,
                        style: textTheme.labelLarge?.copyWith(
                          color: selected
                              ? colors.onPrimary
                              : colors.primaryText,
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
        );

      case ToolOptionType.integer:
        final min = field.min ?? 1;
        final max = field.max ?? 100;
        final intVal = (current is int ? current : min).clamp(min, max);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(field.label, style: textTheme.labelMedium),
                Text(
                  '$intVal',
                  style: textTheme.labelLarge?.copyWith(color: colors.primary),
                ),
              ],
            ),
            Slider(
              value: intVal.toDouble(),
              min: min.toDouble(),
              max: max.toDouble(),
              divisions: max - min,
              activeColor: colors.primary,
              onChanged: (v) => _updateValue(field.key, v.round()),
            ),
            if (field.helperText != null)
              Text(field.helperText!, style: textTheme.bodySmall),
          ],
        );

      case ToolOptionType.pageRange:
        return PageRangeField(
          label: field.label,
          initialValue: current is String ? current : '',
          helperText: field.helperText,
          required: field.required,
          totalPages: widget.totalPages,
          onChanged: (v) => _updateValue(field.key, v),
        );

      case ToolOptionType.password:
        final revealed = _revealedPasswords.contains(field.key);
        final strVal = current is String ? current : '';
        final error = field.required && strVal.isEmpty
            ? 'Password is required.'
            : null;
        return TextFormField(
          initialValue: strVal,
          obscureText: !revealed,
          autocorrect: false,
          enableSuggestions: false,
          onChanged: (v) => _updateValue(field.key, v),
          decoration: InputDecoration(
            labelText: field.label,
            helperText: field.helperText,
            errorText: error,
            prefixIcon: const Icon(Symbols.lock),
            suffixIcon: IconButton(
              tooltip: revealed ? 'Hide password' : 'Show password',
              icon: Icon(
                revealed ? Symbols.visibility_off : Symbols.visibility,
              ),
              onPressed: () {
                setState(() {
                  if (revealed) {
                    _revealedPasswords.remove(field.key);
                  } else {
                    _revealedPasswords.add(field.key);
                  }
                });
              },
            ),
          ),
        );
    }
  }
}
