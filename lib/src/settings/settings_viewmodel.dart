import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tanzaku_todo/generated/app_localizations.dart';

import 'settings_service.dart';
import '../common/analytics/analytics_service.dart';
import '../common/mixins/settings_update_mixin.dart';
import '../common/notification/notification_service.dart';
import '../common/notification/reminder_scheduler.dart';

class SettingsViewModel with ChangeNotifier, SettingsUpdateMixin {
  final SettingsService _settingsService;
  final AnalyticsService _analytics;
  final ReminderScheduler _reminderScheduler;

  SettingsViewModel(
    this._settingsService,
    this._analytics,
    this._reminderScheduler,
  ) {
    _themeMode = ThemeMode.system;
    _locale = const Locale('en');
    _wakelock = false;
    _soundEnabled = true;
    _morningReminderEnabled = false;
    _morningReminderTime = const TimeOfDay(hour: 8, minute: 0);
    _eveningReminderEnabled = false;
    _eveningReminderTime = const TimeOfDay(hour: 21, minute: 0);
    _taskReminderEnabled = false;
    _taskReminderLeadTime = TaskLeadTime.atDueTime;
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    _themeMode = await _settingsService.themeMode();
    _locale = await _settingsService.locale();
    _wakelock = await _settingsService.wakelock();
    _hideNavigationLabel = await _settingsService.loadHideNavigationLabel();
    _showNotificationBadge = await _settingsService.loadShowNotificationBadge();
    _continuousTaskAddition =
        await _settingsService.loadContinuousTaskAddition();
    _soundEnabled = await _settingsService.loadSoundEnabled();
    _morningReminderEnabled =
        await _settingsService.loadMorningReminderEnabled();
    _morningReminderTime = await _settingsService.loadMorningReminderTime();
    _eveningReminderEnabled =
        await _settingsService.loadEveningReminderEnabled();
    _eveningReminderTime = await _settingsService.loadEveningReminderTime();
    _taskReminderEnabled = await _settingsService.loadTaskReminderEnabled();
    _taskReminderLeadTime =
        await _settingsService.loadTaskReminderLeadTime();
    notifyListeners();
  }

  /// ThemeMode
  late ThemeMode _themeMode;
  ThemeMode get themeMode => _themeMode;
  String get themeModeName =>
      _themeMode.name[0].toUpperCase() +
      _themeMode.name.substring(1).toLowerCase();

  Future<void> updateThemeMode(ThemeMode? newThemeMode) async {
    if (newThemeMode == null) return;

    await updateEnumSetting(
      newValue: newThemeMode,
      currentValue: _themeMode,
      updateFunction: (value) => _themeMode = value,
      saveFunction: () => _settingsService.updateThemeMode(newThemeMode),
      analyticsKey: 'theme_mode',
      logAnalytics: (key, value) => _analytics.logSettingsChanged(
        settingName: key,
        value: value,
      ),
    );
  }

  /// Language
  late Locale _locale;
  Locale get locale => _locale;
  String languageName(AppLocalizations l) => switch (_locale) {
        Locale(languageCode: 'en') => 'English',
        Locale(languageCode: 'ja') => '日本語',
        Locale(languageCode: 'ko') => '한국어',
        Locale(languageCode: 'zh') => '繁體中文',
        Locale(languageCode: 'es') => 'Español',
        Locale(languageCode: 'fr') => 'Français',
        Locale(languageCode: 'de') => 'Deutsch',
        _ => 'Unknown',
      };

  Future<void> updateLocale(Locale locale) async {
    await updateSetting(
      newValue: locale,
      currentValue: _locale,
      updateFunction: (value) => _locale = value,
      saveFunction: () => _settingsService.updateLocale(locale),
      analyticsKey: 'locale',
      logAnalytics: (key, _) => _analytics.logSettingsChanged(
        settingName: key,
        value: locale.languageCode,
      ),
    );
  }

  /// Wakelock
  late bool _wakelock;
  bool get wakelock => _wakelock;
  Future<void> updateWakelock(bool wakelock) async {
    await updateBoolSetting(
      newValue: wakelock,
      currentValue: _wakelock,
      updateFunction: (value) => _wakelock = value,
      saveFunction: () => _settingsService.updateWakelock(wakelock),
      analyticsKey: 'wakelock',
      logAnalytics: (key, value) => _analytics.logSettingsChanged(
        settingName: key,
        value: value,
      ),
    );
  }

  /// Navigation Label
  late bool _hideNavigationLabel;
  bool get hideNavigationLabel => _hideNavigationLabel;

