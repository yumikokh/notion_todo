import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:tanzaku_todo/generated/app_localizations.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../common/notification/notification_service.dart';
import '../../common/notification/reminder_scheduler.dart';
import '../../helpers/haptic_helper.dart';
import '../../subscription/subscription_viewmodel.dart';
import '../../subscription/view/paywall_sheet.dart';
import '../settings_viewmodel.dart';

class NotificationSettingsPage extends HookConsumerWidget {
  const NotificationSettingsPage({super.key});

  static const routeName = '/settings/notification';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final settings = ref.watch(settingsViewModelProvider);
    final permissionStatus = useState<NotificationPermissionStatus?>(null);

    // 画面表示時と復帰時に権限状態を再取得する
    useEffect(() {
      Future<void> refresh() async {
        final status =
            await NotificationService.instance.getPermissionStatus();
        permissionStatus.value = status;
      }

      refresh();
      return null;
    }, const []);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.notifications, style: const TextStyle(fontSize: 18)),
      ),
      body: ListView(
        children: [
          // Badge section (既存)
          SwitchListTile(
            title: Text(l10n.showNotificationBadge),
            value: settings.showNotificationBadge,
            onChanged: (value) {
              ref
                  .read(settingsViewModelProvider.notifier)
                  .updateShowNotificationBadge(value);
              HapticHelper.light();
            },
          ),
          const Divider(height: 1),

          // Daily reminders section
          _SectionHeader(title: l10n.dailyReminders),
          _ReminderSwitchTile(
            title: l10n.morningReminder,
            time: settings.morningReminderTime,
            enabled: settings.morningReminderEnabled,
            onToggle: (value) async {
              HapticHelper.light();
              final ok = await ref
                  .read(settingsViewModelProvider.notifier)
                  .updateMorningReminderEnabled(value, l10n);
              if (!ok && context.mounted) {
                _showPermissionDeniedSnackBar(context, l10n);
              }
              // 権限状態を再取得
              permissionStatus.value =
                  await NotificationService.instance.getPermissionStatus();
            },
            onPickTime: () async {
              final picked = await showTimePicker(
                context: context,
                initialTime: settings.morningReminderTime,
              );
              if (picked != null) {
                await ref
                    .read(settingsViewModelProvider.notifier)
                    .updateMorningReminderTime(picked, l10n);
              }
            },
          ),
          _ReminderSwitchTile(
            title: l10n.eveningReminder,
            time: settings.eveningReminderTime,
            enabled: settings.eveningReminderEnabled,
            onToggle: (value) async {
              HapticHelper.light();
              final ok = await ref
                  .read(settingsViewModelProvider.notifier)
                  .updateEveningReminderEnabled(value, l10n);
              if (!ok && context.mounted) {
                _showPermissionDeniedSnackBar(context, l10n);
              }
              permissionStatus.value =
                  await NotificationService.instance.getPermissionStatus();
            },
            onPickTime: () async {
              final picked = await showTimePicker(
                context: context,
                initialTime: settings.eveningReminderTime,
              );
              if (picked != null) {
                await ref
                    .read(settingsViewModelProvider.notifier)
                    .updateEveningReminderTime(picked, l10n);
              }
            },
          ),

          // Task reminders (Pro) section
          const Divider(height: 1),
          _SectionHeader(title: l10n.taskReminders),
          _TaskReminderSection(
            enabled: settings.taskReminderEnabled,
            leadTime: settings.taskReminderLeadTime,
            onToggle: (value) async {
              HapticHelper.light();
              final canAccess = ref
                  .read(subscriptionViewModelProvider.notifier)
                  .canAccessPremiumFeature();
              if (value && !canAccess) {
                if (context.mounted) await PaywallSheet.show(context);
                return;
              }
              final ok = await ref
                  .read(settingsViewModelProvider.notifier)
                  .updateTaskReminderEnabled(value);
              if (!ok && context.mounted) {
                _showPermissionDeniedSnackBar(context, l10n);
              }
              permissionStatus.value =
                  await NotificationService.instance.getPermissionStatus();
            },
            onPickLeadTime: () async {
              final canAccess = ref
                  .read(subscriptionViewModelProvider.notifier)
                  .canAccessPremiumFeature();
              if (!canAccess) {
                if (context.mounted) await PaywallSheet.show(context);
                return;
              }
              final picked = await _showLeadTimePicker(
                context,
                l10n,
                settings.taskReminderLeadTime,
              );
              if (picked != null) {
                await ref
                    .read(settingsViewModelProvider.notifier)
                    .updateTaskReminderLeadTime(picked);
              }
            },
          ),

          // Permissions section: 権限が明示的に拒否されている時のみ表示
          if (permissionStatus.value == NotificationPermissionStatus.denied)
            ...[
              const Divider(height: 1),
              ListTile(
                leading: Icon(Icons.warning_amber_rounded,
                    color: Theme.of(context).colorScheme.error),
                title: Text(l10n.notificationPermissionDenied),
                subtitle: Text(l10n.openSystemSettings),
                onTap: () => _openAppSettings(),
              ),
            ],
        ],
      ),
    );
  }

  Future<TaskLeadTime?> _showLeadTimePicker(
    BuildContext context,
    AppLocalizations l10n,
    TaskLeadTime current,
  ) {
    return showModalBottomSheet<TaskLeadTime>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: TaskLeadTime.values
              .map(
                (lt) => ListTile(
                  title: Text(_leadTimeLabel(l10n, lt)),
                  trailing: lt == current
                      ? Icon(Icons.check,
                          color: Theme.of(context).colorScheme.primary)
                      : null,
                  onTap: () => Navigator.of(context).pop(lt),
                ),
              )
              .toList(),
        ),
      ),
    );
  }

  static String _leadTimeLabel(AppLocalizations l10n, TaskLeadTime lt) {
    switch (lt) {
      case TaskLeadTime.sameDayMorning:
        return l10n.leadTimeSameDayMorning;
      case TaskLeadTime.oneHourBefore:
        return l10n.leadTimeOneHourBefore;
      case TaskLeadTime.fifteenMinBefore:
        return l10n.leadTimeFifteenMinBefore;
      case TaskLeadTime.atDueTime:
        return l10n.leadTimeAtDueTime;
    }
  }

  void _showPermissionDeniedSnackBar(
    BuildContext context,
    AppLocalizations l10n,
  ) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(l10n.notificationPermissionDenied),
        action: SnackBarAction(
          label: l10n.openSystemSettings,
          onPressed: _openAppSettings,
        ),
      ),
    );
  }

  Future<void> _openAppSettings() async {
    final uri = Uri.parse('app-settings:');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
      child: Text(
        title,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: Theme.of(context).colorScheme.primary,
              fontWeight: FontWeight.w600,
            ),
      ),
    );
  }
}

