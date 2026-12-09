import 'package:flutter/material.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_typography.dart';
import '../../core/components/components.dart';
import '../../core/models/policy_models.dart';
import '../../core/services/policy_store.dart';
import '../../core/services/policy_store_scope.dart';

const _dayLabels = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

class SchedulesScreen extends StatelessWidget {
  const SchedulesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = PolicyStoreScope.of(context);

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            DgScreenHeader(
              title: 'Schedules',
              subtitle: 'Weekly recurring & overnight policy windows',
              showBack: true,
              actions: [
                DgPrimaryButton(
                  label: 'New',
                  icon: Icons.add,
                  expanded: false,
                  onPressed: () => _openCreateScheduleSheet(context, store),
                ),
              ],
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  const DgNoticeBanner(
                    title: 'Schedule Evaluation',
                    message:
                        'Overnight windows (e.g. 22:30–06:30) and recurring weekday schedules are evaluated natively by the Python schedule engine.',
                  ),
                  const SizedBox(height: 14),
                  if (store.schedules.isEmpty)
                    DgEmptyState(
                      icon: Icons.schedule,
                      title: 'No schedules created',
                      subtitle:
                          'Create a weekly or overnight schedule to apply time-bound restrictions.',
                      actionLabel: 'Create Schedule',
                      onAction: () => _openCreateScheduleSheet(context, store),
                    )
                  else
                    for (final sched in store.schedules) ...[
                      _ScheduleCard(
                        schedule: sched,
                        onToggle: (v) => store.toggleSchedule(sched.id, v),
                        onDelete: () async {
                          final ok = await showDgConfirmDialog(
                            context,
                            title: 'Delete Schedule',
                            message:
                                'Delete "${sched.name}"? Assigned rules will revert to Permanent.',
                            confirmLabel: 'Delete',
                            destructive: true,
                          );
                          if (ok) await store.deleteSchedule(sched.id);
                        },
                      ),
                      const SizedBox(height: 12),
                    ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openCreateScheduleSheet(
    BuildContext context,
    PolicyStore store,
  ) async {
    final nameCtrl = TextEditingController();
    final selectedDays = <int>{0, 1, 2, 3, 4};
    var start = const TimeOfDay(hour: 9, minute: 0);
    var end = const TimeOfDay(hour: 17, minute: 0);
    String? error;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final bottomInset = MediaQuery.of(ctx).viewInsets.bottom;
          final isOvernight =
              (end.hour * 60 + end.minute) < (start.hour * 60 + start.minute);

          return Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + bottomInset),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text('Create Schedule', style: AppTypography.headline),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        icon: const Icon(Icons.close, color: AppColors.ink),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  DgTextField(
                    controller: nameCtrl,
                    label: 'Schedule Name',
                    hint: 'e.g. Deep Work Mornings',
                    errorText: error,
                    onChanged: (_) {
                      if (error != null) setSheetState(() => error = null);
                    },
                  ),
                  const SizedBox(height: 14),
                  const Text('WEEKLY DAYS', style: AppTypography.label),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      for (var d = 0; d < 7; d++) ...[
                        if (d > 0) const SizedBox(width: 6),
                        Expanded(
                          child: InkWell(
                            onTap: () {
                              setSheetState(() {
                                if (selectedDays.contains(d)) {
                                  selectedDays.remove(d);
                                } else {
                                  selectedDays.add(d);
                                }
                              });
                            },
                            child: Container(
                              height: 38,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: selectedDays.contains(d)
                                    ? AppColors.ink
                                    : AppColors.card,
                                border: Border.all(
                                  color: selectedDays.contains(d)
                                      ? AppColors.ink
                                      : AppColors.border,
                                ),
                                borderRadius: BorderRadius.circular(2),
                              ),
                              child: Text(
                                _dayLabels[d],
                                style: AppTypography.label.copyWith(
                                  color: selectedDays.contains(d)
                                      ? AppColors.inverseText
                                      : AppColors.ink,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: _TimePickerBox(
                          label: 'START TIME',
                          time: start,
                          onTap: () async {
                            final picked = await showTimePicker(
                              context: ctx,
                              initialTime: start,
                            );
                            if (picked != null) {
                              setSheetState(() => start = picked);
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _TimePickerBox(
                          label: 'END TIME',
                          time: end,
                          onTap: () async {
                            final picked = await showTimePicker(
                              context: ctx,
                              initialTime: end,
                            );
                            if (picked != null) {
                              setSheetState(() => end = picked);
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                  if (isOvernight) ...[
                    const SizedBox(height: 10),
                    const DgStatusBadge(
                      label: 'Overnight window detected (crosses midnight)',
                      tone: DgStatusTone.inverse,
                    ),
                  ],
                  const SizedBox(height: 18),
                  DgPrimaryButton(
                    label: 'Save Schedule',
                    onPressed: () async {
                      final name = nameCtrl.text.trim();
                      if (name.isEmpty) {
                        setSheetState(() => error = 'Enter a schedule name.');
                        return;
                      }
                      if (selectedDays.isEmpty) {
                        setSheetState(() => error = 'Select at least one day.');
                        return;
                      }
                      if (start.hour == end.hour && start.minute == end.minute) {
                        setSheetState(
                          () => error = 'Start and end times cannot be identical.',
                        );
                        return;
                      }
                      await store.addSchedule(
                        PolicySchedule(
                          id: 'sched_${DateTime.now().microsecondsSinceEpoch}',
                          name: name,
                          timezone: 'UTC',
                          windows: [
                            ScheduleWindowModel(
                              weekdays: Set<int>.from(selectedDays),
                              startHour: start.hour,
                              startMinute: start.minute,
                              endHour: end.hour,
                              endMinute: end.minute,
                            ),
                          ],
                        ),
                      );
                      if (ctx.mounted) Navigator.of(ctx).pop();
                    },
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _TimePickerBox extends StatelessWidget {
  const _TimePickerBox({
    required this.label,
    required this.time,
    required this.onTap,
  });

  final String label;
  final TimeOfDay time;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text =
        '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: AppTypography.label),
        const SizedBox(height: 6),
        InkWell(
          onTap: onTap,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            decoration: BoxDecoration(
              color: AppColors.card,
              border: Border.all(color: AppColors.border, width: 1),
              borderRadius: BorderRadius.circular(2),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(text, style: AppTypography.mono.copyWith(fontSize: 15)),
                const Icon(Icons.access_time, size: 16, color: AppColors.secondaryInk),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ScheduleCard extends StatelessWidget {
  const _ScheduleCard({
    required this.schedule,
    required this.onToggle,
    required this.onDelete,
  });

  final PolicySchedule schedule;
  final ValueChanged<bool> onToggle;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final window = schedule.windows.isNotEmpty ? schedule.windows.first : null;

    return DgCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(schedule.name, style: AppTypography.title),
              ),
              DgSwitch(value: schedule.enabled, onChanged: onToggle),
            ],
          ),
          if (window != null) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Text(
                  '${window.startFormatted} – ${window.endFormatted}',
                  style: AppTypography.displayMedium.copyWith(fontSize: 20),
                ),
                const SizedBox(width: 10),
                if (window.isOvernight)
                  const DgStatusBadge(
                    label: 'Overnight',
                    tone: DgStatusTone.inverse,
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                for (var d = 0; d < 7; d++) ...[
                  if (d > 0) const SizedBox(width: 4),
                  Expanded(
                    child: Container(
                      height: 28,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: window.weekdays.contains(d)
                            ? AppColors.ink
                            : AppColors.mutedSurface,
                        border: Border.all(
                          color: window.weekdays.contains(d)
                              ? AppColors.ink
                              : AppColors.border,
                        ),
                        borderRadius: BorderRadius.circular(2),
                      ),
                      child: Text(
                        _dayLabels[d],
                        style: AppTypography.label.copyWith(
                          fontSize: 10,
                          color: window.weekdays.contains(d)
                              ? AppColors.inverseText
                              : AppColors.secondaryInk,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              Text(
                'Timezone: ${schedule.timezone}',
                style: AppTypography.bodySecondary.copyWith(fontSize: 11),
              ),
              const Spacer(),
              InkWell(
                onTap: onDelete,
                child: Text(
                  'DELETE',
                  style: AppTypography.label.copyWith(color: AppColors.blocked),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
