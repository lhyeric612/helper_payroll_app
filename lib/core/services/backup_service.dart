import 'dart:async';
import 'dart:io';
import 'package:extension_google_sign_in_as_googleapis_auth/extension_google_sign_in_as_googleapis_auth.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:icloud_storage/icloud_storage.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import '../database/db_helper.dart';

class BackupService {
  static const String _dbFileName = 'helper_payroll.db';

  // TODO: 換成你喺 Xcode Signing & Capabilities 設定嘅 iCloud Container ID
  static const String _iCloudContainerId = 'iCloud.com.ericlai.helperpayroll';

  static bool _googleInitialized = false;
  static const List<String> _driveScopes = [drive.DriveApi.driveAppdataScope];

  static Future<String> _getDbPath() async {
    final dbFolder = await getDatabasesPath();
    return p.join(dbFolder, _dbFileName);
  }

  /// 一鍵備份至雲端 (iOS/macOS -> iCloud, Android -> Google Drive)
  static Future<bool> exportBackup() async {
    if (kIsWeb) return false;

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
        return true;
      } else if (Platform.isAndroid) {
        await _uploadToGoogleDrive(tempUploadPath);
        return true;
      }
      return false;
    } finally {
      final tempFile = File(tempUploadPath);
      if (await tempFile.exists()) {
        await tempFile.delete();
      }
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

      // 關閉現有資料庫連線並覆蓋
      await DbHelper.instance.closeDatabase();
      final dbPath = await _getDbPath();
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

  static Future<drive.DriveApi> _getDriveApi() async {
    final signIn = GoogleSignIn.instance;
    if (!_googleInitialized) {
      await signIn.initialize(
        serverClientId: '810500447771-q75g2h5h0vjoc8lip2pdo8fob7iqk4oh.apps.googleusercontent.com',
      );
      _googleInitialized = true;
    }

    // 嘗試靜默登入，失敗就彈出 Google 登入視窗
    final account = await signIn.attemptLightweightAuthentication() ??
        await signIn.authenticate();

    // 取得 Google Drive appDataFolder 授權
    final auth =
        await account.authorizationClient.authorizationForScopes(_driveScopes) ??
            await account.authorizationClient.authorizeScopes(_driveScopes);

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

  static Future<void> _uploadToGoogleDrive(String localFilePath) async {
    final api = await _getDriveApi();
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