class _TaskReminderSection extends ConsumerWidget {
  const _TaskReminderSection({
    required this.enabled,
    required this.leadTime,
    required this.onToggle,
    required this.onPickLeadTime,
  });

  final bool enabled;
  final TaskLeadTime leadTime;
  final ValueChanged<bool> onToggle;
  final VoidCallback onPickLeadTime;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final canAccessPro = ref
        .watch(subscriptionViewModelProvider.notifier)
        .canAccessPremiumFeature();

    return Column(
      children: [
        SwitchListTile(
          title: Row(
            children: [
              Text(l10n.taskReminders),
              const SizedBox(width: 8),
              if (!canAccessPro) _ProBadge(label: l10n.proFeature),
            ],
          ),
          subtitle: Text(l10n.taskReminderDescription),
          value: enabled && canAccessPro,
          onChanged: onToggle,
        ),
        if (enabled && canAccessPro)
          ListTile(
            title: Text(l10n.taskReminderLeadTime),
            subtitle: Text(
              NotificationSettingsPage._leadTimeLabel(l10n, leadTime),
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: onPickLeadTime,
          ),
      ],
    );
  }
}

class _ProBadge extends StatelessWidget {
  const _ProBadge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.primaryContainer,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: Theme.of(context).colorScheme.onPrimaryContainer,
          fontSize: 10,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}

class _ReminderSwitchTile extends StatelessWidget {
  const _ReminderSwitchTile({
    required this.title,
    required this.time,
    required this.enabled,
    required this.onToggle,
    required this.onPickTime,
  });

  final String title;
  final TimeOfDay time;
  final bool enabled;
  final ValueChanged<bool> onToggle;
  final VoidCallback onPickTime;

  @override
  Widget build(BuildContext context) {
    return SwitchListTile(
      title: Text(title),
      subtitle: GestureDetector(
        onTap: enabled ? onPickTime : null,
        child: Text(
          time.format(context),
          style: TextStyle(
            color: enabled
                ? Theme.of(context).colorScheme.primary
                : Theme.of(context).disabledColor,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      value: enabled,
      onChanged: onToggle,
    );
  }
}
