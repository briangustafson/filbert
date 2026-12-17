/// Keys in the local-only `app_meta` table (m1-design §4.1).
abstract final class AppMetaKeys {
  static const deviceId = 'device_id';

  /// Shown to other devices in conflicts; defaults to the model or the
  /// computer's name (m3-design proposal 5).
  static const deviceName = 'device_name';
  static const autoCropOnAdd = 'auto_crop_on_add';
  static const units = 'units';

  /// How a project's photos are shown: `grid` (default) or `list`.
  static const photosView = 'photos_view';

  /// Which projects the Projects page shows: a `ProjectFilter` name
  /// (m7-design §3.5); missing means all.
  static const projectFilter = 'project_filter';
  static const lastPurgeAt = 'last_purge_at';
  static const pendingCapture = 'pending_capture';

  // Sync (m3-design §4.4).
  static const syncEnabled = 'sync_enabled';

  /// The account's email, for display only.
  static const syncAccount = 'sync_account';
  static const changesPageToken = 'changes_page_token';

  /// The record kinds the pass that saved [changesPageToken] knew, comma
  /// separated (m4-design §4.4).
  static const changesPageTokenKinds = 'changes_page_token_kinds';
  static const lastSyncAt = 'last_sync_at';

  /// The last Drive purge (m3-design §6.5).
  static const lastDrivePurgeAt = 'last_drive_purge_at';

  /// The folder of the last Save to file… (m3-design §3.5).
  static const exportFolder = 'export_folder';

  /// The folder Open ChatGPT last saved photos to (m4-design §5.3).
  static const aiHandoffFolder = 'ai_handoff_folder';

  /// The paper settings of Print setup, as JSON (m5-design §3.5).
  static const printPaper = 'print_paper';
}
