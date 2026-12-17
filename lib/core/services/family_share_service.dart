import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show kIsWeb, debugPrint;
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
import 'package:sqflite/sqflite.dart';
import '../database/db_helper.dart';

class FamilyShareInfo {
  final bool isSignedIn;
  final String? uid;
  final String? email;
  final String? displayName;
  final String? householdId;
  final String? inviteCode;
  final int memberCount;
  final bool isOwner;

  const FamilyShareInfo({
    required this.isSignedIn,
    this.uid,
    this.email,
    this.displayName,
    this.householdId,
    this.inviteCode,
    this.memberCount = 1,
    this.isOwner = false,
  });

  bool get hasHousehold => householdId != null && householdId!.isNotEmpty;
}

class FamilyShareService {
  static const _prefHouseholdId = 'family_household_id';
  static const _prefInviteCode = 'family_invite_code';

  static StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _householdSub;
  static StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _helpersSub;
  static StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _historiesSub;
  static StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _leavesSub;
  static StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _payrollsSub;

  static String? _activeListeningHouseholdId;
  static void Function()? _onRemoteDataUpdatedCallback;
  static void Function(FamilyShareInfo info)? _onHouseholdUpdatedCallback;

  static Timer? _autoPushTimer;
  static bool _isApplyingRemote = false;
  static DateTime? _ignoreAutoPushUntil;
  static bool _isPushing = false;
  static bool _pendingPushAfterCurrent = false;
  static String? _lastPushedPayloadHash;

  static FirebaseAuth get _auth => FirebaseAuth.instance;
  static FirebaseFirestore get _firestore => FirebaseFirestore.instance;

  static User? get currentUser {
    try {
      return _auth.currentUser;
    } catch (_) {
      return null;
    }
  }

