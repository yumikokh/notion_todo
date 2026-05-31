import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intl/intl_standalone.dart' as intl_standalone;
import 'package:tanzaku_todo/generated/app_localizations.dart';

import '../common/notification/reminder_scheduler.dart';
import '../widget/widget_service.dart';

class SettingsService {
  static const _themeModeKey = 'themeMode';
  static const _languageKey = 'language';
  static const _wakelockKey = 'wakelock';
  static const _hideNavigationLabelKey = 'hide_navigation_label';
  static const _showNotificationBadgeKey = 'show_notification_badge';
  static const _continuousTaskAdditionKey = 'continuous_task_addition';
  static const _soundEnabledKey = 'sound_enabled';
  static const _morningReminderEnabledKey = 'morning_reminder_enabled';
  static const _morningReminderTimeKey = 'morning_reminder_time';
  static const _eveningReminderEnabledKey = 'evening_reminder_enabled';
  static const _eveningReminderTimeKey = 'evening_reminder_time';
  static const _taskReminderEnabledKey = 'task_reminder_enabled';
  static const _taskReminderLeadTimeKey = 'task_reminder_lead_time';
  // BackgroundFetchService (別プロセス) からも同じキーで参照するため public で公開
  static const String taskReminderEnabledSharedKey = _taskReminderEnabledKey;
  static const String taskReminderLeadTimeSharedKey = _taskReminderLeadTimeKey;

  // 朝/夜リマインダーのデフォルト時刻 (HH:mm)
  static const String _defaultMorningTime = '08:00';
  static const String _defaultEveningTime = '21:00';

  /* themeMode */
  Future<ThemeMode> themeMode() async {
    final prefs = await SharedPreferences.getInstance();
    final themeIndex = prefs.getInt(_themeModeKey) ?? ThemeMode.system.index;
    return ThemeMode.values[themeIndex];
  }

  Future<void> updateThemeMode(ThemeMode theme) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_themeModeKey, theme.index);
  }

  /* language */
  Future<Locale> locale() async {
    final prefs = await SharedPreferences.getInstance();
    final systemLanguageCode =
        (await intl_standalone.findSystemLocale()).split('_').first;
    const supportedLocales = AppLocalizations.supportedLocales;
    // 対応している言語の中で、 保存された言語 > システム言語 > 英語
    final languageCode = prefs.getString(_languageKey) ??
        (supportedLocales.any((l) => l.languageCode == systemLanguageCode)
            ? systemLanguageCode
            : 'en');

    WidgetService.updateLocaleForWidget(languageCode);
    return Locale(languageCode);
  }

  Future<void> updateLocale(Locale locale) async {
    final prefs = await SharedPreferences.getInstance();
    final languageCode = locale.languageCode;
    await prefs.setString(_languageKey, languageCode);
    WidgetService.updateLocaleForWidget(languageCode);
  }

  /* wakelock */
  Future<bool> wakelock() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_wakelockKey) ?? false;
  }

  Future<void> updateWakelock(bool wakelock) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_wakelockKey, wakelock);
  }

  /* packageInfo */
  Future<PackageInfo> packageInfo() async {
    return await PackageInfo.fromPlatform();
  }

  /* hideNavigationLabel */

  Future<bool> loadHideNavigationLabel() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_hideNavigationLabelKey) ?? false;
  }

  Future<void> saveHideNavigationLabel(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_hideNavigationLabelKey, value);
  }

  /* notificationBadge */

  Future<bool> loadShowNotificationBadge() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_showNotificationBadgeKey) ?? true;
  }

  Future<void> saveShowNotificationBadge(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_showNotificationBadgeKey, value);
  }

  Future<void> updateShowNotificationBadge(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_showNotificationBadgeKey, value);
  }

  /* continuousTaskAddition */
  Future<bool> loadContinuousTaskAddition() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_continuousTaskAdditionKey) ?? true;
  }

  Future<void> updateContinuousTaskAddition(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_continuousTaskAdditionKey, value);
  }

  /* soundEnabled */
  Future<bool> loadSoundEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_soundEnabledKey) ?? true;
  }

  Future<void> updateSoundEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_soundEnabledKey, value);
  }

  /* reminder (daily) */

  Future<bool> loadMorningReminderEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_morningReminderEnabledKey) ?? false;
  }

  Future<void> updateMorningReminderEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_morningReminderEnabledKey, value);
  }

  Future<TimeOfDay> loadMorningReminderTime() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_morningReminderTimeKey) ?? _defaultMorningTime;
    return _parseTimeOfDay(raw, fallback: _defaultMorningTime);
  }

  Future<void> updateMorningReminderTime(TimeOfDay value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_morningReminderTimeKey, _formatTimeOfDay(value));
  }

  Future<bool> loadEveningReminderEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_eveningReminderEnabledKey) ?? false;
  }

  Future<void> updateEveningReminderEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_eveningReminderEnabledKey, value);
  }

  Future<TimeOfDay> loadEveningReminderTime() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_eveningReminderTimeKey) ?? _defaultEveningTime;
    return _parseTimeOfDay(raw, fallback: _defaultEveningTime);
  }

  Future<void> updateEveningReminderTime(TimeOfDay value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_eveningReminderTimeKey, _formatTimeOfDay(value));
  }

  /* reminder (task-level, Pro) */

  Future<bool> loadTaskReminderEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_taskReminderEnabledKey) ?? false;
  }

  Future<void> updateTaskReminderEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_taskReminderEnabledKey, value);
  }

  Future<TaskLeadTime> loadTaskReminderLeadTime() async {
    final prefs = await SharedPreferences.getInstance();
    final name = prefs.getString(_taskReminderLeadTimeKey);
    if (name == null) return TaskLeadTime.atDueTime;
    return TaskLeadTime.values.firstWhere(
      (e) => e.name == name,
      orElse: () => TaskLeadTime.atDueTime,
    );
  }

  Future<void> updateTaskReminderLeadTime(TaskLeadTime value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_taskReminderLeadTimeKey, value.name);
  }

  String _formatTimeOfDay(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  TimeOfDay _parseTimeOfDay(String raw, {required String fallback}) {
    final parts = raw.split(':');
    if (parts.length != 2) {
      return _parseTimeOfDay(fallback, fallback: fallback);
    }
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (h == null || m == null || h < 0 || h > 23 || m < 0 || m > 59) {
      return _parseTimeOfDay(fallback, fallback: fallback);
    }
    return TimeOfDay(hour: h, minute: m);
  }

  // 言語設定を保存
  Future<void> saveLocale(String languageCode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('locale', languageCode);
    await WidgetService.updateLocaleForWidget(languageCode);
  }

  // 言語設定を取得
  Future<String> loadLocale() async {
    final prefs = await SharedPreferences.getInstance();
    final languageCode = prefs.getString('locale') ?? 'en';
    await WidgetService.updateLocaleForWidget(languageCode);
    return languageCode;
  }
}
