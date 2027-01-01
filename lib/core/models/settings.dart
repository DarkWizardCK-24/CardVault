

/// App preferences, kept inside the vault.
class Settings {
  int autoLockSeconds;
  bool biometrics, maskNumbers, hideExpiryOnDeck, notificationsOn;
  List<int> remindDays; // days before an event
  int remindHour;
  String frequency; // once | daily-until
  String? lastBackup; // ISO timestamp of the last exported backup (manual or automatic)

  // Automatic encrypted backups (run while the vault is unlocked, when one is due).
  bool autoBackup;
  int backupEveryDays, backupKeep;
  String? backupDir; // folder chosen by the user; null = the app's own Backups folder
  String? backupPassword; // lives only inside the encrypted vault, never exported
  String? lastAutoBackup;

  // Home-screen widget (data shown while the vault is locked, so opt-in and minimal).
  bool widgetOn, widgetAmounts;

  bool budgetAlerts;

  Settings({this.autoLockSeconds = 60, this.biometrics = false, this.maskNumbers = true,
      this.hideExpiryOnDeck = false, this.notificationsOn = true, List<int>? remindDays, this.remindHour = 9,
      this.frequency = 'once', this.lastBackup, this.autoBackup = false, this.backupEveryDays = 7,
      this.backupKeep = 5, this.backupDir, this.backupPassword, this.lastAutoBackup, this.widgetOn = false,
      this.widgetAmounts = false, this.budgetAlerts = true})
      : remindDays = remindDays ?? [7, 1];

  DateTime? get lastBackupAt {
    final a = lastBackup == null ? null : DateTime.tryParse(lastBackup!);
    final b = lastAutoBackup == null ? null : DateTime.tryParse(lastAutoBackup!);
    if (a == null) return b;
    if (b == null) return a;
    return a.isAfter(b) ? a : b;
  }

  Map<String, dynamic> toMap() => {'id': 'main', 'autoLockSeconds': autoLockSeconds, 'biometrics': biometrics,
        'maskNumbers': maskNumbers, 'hideExpiryOnDeck': hideExpiryOnDeck, 'notificationsOn': notificationsOn,
        'remindDays': remindDays, 'remindHour': remindHour, 'frequency': frequency, 'lastBackup': lastBackup,
        'autoBackup': autoBackup, 'backupEveryDays': backupEveryDays, 'backupKeep': backupKeep,
        'backupDir': backupDir, 'backupPassword': backupPassword, 'lastAutoBackup': lastAutoBackup,
        'widgetOn': widgetOn, 'widgetAmounts': widgetAmounts, 'budgetAlerts': budgetAlerts};

  /// Settings as written into a backup file: device-specific and secret values are dropped.
  Map<String, dynamic> toExportMap() => toMap()
    ..remove('backupPassword')
    ..remove('backupDir')
    ..['autoBackup'] = false;

  factory Settings.fromMap(Map<String, dynamic> m) => Settings(
      autoLockSeconds: m['autoLockSeconds'] ?? 60, biometrics: m['biometrics'] ?? false,
      maskNumbers: m['maskNumbers'] ?? true, hideExpiryOnDeck: m['hideExpiryOnDeck'] ?? false,
      notificationsOn: m['notificationsOn'] ?? true, remindDays: List<int>.from(m['remindDays'] ?? [7, 1]),
      remindHour: m['remindHour'] ?? 9, frequency: m['frequency'] ?? 'once', lastBackup: m['lastBackup'],
      autoBackup: m['autoBackup'] ?? false, backupEveryDays: m['backupEveryDays'] ?? 7, backupKeep: m['backupKeep'] ?? 5,
      backupDir: m['backupDir'], backupPassword: m['backupPassword'], lastAutoBackup: m['lastAutoBackup'],
      widgetOn: m['widgetOn'] ?? false, widgetAmounts: m['widgetAmounts'] ?? false, budgetAlerts: m['budgetAlerts'] ?? true);
}