  static Future<String?> getSavedHouseholdId() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_prefHouseholdId);
  }

  static bool get _shouldSuppressAutoPush {
    if (_isApplyingRemote) return true;
    final until = _ignoreAutoPushUntil;
    if (until != null && DateTime.now().isBefore(until)) {
      return true;
    }
    return false;
  }

  /// 本地 SQLite 有任何新增／修改／刪除時呼叫，1.2 秒內合併連續改動後自動背景同步上雲端
  static void scheduleAutoPush() {
    if (_shouldSuppressAutoPush) return;
    _autoPushTimer?.cancel();
    _autoPushTimer = Timer(const Duration(milliseconds: 1200), () {
      _executeAutoPush();
    });
  }

  static Future<void> _executeAutoPush() async {
    if (_shouldSuppressAutoPush || currentUser == null) return;
    final householdId = await getSavedHouseholdId();
    if (householdId == null || householdId.isEmpty) return;

    if (_isPushing) {
      _pendingPushAfterCurrent = true;
      return;
    }

    _isPushing = true;
    try {
      await pushAllLocalToCloud(
        explicitHouseholdId: householdId,
        skipIfUnchanged: true,
      );
    } catch (e) {
      debugPrint('⚠️ 家庭共享自動同步略過: $e');
    } finally {
      _isPushing = false;
      if (_pendingPushAfterCurrent) {
        _pendingPushAfterCurrent = false;
        scheduleAutoPush();
      }
    }
  }

  /// 刪除本地紀錄時，同步刪除 Firestore 對應文件，避免被其他成員重新拉回舊紀錄
  static Future<void> deleteRemoteDoc(String collectionName, int id) async {
    if (_shouldSuppressAutoPush || currentUser == null) return;
    final householdId = await getSavedHouseholdId();
    if (householdId == null || householdId.isEmpty) return;
    try {
      _lastPushedPayloadHash = null;
      await _firestore
          .collection('households')
          .doc(householdId)
          .collection(collectionName)
          .doc('$id')
          .delete();
    } catch (e) {
      debugPrint('⚠️ 家庭共享刪除遠端文件略過 ($collectionName/$id): $e');
    }
  }

  static Future<FamilyShareInfo> getStatus() async {
    final user = currentUser;
    if (user == null) {
      return const FamilyShareInfo(isSignedIn: false);
    }

    final prefs = await SharedPreferences.getInstance();
    String? householdId = prefs.getString(_prefHouseholdId);
    String? inviteCode = prefs.getString(_prefInviteCode);
    int memberCount = 1;
    bool isOwner = false;

    try {
      if (householdId == null || householdId.isEmpty) {
        final query = await _firestore
            .collection('households')
            .where('memberUids', arrayContains: user.uid)
            .limit(1)
            .get();
        if (query.docs.isNotEmpty) {
          final doc = query.docs.first;
          householdId = doc.id;
          inviteCode = doc.data()['inviteCode'] as String?;
          await prefs.setString(_prefHouseholdId, householdId);
          if (inviteCode != null) {
            await prefs.setString(_prefInviteCode, inviteCode);
          }
        }
      }

      if (householdId != null && householdId.isNotEmpty) {
        final doc = await _firestore.collection('households').doc(householdId).get();
        if (doc.exists) {
          final data = doc.data()!;
          inviteCode = data['inviteCode'] as String?;
          final members = List<String>.from(data['memberUids'] ?? []);
          if (!members.contains(user.uid)) {
            await prefs.remove(_prefHouseholdId);
            await prefs.remove(_prefInviteCode);
            householdId = null;
            inviteCode = null;
          } else {
            memberCount = members.length;
            isOwner = data['ownerUid'] == user.uid;
            if (inviteCode != null) {
              await prefs.setString(_prefInviteCode, inviteCode);
            }
          }
        } else {
          await prefs.remove(_prefHouseholdId);
          await prefs.remove(_prefInviteCode);
          householdId = null;
          inviteCode = null;
        }
      }
    } catch (_) {}

    return FamilyShareInfo(
      isSignedIn: true,
      uid: user.uid,
      email: user.email,
      displayName: user.displayName,
      householdId: householdId,
      inviteCode: inviteCode,
      memberCount: memberCount,
      isOwner: isOwner,
    );
  }

  // ---------------------------------------------------------------------------
  // 1. Apple & Google 一鍵登入
  // ---------------------------------------------------------------------------

  static String _generateNonce([int length = 32]) {
    const charset =
        '0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._';
    final random = Random.secure();
    return List.generate(length, (_) => charset[random.nextInt(charset.length)])
        .join();
  }

  static String _sha256ofString(String input) {
    final bytes = utf8.encode(input);
    final digest = sha256.convert(bytes);
    return digest.toString();
  }

  static Future<UserCredential> signInWithApple() async {
    final rawNonce = _generateNonce();
    final nonce = _sha256ofString(rawNonce);

    final appleCredential = await SignInWithApple.getAppleIDCredential(
      scopes: [
        AppleIDAuthorizationScopes.email,
        AppleIDAuthorizationScopes.fullName,
      ],
      nonce: nonce,
    );

    final idToken = appleCredential.identityToken;
    if (idToken == null || idToken.isEmpty) {
      throw Exception('無法從 Apple 取得 identityToken');
    }

    final oauthCredential = OAuthProvider('apple.com').credential(
      idToken: idToken,
      accessToken: appleCredential.authorizationCode,
      rawNonce: rawNonce,
    );

    return await _auth.signInWithCredential(oauthCredential);
  }

  static Future<UserCredential> signInWithGoogle() async {
    final googleSignIn = GoogleSignIn.instance;
    await googleSignIn.initialize();
    final account = await googleSignIn.authenticate();
    final googleAuth = account.authentication;

    final credential = GoogleAuthProvider.credential(
      idToken: googleAuth.idToken,
    );

    return await _auth.signInWithCredential(credential);
  }

  static Future<void> signOut() async {
    await stopRealtimeSync();
    _lastPushedPayloadHash = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefHouseholdId);
    await prefs.remove(_prefInviteCode);
    await _auth.signOut();
  }

  // ---------------------------------------------------------------------------
  // 2. 建立家庭空間（上傳本地資料） & 透過邀請碼加入
  // ---------------------------------------------------------------------------

  static String _generateInviteCode() {
    final random = Random.secure();
    final code = 100000 + random.nextInt(900000);
    return code.toString();
  }

  static Future<String> createHouseholdAndUploadLocalData() async {
    final user = currentUser;
    if (user == null) {
      throw Exception('請先登入 Apple 或 Google 帳號');
    }

    String inviteCode = _generateInviteCode();
    for (int i = 0; i < 5; i++) {
      final dup = await _firestore
          .collection('households')
          .where('inviteCode', isEqualTo: inviteCode)
          .limit(1)
          .get();
      if (dup.docs.isEmpty) break;
      inviteCode = _generateInviteCode();
    }

    final householdRef = _firestore.collection('households').doc();
    await householdRef.set({
      'ownerUid': user.uid,
      'ownerName': user.displayName ?? user.email ?? 'Owner',
      'inviteCode': inviteCode,
      'memberUids': [user.uid],
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefHouseholdId, householdRef.id);
    await prefs.setString(_prefInviteCode, inviteCode);

    await pushAllLocalToCloud(explicitHouseholdId: householdRef.id);
    return inviteCode;
  }

  static Future<void> joinHouseholdByCode(String code) async {
    final user = currentUser;
    if (user == null) {
      throw Exception('請先登入 Apple 或 Google 帳號');
    }

    final cleanCode = code.trim();
    if (cleanCode.length != 6) {
      throw Exception('請輸入 6 位數家庭邀請碼');
    }

    final query = await _firestore
        .collection('households')
        .where('inviteCode', isEqualTo: cleanCode)
        .limit(1)
        .get();

    if (query.docs.isEmpty) {
      throw Exception('找不到此邀請碼，請確認後再試');
    }

    final doc = query.docs.first;
    await doc.reference.update({
      'memberUids': FieldValue.arrayUnion([user.uid]),
      'updatedAt': FieldValue.serverTimestamp(),
    });

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefHouseholdId, doc.id);
    await prefs.setString(_prefInviteCode, cleanCode);

    await pullAllCloudToLocal(doc.id);
  }

  static Future<void> leaveHousehold() async {
    final user = currentUser;
    final householdId = await getSavedHouseholdId();
    if (user != null && householdId != null && householdId.isNotEmpty) {
      try {
        await _firestore.collection('households').doc(householdId).update({
          'memberUids': FieldValue.arrayRemove([user.uid]),
        });
      } catch (_) {}
    }
    await stopRealtimeSync();
    _lastPushedPayloadHash = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefHouseholdId);
    await prefs.remove(_prefInviteCode);
  }

  // ---------------------------------------------------------------------------
  // 3. 本地 SQLite <-> Firestore 全量同步與即時監聽
  // ---------------------------------------------------------------------------

  static Future<void> pushAllLocalToCloud({
    String? explicitHouseholdId,
    bool skipIfUnchanged = false,
  }) async {
    final householdId = explicitHouseholdId ?? await getSavedHouseholdId();
    if (householdId == null || householdId.isEmpty) return;

    final db = await DbHelper.instance.database;
    final helpers = await db.query('helpers');
    final histories = await db.query('contract_history');
    final leaves = await db.query('leave_records');
    final payrolls = await db.query('payroll_records');

    final payloadJson = jsonEncode({
      'h': helpers,
      'c': histories,
      'l': leaves,
      'p': payrolls,
    });
    final payloadHash = _sha256ofString(payloadJson);

    if (skipIfUnchanged && _lastPushedPayloadHash == payloadHash) {
      return;
    }

    final baseRef = _firestore.collection('households').doc(householdId);
    final batch = _firestore.batch();

    for (final row in helpers) {
      final docRef = baseRef.collection('helpers').doc('${row['id']}');
      batch.set(docRef, Map<String, dynamic>.from(row));
    }

    for (final row in histories) {
      final docRef = baseRef.collection('contract_history').doc('${row['id']}');
      batch.set(docRef, Map<String, dynamic>.from(row));
    }

    for (final row in leaves) {
      final docRef = baseRef.collection('leave_records').doc('${row['id']}');
      batch.set(docRef, Map<String, dynamic>.from(row));
    }

    for (final row in payrolls) {
      final docRef = baseRef.collection('payroll_records').doc('${row['id']}');
      batch.set(docRef, Map<String, dynamic>.from(row));
    }

    batch.update(baseRef, {'updatedAt': FieldValue.serverTimestamp()});
    await batch.commit();
    _lastPushedPayloadHash = payloadHash;
    debugPrint('✅ 家庭共享同步完成');
  }

  static Future<void> pullAllCloudToLocal([String? explicitHouseholdId]) async {
    final householdId = explicitHouseholdId ?? await getSavedHouseholdId();
    if (householdId == null || householdId.isEmpty) return;

    final db = await DbHelper.instance.database;
    final baseRef = _firestore.collection('households').doc(householdId);

    final helpersSnap = await baseRef.collection('helpers').get();
    final historiesSnap = await baseRef.collection('contract_history').get();
    final leavesSnap = await baseRef.collection('leave_records').get();
    final payrollsSnap = await baseRef.collection('payroll_records').get();

    _isApplyingRemote = true;
    _ignoreAutoPushUntil = DateTime.now().add(const Duration(seconds: 2));
    try {
      await db.transaction((txn) async {
        await txn.delete('helpers');
        await txn.delete('contract_history');
        await txn.delete('leave_records');
        await txn.delete('payroll_records');

        for (final doc in helpersSnap.docs) {
          await txn.insert(
            'helpers',
            doc.data(),
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
        for (final doc in historiesSnap.docs) {
          await txn.insert(
            'contract_history',
            doc.data(),
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
        for (final doc in leavesSnap.docs) {
          await txn.insert(
            'leave_records',
            doc.data(),
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
        for (final doc in payrollsSnap.docs) {
          await txn.insert(
            'payroll_records',
            doc.data(),
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      });
      final helpers = await db.query('helpers');
      final histories = await db.query('contract_history');
      final leaves = await db.query('leave_records');
      final payrolls = await db.query('payroll_records');
      _lastPushedPayloadHash = _sha256ofString(
        jsonEncode({'h': helpers, 'c': histories, 'l': leaves, 'p': payrolls}),
      );
    } finally {
      _isApplyingRemote = false;
    }
  }

  /// 單例監聽器：若已正在監聽同一個 householdId，只更新回調函數而不重建 Firestore 連線
  static Future<void> startRealtimeSync({
    required void Function() onRemoteDataUpdated,
    void Function(FamilyShareInfo info)? onHouseholdUpdated,
  }) async {
    final householdId = await getSavedHouseholdId();
    final user = currentUser;
    if (householdId == null || householdId.isEmpty || user == null) {
      await stopRealtimeSync();
      return;
    }

    _onRemoteDataUpdatedCallback = onRemoteDataUpdated;
    if (onHouseholdUpdated != null) {
      _onHouseholdUpdatedCallback = onHouseholdUpdated;
    }

    if (_activeListeningHouseholdId == householdId && _helpersSub != null) {
      return;
    }

    await stopRealtimeSync();
    _activeListeningHouseholdId = householdId;
    _onRemoteDataUpdatedCallback = onRemoteDataUpdated;
    if (onHouseholdUpdated != null) {
      _onHouseholdUpdatedCallback = onHouseholdUpdated;
    }

    final baseRef = _firestore.collection('households').doc(householdId);

    _householdSub = baseRef.snapshots().listen((docSnap) async {
      final prefs = await SharedPreferences.getInstance();
      if (!docSnap.exists) {
        await prefs.remove(_prefHouseholdId);
        await prefs.remove(_prefInviteCode);
        await stopRealtimeSync();
        _onHouseholdUpdatedCallback?.call(
          FamilyShareInfo(
            isSignedIn: true,
            uid: user.uid,
            email: user.email,
            displayName: user.displayName,
          ),
        );
        return;
      }

      final data = docSnap.data()!;
      final members = List<String>.from(data['memberUids'] ?? []);
      if (!members.contains(user.uid)) {
        await prefs.remove(_prefHouseholdId);
        await prefs.remove(_prefInviteCode);
        await stopRealtimeSync();
        _onHouseholdUpdatedCallback?.call(
          FamilyShareInfo(
            isSignedIn: true,
            uid: user.uid,
            email: user.email,
            displayName: user.displayName,
          ),
        );
        return;
      }

      final inviteCode = data['inviteCode'] as String?;
      if (inviteCode != null) {
        await prefs.setString(_prefInviteCode, inviteCode);
      }

      _onHouseholdUpdatedCallback?.call(
        FamilyShareInfo(
          isSignedIn: true,
          uid: user.uid,
          email: user.email,
          displayName: user.displayName,
          householdId: docSnap.id,
          inviteCode: inviteCode,
          memberCount: members.length,
          isOwner: data['ownerUid'] == user.uid,
        ),
      );
    });

    Future<void> applyCollectionSnapshot(
      String tableName,
      QuerySnapshot<Map<String, dynamic>> snap,
    ) async {
      if (snap.metadata.hasPendingWrites || snap.docChanges.isEmpty) return;
      _isApplyingRemote = true;
      _ignoreAutoPushUntil = DateTime.now().add(const Duration(seconds: 2));
      try {
        final db = await DbHelper.instance.database;
        await db.transaction((txn) async {
          for (final change in snap.docChanges) {
            if (change.type == DocumentChangeType.removed) {
              final id = int.tryParse(change.doc.id);
              if (id != null) {
                await txn.delete(tableName, where: 'id = ?', whereArgs: [id]);
              }
            } else if (change.doc.data() != null) {
              await txn.insert(
                tableName,
                change.doc.data()!,
                conflictAlgorithm: ConflictAlgorithm.replace,
              );
            }
          }
        });
      } finally {
        _isApplyingRemote = false;
      }
      _onRemoteDataUpdatedCallback?.call();
    }

    _helpersSub = baseRef
        .collection('helpers')
        .snapshots()
        .listen((snap) => applyCollectionSnapshot('helpers', snap));

    _historiesSub = baseRef
        .collection('contract_history')
        .snapshots()
        .listen((snap) => applyCollectionSnapshot('contract_history', snap));

    _leavesSub = baseRef
        .collection('leave_records')
        .snapshots()
        .listen((snap) => applyCollectionSnapshot('leave_records', snap));

    _payrollsSub = baseRef
        .collection('payroll_records')
        .snapshots()
        .listen((snap) => applyCollectionSnapshot('payroll_records', snap));
  }

  static Future<void> stopRealtimeSync() async {
    _autoPushTimer?.cancel();
    _autoPushTimer = null;
    _activeListeningHouseholdId = null;
    await _householdSub?.cancel();
    await _helpersSub?.cancel();
    await _historiesSub?.cancel();
    await _leavesSub?.cancel();
    await _payrollsSub?.cancel();
    _householdSub = null;
    _helpersSub = null;
    _historiesSub = null;
    _leavesSub = null;
    _payrollsSub = null;
  }

  static bool get supportsAppleSignIn =>
      !kIsWeb && (Platform.isIOS || Platform.isMacOS);
}