  Future<void> updateHideNavigationLabel(bool value) async {
    await updateSetting(
      newValue: value,
      currentValue: _hideNavigationLabel,
      updateFunction: (v) => _hideNavigationLabel = v,
      saveFunction: () => _settingsService.saveHideNavigationLabel(value),
      analyticsKey: 'hide_navigation_label',
      logAnalytics: (key, _) => _analytics.logSettingsChanged(
        settingName: key,
        value: value ? 'hidden' : 'shown',
      ),
    );
  }

  /// Notification Badge
  late bool _showNotificationBadge;
  bool get showNotificationBadge => _showNotificationBadge;
  Future<void> updateShowNotificationBadge(bool value) async {
    await updateBoolSetting(
      newValue: value,
      currentValue: _showNotificationBadge,
      updateFunction: (v) => _showNotificationBadge = v,
      saveFunction: () => _settingsService.updateShowNotificationBadge(value),
      analyticsKey: 'show_notification_badge',
      logAnalytics: (key, value) => _analytics.logSettingsChanged(
        settingName: key,
        value: value,
      ),
    );
  }

  /// Continuous Task Addition
  late bool _continuousTaskAddition;
  bool get continuousTaskAddition => _continuousTaskAddition;
  Future<void> updateContinuousTaskAddition(bool value) async {
    await updateBoolSetting(
      newValue: value,
      currentValue: _continuousTaskAddition,
      updateFunction: (v) => _continuousTaskAddition = v,
      saveFunction: () => _settingsService.updateContinuousTaskAddition(value),
      analyticsKey: 'continuous_task_addition',
      logAnalytics: (key, value) => _analytics.logSettingsChanged(
        settingName: key,
        value: value,
      ),
    );
  }

  /// Sound Enabled
  late bool _soundEnabled;
  bool get soundEnabled => _soundEnabled;
  Future<void> updateSoundEnabled(bool value) async {
    await updateBoolSetting(
      newValue: value,
      currentValue: _soundEnabled,
      updateFunction: (v) => _soundEnabled = v,
      saveFunction: () => _settingsService.updateSoundEnabled(value),
      analyticsKey: 'sound_enabled',
      logAnalytics: (key, value) => _analytics.logSettingsChanged(
        settingName: key,
        value: value,
      ),
    );
  }

  /// Morning Reminder
  late bool _morningReminderEnabled;
  bool get morningReminderEnabled => _morningReminderEnabled;
  late TimeOfDay _morningReminderTime;
  TimeOfDay get morningReminderTime => _morningReminderTime;

  /// 朝リマインダーの ON/OFF。
  /// ON 時に権限が未取得なら [NotificationService.requestPermissions] を呼ぶ。
  /// 権限拒否された場合は false を返し、値も false のままにする。
  Future<bool> updateMorningReminderEnabled(
    bool value,
    AppLocalizations l,
  ) async {
    if (value && !await _ensurePermissionGranted()) {
      return false;
    }
    await updateBoolSetting(
      newValue: value,
      currentValue: _morningReminderEnabled,
      updateFunction: (v) => _morningReminderEnabled = v,
      saveFunction: () =>
          _settingsService.updateMorningReminderEnabled(value),
      analyticsKey: 'morning_reminder_enabled',
      logAnalytics: (key, v) => _analytics.logSettingsChanged(
        settingName: key,
        value: v,
      ),
    );
    await _syncReminders(l);
    return true;
  }

  Future<void> updateMorningReminderTime(
    TimeOfDay value,
    AppLocalizations l,
  ) async {
    await updateSetting<TimeOfDay>(
      newValue: value,
      currentValue: _morningReminderTime,
      updateFunction: (v) => _morningReminderTime = v,
      saveFunction: () => _settingsService.updateMorningReminderTime(value),
      analyticsKey: 'morning_reminder_time',
      logAnalytics: (key, _) => _analytics.logSettingsChanged(
        settingName: key,
        value: _formatTime(value),
      ),
    );
    await _syncReminders(l);
  }

  /// Evening Reminder
  late bool _eveningReminderEnabled;
  bool get eveningReminderEnabled => _eveningReminderEnabled;
  late TimeOfDay _eveningReminderTime;
  TimeOfDay get eveningReminderTime => _eveningReminderTime;

