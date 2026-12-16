import 'dart:async';
import 'dart:io';
import 'package:extension_google_sign_in_as_googleapis_auth/extension_google_sign_in_as_googleapis_auth.dart';
import 'package:flutter/foundation.dart' show kIsWeb, debugPrint;
import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:icloud_storage/icloud_storage.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import '../database/db_helper.dart';

class BackupService {
  static const String _dbFileName = 'helper_payroll.db';
  static const String _iCloudContainerId = 'iCloud.com.ericlai.helperpayroll';
  static const String _lastBackupKey = 'last_auto_backup_ms';
  static const String _autoBackupEnabledKey = 'auto_backup_enabled';

  static bool _googleInitialized = false;
  static bool _isAutoBackingUp = false;
  static const List<String> _driveScopes = [drive.DriveApi.driveAppdataScope];

  static Future<String> _getDbPath() async {
    final dbFolder = await getDatabasesPath();
    return p.join(dbFolder, _dbFileName);
  }

  /// 強制將 SQLite WAL 暫存日誌合併寫入主 .db 檔案，確保最新月曆及出糧紀錄完整包含在備份內
  static Future<void> _checkpointDatabase() async {
    try {
      final db = await DbHelper.instance.database;
      await db.rawQuery('PRAGMA wal_checkpoint(TRUNCATE);');
    } catch (e) {
      debugPrint('⚠️ WAL checkpoint skipped: $e');
    }
  }

  /// 清除殘留的 -wal 與 -shm 檔案，防止還原後被舊暫存日誌覆蓋
  static Future<void> _deleteWalFiles(String dbPath) async {
    for (final suffix in ['-wal', '-shm']) {
      final sideFile = File('$dbPath$suffix');
      if (await sideFile.exists()) {
        await sideFile.delete();
      }
    }
  }

