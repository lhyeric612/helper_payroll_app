import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';

class DbHelper {
  static final DbHelper instance = DbHelper._init();
  static Database? _database;

  DbHelper._init();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB('helper_payroll.db');
    return _database!;
  }

  Future<Database> _initDB(String filePath) async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, filePath);

    return await openDatabase(
      path,
      version: 1,
      onCreate: _createDB,
    );
  }

  Future<void> _createDB(Database db, int version) async {
    // 1. 姐姐基本資料表
    await db.execute('''
      CREATE TABLE helpers (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        start_date TEXT NOT NULL,
        monthly_salary REAL NOT NULL,
        food_allowance REAL NOT NULL,
        rest_day_of_week INTEGER NOT NULL, -- 1=Mon ... 7=Sun
        visa_expiry TEXT
      )
    ''');

    // 2. 假期與補假紀錄表
    await db.execute('''
      CREATE TABLE leave_records (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        helper_id INTEGER NOT NULL,
        date TEXT NOT NULL,
        type TEXT NOT NULL, -- 'ANNUAL', 'STATUTORY', 'REST_DAY', 'SICK', 'WORK_ON_HOLIDAY'
        is_compensated INTEGER DEFAULT 0, -- 0=未補假, 1=已補假
        compensated_date TEXT,
        deadline_date TEXT,
        note TEXT
      )
    ''');

    // 3. 糧單紀錄表
    await db.execute('''
      CREATE TABLE payroll_records (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        helper_id INTEGER NOT NULL,
        pay_month TEXT NOT NULL, -- e.g. '2026-12'
        base_salary REAL NOT NULL,
        food_allowance REAL NOT NULL,
        bonus REAL DEFAULT 0,
        deduction REAL DEFAULT 0,
        net_pay REAL NOT NULL,
        is_paid INTEGER DEFAULT 0,
        paid_date TEXT
      )
    ''');
  }

  // --- CRUD 範例 ---
  Future<int> insertHelper(Map<String, dynamic> row) async {
    final db = await instance.database;
    return await db.insert('helpers', row);
  }

  Future<List<Map<String, dynamic>>> getHelpers() async {
    final db = await instance.database;
    return await db.query('helpers');
  }

  Future<int> insertLeaveRecord(Map<String, dynamic> row) async {
    final db = await instance.database;
    return await db.insert('leave_records', row);
  }

  Future<List<Map<String, dynamic>>> getPendingCompensations(int helperId) async {
    final db = await instance.database;
    return await db.query(
      'leave_records',
      where: 'helper_id = ? AND type = ? AND is_compensated = 0',
      whereArgs: [helperId, 'WORK_ON_HOLIDAY'],
      orderBy: 'deadline_date ASC',
    );
  }

  Future<int> insertPayroll(Map<String, dynamic> row) async {
    final db = await instance.database;
    return await db.insert('payroll_records', row);
  }

  /// 讀取第一位僱員資料
  Future<Map<String, dynamic>?> getFirstHelper() async {
    final db = await instance.database;
    final res = await db.query('helpers', limit: 1);
    if (res.isNotEmpty) return res.first;
    return null;
  }

  /// 更新（或首次新增）第一位僱員資料
  Future<void> saveFirstHelper(Map<String, dynamic> row) async {
    final db = await instance.database;
    final existing = await getFirstHelper();
    if (existing == null) {
      await db.insert('helpers', row);
    } else {
      await db.update(
        'helpers',
        row,
        where: 'id = ?',
        whereArgs: [existing['id']],
      );
    }
  }

  /// 標記假期為「已補假」
  Future<int> markLeaveCompensated(int id, String compensatedDate) async {
    final db = await instance.database;
    return await db.update(
      'leave_records',
      {
        'is_compensated': 1,
        'compensated_date': compensatedDate,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// 讀取過往出糧紀錄（由新到舊）
  Future<List<Map<String, dynamic>>> getPayrollHistory(int helperId) async {
    final db = await instance.database;
    return await db.query(
      'payroll_records',
      where: 'helper_id = ?',
      whereArgs: [helperId],
      orderBy: 'pay_month DESC, id DESC',
    );
  }

  /// 檢查指定月份是否已有出糧紀錄
  Future getPayrollByMonth(int helperId, String payMonth) async {
    final db = await instance.database;
    final res = await db.query(
      'payroll_records',
      where: 'helper_id = ? AND pay_month = ?',
      whereArgs: [helperId, payMonth],
      limit: 1,
    );
    if (res.isNotEmpty) return res.first;
    return null;
  }

  /// 更新現有出糧紀錄
  Future<int> updatePayroll(int id, Map<String, dynamic> row) async {
    final db = await instance.database;
    return await db.update(
      'payroll_records',
      row,
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// 刪除指定出糧紀錄
  Future<int> deletePayroll(int id) async {
    final db = await instance.database;
    return await db.delete(
      'payroll_records',
      where: 'id = ?',
      whereArgs: [id],
    );
  }
}