  Future<bool> updateEveningReminderEnabled(
    bool value,
    AppLocalizations l,
  ) async {
    if (value && !await _ensurePermissionGranted()) {
      return false;
    }
    await updateBoolSetting(
      newValue: value,
      currentValue: _eveningReminderEnabled,
      updateFunction: (v) => _eveningReminderEnabled = v,
      saveFunction: () =>
          _settingsService.updateEveningReminderEnabled(value),
      analyticsKey: 'evening_reminder_enabled',
      logAnalytics: (key, v) => _analytics.logSettingsChanged(
        settingName: key,
        value: v,
      ),
    );
    await _syncReminders(l);
    return true;
  }

  Future<void> updateEveningReminderTime(
    TimeOfDay value,
    AppLocalizations l,
  ) async {
    await updateSetting<TimeOfDay>(
      newValue: value,
      currentValue: _eveningReminderTime,
      updateFunction: (v) => _eveningReminderTime = v,
      saveFunction: () => _settingsService.updateEveningReminderTime(value),
      analyticsKey: 'evening_reminder_time',
      logAnalytics: (key, _) => _analytics.logSettingsChanged(
        settingName: key,
        value: _formatTime(value),
      ),
    );
    await _syncReminders(l);
  }

  /// Task Reminder (Pro 限定)
  late bool _taskReminderEnabled;
  bool get taskReminderEnabled => _taskReminderEnabled;
  late TaskLeadTime _taskReminderLeadTime;
  TaskLeadTime get taskReminderLeadTime => _taskReminderLeadTime;

  /// 権限チェック後に Pro 判定は呼び出し側の責務。
  /// ON 時に権限が未取得なら要求する。
  /// 権限が得られなかったら false を返して保存しない。
  Future<bool> updateTaskReminderEnabled(bool value) async {
    if (value && !await _ensurePermissionGranted()) {
      return false;
    }
    await updateBoolSetting(
      newValue: value,
      currentValue: _taskReminderEnabled,
      updateFunction: (v) => _taskReminderEnabled = v,
      saveFunction: () => _settingsService.updateTaskReminderEnabled(value),
      analyticsKey: 'task_reminder_enabled',
      logAnalytics: (key, v) => _analytics.logSettingsChanged(
        settingName: key,
        value: v,
      ),
    );
    return true;
  }

  Future<void> updateTaskReminderLeadTime(TaskLeadTime value) async {
    await updateEnumSetting<TaskLeadTime>(
      newValue: value,
      currentValue: _taskReminderLeadTime,
      updateFunction: (v) => _taskReminderLeadTime = v,
      saveFunction: () => _settingsService.updateTaskReminderLeadTime(value),
      analyticsKey: 'task_reminder_lead_time',
      logAnalytics: (key, v) => _analytics.logSettingsChanged(
        settingName: key,
        value: v,
      ),
    );
  }

  /// ロケール変更時などに、現在の設定に従って通知予約を再同期する。
  Future<void> resyncReminders(AppLocalizations l) => _syncReminders(l);

  Future<void> _syncReminders(AppLocalizations l) async {
    final settings = ReminderSettings(
      morningEnabled: _morningReminderEnabled,
      morningTime: _morningReminderTime,
      eveningEnabled: _eveningReminderEnabled,
      eveningTime: _eveningReminderTime,
    );
    await _reminderScheduler.syncDailyReminders(settings, l);
  }

  /// 通知権限が付与されているか確認し、未取得なら要求する。
  /// 結果として許可されていれば true を返す。拒否されたら Analytics に記録して false。
  Future<bool> _ensurePermissionGranted() async {
    final status = await NotificationService.instance.getPermissionStatus();
    if (status == NotificationPermissionStatus.granted) return true;

    final granted = await NotificationService.instance.requestPermissions();
    await _analytics.logSettingsChanged(
      settingName: 'notification_permission_result',
      value: granted ? 'granted' : 'denied',
    );
    return granted;
  }

  String _formatTime(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
}

// MEMO: code-generatorで生成されるProviderはデフォルトで自動破棄が有効なため、appでListenableに適用できない
// keepAliveをtrueにしてもうまくいかなかったため、手動で作成している
// see: https://stackoverflow.com/questions/69512241/how-to-get-a-listenable-from-a-riverpod-provider
// see: https://riverpod.dev/ja/docs/concepts/about_code_generation#autodispose-%E3%81%AE%E6%9C%89%E5%8A%B9%E7%84%A1%E5%8A%B9%E5%8C%96
final settingsViewModelProvider = ChangeNotifierProvider<SettingsViewModel>(
  (ref) => SettingsViewModel(
    SettingsService(),
    ref.read(analyticsServiceProvider),
    ReminderScheduler.defaultService(),
  ),
);
