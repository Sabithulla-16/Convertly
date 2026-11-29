import 'package:convertly_mobile/core/theme/app_colors.dart';
import 'package:convertly_mobile/core/theme/app_typography.dart';
import 'package:convertly_mobile/core/utils/page_range_parser.dart';
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

/// Reusable input for 1-based page range strings (`"1-3, 5, 8-10"`).
class PageRangeField extends StatefulWidget {
  const PageRangeField({
    required this.label,
    required this.onChanged,
    this.initialValue = '',
    this.helperText,
    this.required = false,
    this.totalPages,
    super.key,
  });

  final String label;
  final String initialValue;
  final String? helperText;
  final bool required;
  final int? totalPages;
  final ValueChanged<String> onChanged;

  @override
  State<PageRangeField> createState() => _PageRangeFieldState();
}

class _PageRangeFieldState extends State<PageRangeField> {
  late final TextEditingController _controller;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue);
    _validate(widget.initialValue);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _validate(String value) {
    final trimmed = value.trim();
    String? err;
    if (trimmed.isEmpty) {
      err = widget.required ? 'Enter at least one page or range.' : null;
    } else {
      err = PageRangeParser.validate(trimmed, totalPages: widget.totalPages);
    }
    setState(() => _errorText = err);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return TextField(
      controller: _controller,
      style: AppTypography.mono(color: colors.primaryText, fontSize: 14),
      onChanged: (value) {
        _validate(value);
        widget.onChanged(value);
      },
      decoration: InputDecoration(
        labelText: widget.label,
        hintText: '1-3, 5, 8-10',
        helperText: widget.helperText,
        helperMaxLines: 2,
        errorText: _errorText,
        errorMaxLines: 2,
        suffixIcon: _controller.text.isNotEmpty
            ? IconButton(
                tooltip: 'Clear range',
                icon: const Icon(Symbols.close),
                onPressed: () {
                  _controller.clear();
                  _validate('');
                  widget.onChanged('');
                },
              )
            : null,
      ),
    );
  }
}