  /// 讀取自動備份開關狀態（預設為開啟 true）
  static Future<bool> isAutoBackupEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_autoBackupEnabledKey) ?? true;
  }

  /// 設定自動備份開關狀態
  static Future<void> setAutoBackupEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_autoBackupEnabledKey, enabled);
  }

  /// 讀取上次成功備份時間（未曾備份過則回傳 null）
  static Future<DateTime?> getLastBackupTime() async {
    final prefs = await SharedPreferences.getInstance();
    final ms = prefs.getInt(_lastBackupKey);
    if (ms == null || ms == 0) return null;
    return DateTime.fromMillisecondsSinceEpoch(ms);
  }

  /// 一鍵備份至雲端 (iOS/macOS -> iCloud, Android -> Google Drive)
  static Future<bool> exportBackup() async {
    if (kIsWeb) return false;

    await _checkpointDatabase();

    final dbPath = await _getDbPath();
    final dbFile = File(dbPath);
    if (!await dbFile.exists()) return false;

    // 先複製一份到暫存目錄再上傳，避免讀取鎖定中的資料庫
    final tempDir = await getTemporaryDirectory();
    final tempUploadPath = p.join(tempDir.path, 'upload_$_dbFileName');
    await dbFile.copy(tempUploadPath);

    try {
      if (Platform.isIOS || Platform.isMacOS) {
        await _uploadToICloud(tempUploadPath);
      } else if (Platform.isAndroid) {
        await _uploadToGoogleDrive(tempUploadPath);
      } else {
        return false;
      }

      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_lastBackupKey, DateTime.now().millisecondsSinceEpoch);
      return true;
    } finally {
      final tempFile = File(tempUploadPath);
      if (await tempFile.exists()) {
        await tempFile.delete();
      }
    }
  }

  /// 靜默自動備份
  /// [force] 為 true 時（例如出糧後）強制執行；為 false 時（例如開 App）檢查是否超過 24 小時
  static Future<void> autoBackup({bool force = false}) async {
    if (kIsWeb || _isAutoBackingUp) return;

    try {
      final prefs = await SharedPreferences.getInstance();
      final isEnabled = prefs.getBool(_autoBackupEnabledKey) ?? true;
      if (!isEnabled) return;

      final lastMs = prefs.getInt(_lastBackupKey) ?? 0;
      final nowMs = DateTime.now().millisecondsSinceEpoch;

      // 如果唔係強制備份，且距離上次備份未夠 24 小時，就跳過
      if (!force &&
          (nowMs - lastMs) < const Duration(hours: 24).inMilliseconds) {
        return;
      }

      _isAutoBackingUp = true;

      await _checkpointDatabase();

      final dbPath = await _getDbPath();
      final dbFile = File(dbPath);
      if (!await dbFile.exists()) return;

      final tempDir = await getTemporaryDirectory();
      final tempUploadPath = p.join(tempDir.path, 'auto_upload_$_dbFileName');
      await dbFile.copy(tempUploadPath);

      try {
        if (Platform.isIOS || Platform.isMacOS) {
          await _uploadToICloud(tempUploadPath);
        } else if (Platform.isAndroid) {
          await _uploadToGoogleDrive(tempUploadPath, silentOnly: true);
        } else {
          return;
        }
        await prefs.setInt(_lastBackupKey, nowMs);
        debugPrint('✅ 自動靜默備份完成');
      } finally {
        final tempFile = File(tempUploadPath);
        if (await tempFile.exists()) {
          await tempFile.delete();
        }
      }
    } catch (e) {
      // 靜默失敗，只印 Log 唔彈 Error 阻礙用戶
      debugPrint('⚠️ 自動靜默備份略過或失敗: $e');
    } finally {
      _isAutoBackingUp = false;
    }
  }

  /// 一鍵從雲端還原 (iOS/macOS -> iCloud, Android -> Google Drive)
  static Future<bool> restoreBackup() async {
    if (kIsWeb) return false;

    final tempDir = await getTemporaryDirectory();
    final tempDownloadPath = p.join(tempDir.path, 'restore_$_dbFileName');
    final tempFile = File(tempDownloadPath);
    if (await tempFile.exists()) {
      await tempFile.delete();
    }

    try {
      if (Platform.isIOS || Platform.isMacOS) {
        await _downloadFromICloud(tempDownloadPath);
      } else if (Platform.isAndroid) {
        final found = await _downloadFromGoogleDrive(tempDownloadPath);
        if (!found) return false;
      } else {
        return false;
      }

      if (!await tempFile.exists()) return false;

      // 驗證下載檔案是否為有效的 SQLite 資料庫
      final headerBytes = await tempFile.openRead(0, 16).first;
      final headerStr = String.fromCharCodes(headerBytes);
      if (!headerStr.startsWith('SQLite format 3')) {
        throw Exception('Invalid SQLite backup file');
      }

      // 關閉現有資料庫連線、清除舊 WAL 日誌並覆蓋主資料庫
      await DbHelper.instance.closeDatabase();
      final dbPath = await _getDbPath();
      await _deleteWalFiles(dbPath);
      await tempFile.copy(dbPath);

      return true;
    } finally {
      if (await tempFile.exists()) {
        await tempFile.delete();
      }
    }
  }

  // ==========================================
  // iCloud 實作 (iOS / macOS)
  // ==========================================

  static Future<void> _uploadToICloud(String localFilePath) async {
    final completer = Completer<void>();
    await ICloudStorage.upload(
      containerId: _iCloudContainerId,
      filePath: localFilePath,
      destinationRelativePath: _dbFileName,
      onProgress: (stream) {
        stream.listen(
          (_) {},
          onDone: () {
            if (!completer.isCompleted) completer.complete();
          },
          onError: (e) {
            if (!completer.isCompleted) completer.completeError(e);
          },
        );
      },
    );
    await completer.future;
  }

  static Future<void> _downloadFromICloud(String destinationPath) async {
    final completer = Completer<void>();
    await ICloudStorage.download(
      containerId: _iCloudContainerId,
      relativePath: _dbFileName,
      destinationFilePath: destinationPath,
      onProgress: (stream) {
        stream.listen(
          (_) {},
          onDone: () {
            if (!completer.isCompleted) completer.complete();
          },
          onError: (e) {
            if (!completer.isCompleted) completer.completeError(e);
          },
        );
      },
    );
    await completer.future;
  }

  // ==========================================
  // Google Drive 實作 (Android appDataFolder)
  // ==========================================

  static Future<drive.DriveApi> _getDriveApi({bool silentOnly = false}) async {
    final signIn = GoogleSignIn.instance;
    if (!_googleInitialized) {
      await signIn.initialize(
        serverClientId:
            '810500447771-q75g2h5h0vjoc8lip2pdo8fob7iqk4oh.apps.googleusercontent.com',
      );
      _googleInitialized = true;
    }

    // 嘗試靜默登入；若非靜默模式且失敗，才彈出 Google 登入視窗
    final account = silentOnly
        ? await signIn.attemptLightweightAuthentication()
        : (await signIn.attemptLightweightAuthentication() ??
            await signIn.authenticate());

    if (account == null) {
      throw Exception('Google Sign-In cancelled or silent auth unavailable');
    }

    // 取得 Google Drive appDataFolder 授權
    final auth = silentOnly
        ? await account.authorizationClient.authorizationForScopes(_driveScopes)
        : (await account.authorizationClient
                .authorizationForScopes(_driveScopes) ??
            await account.authorizationClient.authorizeScopes(_driveScopes));

    if (auth == null) {
      throw Exception('Google Drive scope authorization unavailable');
    }

    final authClient = auth.authClient(scopes: _driveScopes);
    return drive.DriveApi(authClient);
  }

  static Future<String?> _findGoogleDriveBackupId(drive.DriveApi api) async {
    final fileList = await api.files.list(
      spaces: 'appDataFolder',
      q: "name = '$_dbFileName' and trashed = false",
      $fields: 'files(id, name)',
    );
    final files = fileList.files;
    if (files == null || files.isEmpty) return null;
    return files.first.id;
  }

  static Future<void> _uploadToGoogleDrive(
    String localFilePath, {
    bool silentOnly = false,
  }) async {
    final api = await _getDriveApi(silentOnly: silentOnly);
    final file = File(localFilePath);
    final media = drive.Media(file.openRead(), await file.length());
    final existingId = await _findGoogleDriveBackupId(api);

    if (existingId != null) {
      // 覆蓋現有備份
      await api.files.update(
        drive.File(),
        existingId,
        uploadMedia: media,
      );
    } else {
      // 建立新備份於 appDataFolder
      final driveFile = drive.File()
        ..name = _dbFileName
        ..parents = ['appDataFolder'];
      await api.files.create(driveFile, uploadMedia: media);
    }
  }

  static Future<bool> _downloadFromGoogleDrive(String destinationPath) async {
    final api = await _getDriveApi();
    final existingId = await _findGoogleDriveBackupId(api);
    if (existingId == null) return false;

    final media = await api.files.get(
      existingId,
      downloadOptions: drive.DownloadOptions.fullMedia,
    ) as drive.Media;

    final destFile = File(destinationPath);
    final sink = destFile.openWrite();
    await media.stream.pipe(sink);
    await sink.close();
    return true;
  }
}
