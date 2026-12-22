import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';

/// Fila de dato opcional: etiqueta, valor y chevron. Abre una sola hoja.
class MilestoneFormRow extends StatelessWidget {
  const MilestoneFormRow({
    super.key,
    required this.label,
    required this.onTap,
    this.value,
    this.valueWidget,
    this.enabled = true,
    this.onClear,
  });

  final String label;
  final String? value;
  final Widget? valueWidget;
  final VoidCallback onTap;
  final bool enabled;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final shown = (value ?? '').trim();
    final hasValue = valueWidget != null || shown.isNotEmpty;

    return Column(
      children: [
        const Divider(height: 1, color: AppTheme.divider),
        InkWell(
          onTap: enabled ? onTap : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: AppTheme.spaceMd),
            child: Row(
              children: [
                Text(
                  label,
                  style: AppTheme.ui.copyWith(
                    color: enabled ? AppTheme.text : AppTheme.secondary,
                  ),
                ),
                const SizedBox(width: AppTheme.spaceMd),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: valueWidget ??
                        Text(
                          shown,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.right,
                          style: AppTheme.ui.copyWith(
                            color: hasValue ? AppTheme.ink : AppTheme.secondary,
                            fontWeight:
                                hasValue ? FontWeight.w600 : FontWeight.w400,
                          ),
                        ),
                  ),
                ),
                if (onClear != null && hasValue)
                  IconButton(
                    onPressed: enabled ? onClear : null,
                    icon: const Icon(Icons.close, size: 18),
                    tooltip: 'Quitar',
                    color: AppTheme.secondary,
                    visualDensity: VisualDensity.compact,
                  )
                else
                  Icon(
                    Icons.chevron_right,
                    size: 20,
                    color: AppTheme.secondary.withValues(
                      alpha: enabled ? 1 : 0.4,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// `12 julio 2026`, o `Hacia 2012` si solo se conoce el año.
String formatMilestoneFormDate(DateTime date, {String? precision}) {
  if ((precision ?? '').trim().toLowerCase() == 'year') {
    return 'Hacia ${date.year}';
  }
  const months = [
    'enero',
    'febrero',
    'marzo',
    'abril',
    'mayo',
    'junio',
    'julio',
    'agosto',
    'septiembre',
    'octubre',
    'noviembre',
    'diciembre',
  ];
  return '${date.day} ${months[date.month - 1]} ${date.year}';
}

/// Copy de la hoja de lugar: `Usar “Cabr” tal cual`.
String placeUseAsIsLabel(String query) {
  final q = query.trim();
  if (q.isEmpty) return 'Usar el texto tal cual';
  return 'Usar “$q” tal cual';
}
