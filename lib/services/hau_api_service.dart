import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:html/parser.dart' as html_parser;
import 'package:crypto/crypto.dart';
import '../models/models.dart';
import 'database_service.dart';
import 'mock_data.dart';
import 'global_api_queue.dart';

// Re-export API classes for easier access
export 'api/schedule_api.dart';
export 'api/grade_api.dart';
export 'api/finance_api.dart';

/// Client HTTP cho mọi request tới server trường. Ở bản debug in thời gian từng request.
/// [reuseConnections] = false: mỗi request mở kết nối mới (TCP + TLS) như http.get();
/// true: giữ kết nối và dùng lại (keep-alive).
class _TimedClient extends http.BaseClient {
  _TimedClient({required this.reuseConnections});
  final bool reuseConnections;
  http.Client? _shared;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final sw = Stopwatch()..start();
    final inner =
        reuseConnections ? (_shared ??= http.Client()) : http.Client();
    final label = '${request.method} ${request.url.path}'
        '${request.url.hasQuery ? '?${request.url.query}' : ''}';
    void done(String result) {
      if (!reuseConnections) inner.close();
      if (kDebugMode) {
        debugPrint('⏱️ [HTTP] $label → $result ${sw.elapsedMilliseconds}ms '
            '(${reuseConnections ? 'reuse' : 'new-conn'})');
      }
    }

    final http.StreamedResponse resp;
    try {
      resp = await inner.send(request);
    } catch (e) {
      done('ERR ${e.runtimeType}');
      rethrow;
    }
    // Tính thời gian đến khi đọc xong body (không chỉ đến khi có header)
    final stream = resp.stream.transform<List<int>>(
      StreamTransformer.fromHandlers(
        handleError: (e, st, sink) {
          done('ERR body ${e.runtimeType}');
          sink.addError(e, st);
        },
        handleDone: (sink) {
          done('${resp.statusCode}');
          sink.close();
        },
      ),
    );
    return http.StreamedResponse(
      stream,
      resp.statusCode,
      contentLength: resp.contentLength,
      request: resp.request,
      headers: resp.headers,
      isRedirect: resp.isRedirect,
      persistentConnection: resp.persistentConnection,
      reasonPhrase: resp.reasonPhrase,
    );
  }
}

/// Loại lỗi khi đồng bộ với server trường.
enum HauSyncError {
  /// Không có mạng, timeout, mất kết nối.
  network,

  /// Server báo sai tài khoản hoặc mật khẩu.
  wrongCredentials,

  /// Không đăng nhập được vì server trả về bất thường (đổi endpoint, 404, 500...).
  authFailed,

  /// Đã đăng nhập nhưng trang dữ liệu trả lỗi (404, 500...).
  server,
}

/// Kết quả [HauApiService.authedGet]: thành công thì có [response], ngược lại có [error].
class HauFetchResult {
  const HauFetchResult.ok(http.Response this.response)
      : error = null,
        detail = null;
  const HauFetchResult.fail(HauSyncError this.error, [this.detail])
      : response = null;

  final http.Response? response;
  final HauSyncError? error;
  final String? detail;
  bool get ok => response != null;
}

class HauApiService {
  static const base = 'https://tinchi.hau.edu.vn';

  /// Client dùng chung cho mọi request tới server trường (xem [_TimedClient]).
  /// Test có thể thay bằng MockClient.
  static http.Client client = _TimedClient(reuseConnections: true);

  static final Map<String, String> _cookies = {};
  static String? _currentMssv;
  static String? get currentMssv => _currentMssv;
  static String? _savedMssv;
  static String? _savedPassword;

  // FIX #1: Mutex cho reauth — tránh Thundering Herd khi nhiều request
  // phát hiện session hết hạn cùng lúc và gọi login song song
  static bool _isReauthing = false;
  static Completer<bool>? _reauthCompleter;

  /// Lý do lần đăng nhập gần nhất thất bại (null nếu thành công).
  static HauSyncError? _lastLoginError;
  static String? _lastLoginMessage;
  static HauSyncError? get lastLoginError => _lastLoginError;
  static String? get lastLoginMessage => _lastLoginMessage;

  /// Server đã báo sai mật khẩu với thông tin đăng nhập đang lưu. Khi true, không tự
  /// đăng nhập lại nữa (tránh gửi login sai liên tục → trường có thể khoá tài khoản),
  /// cho tới khi người dùng đăng nhập lại thành công.
  static bool _credentialsRejected = false;
  static bool get credentialsRejected => _credentialsRejected;

  /// Lần gần nhất biết chắc phiên còn dùng được (đăng nhập OK hoặc server trả dữ liệu thật).
  static DateTime? _lastAuthOkAt;
  /// Tăng mỗi lần đăng nhập thành công — để nhận ra phiên đã được làm mới trong lúc chờ.
  static int _loginGen = 0;

  /// Phiên vừa dùng được trong [maxAge] (phiên server hết hạn sau ~20 phút không dùng).
  static bool sessionRecentlyOk(
          [Duration maxAge = const Duration(minutes: 15)]) =>
      isLoggedIn &&
      _lastAuthOkAt != null &&
      DateTime.now().difference(_lastAuthOkAt!) < maxAge;

  /// Lỗi gom được trong một lần đồng bộ, theo khu vực ("Điểm", "Học phí"...).
  static final Map<String, ({HauSyncError error, String? detail})> _syncErrors =
      {};

  static void resetSyncErrors() => _syncErrors.clear();

  /// Lấy và xoá các lỗi đã gom.
  static Map<String, ({HauSyncError error, String? detail})> takeSyncErrors() {
    final copy = Map.of(_syncErrors);
    _syncErrors.clear();
    return copy;
  }

  static void recordSyncError(String area, HauSyncError error,
      [String? detail]) {
    _syncErrors.putIfAbsent(area, () => (error: error, detail: detail));
  }

  /// GET dữ liệu cần đăng nhập. Không tự theo redirect: phiên hết hạn (302/401/403
  /// hoặc trang login) → đăng nhập lại 1 lần (dùng chung mutex) → gửi lại 1 lần.
  /// Lỗi được ghi vào [recordSyncError] dưới tên [area] (null = không ghi, caller tự xử lý).
  static Future<HauFetchResult> authedGet(
    Uri url, {
    required String? area,
    RequestPriority priority = RequestPriority.normal,
    Map<String, String>? extraHeaders,
  }) async {
    // authHeaders đọc lúc gửi: sau khi đăng nhập lại sẽ có cookie mới
    Future<http.Response> send() => GlobalApiQueue.instance.enqueue(
          () => getNoRedirect(url, headers: {...authHeaders, ...?extraHeaders})
              .timeout(const Duration(seconds: 45)),
          priority: priority,
        );

    HauFetchResult fail(HauSyncError e, [String? detail]) {
      if (area != null) recordSyncError(area, e, detail);
      debugPrint('⚠️ [authedGet] $area ${url.path}: $e ${detail ?? ''}');
      return HauFetchResult.fail(e, detail);
    }

    try {
      final gen = _loginGen;
      var r = await send();
      _saveCookies(r);
      if (isLoginPage(r.body, statusCode: r.statusCode)) {
        // Request khác đã đăng nhập lại xong trong lúc chờ → chỉ cần gửi lại bằng phiên mới
        final reauthed =
            _loginGen != gen ? true : await reauthenticateIfNeeded();
        if (!reauthed) {
          return fail(_lastLoginError ?? HauSyncError.authFailed,
              _lastLoginMessage);
        }
        r = await send();
        _saveCookies(r);
        if (isLoginPage(r.body, statusCode: r.statusCode)) {
          return fail(HauSyncError.authFailed,
              'Vẫn bị chuyển về đăng nhập sau khi đăng nhập lại (HTTP ${r.statusCode})');
        }
      }
      if (r.statusCode != 200) {
        return fail(HauSyncError.server, 'HTTP ${r.statusCode}');
      }
      _lastAuthOkAt = DateTime.now();
      return HauFetchResult.ok(r);
    } on SocketException catch (e) {
      return fail(HauSyncError.network, e.message);
    } on TimeoutException {
      return fail(HauSyncError.network, 'Hết thời gian chờ');
    } on http.ClientException catch (e) {
      return fail(HauSyncError.network, e.message);
    } on HandshakeException catch (e) {
      return fail(HauSyncError.network, e.message);
    } catch (e) {
      return fail(HauSyncError.server, '$e');
    }
  }

  /// Check if an HTML response body or status code indicates session expiration / login page
  static bool isLoginPage(String html, {int statusCode = 200}) {
    if (statusCode == 401 || statusCode == 403) return true;
    // Response từ getNoRedirect: server HAU redirect 302 khi phiên hết hạn
    if (statusCode == 301 || statusCode == 302) return true;
    final lower = html.toLowerCase();
    if (lower.contains('name="password"') ||
        lower.contains('name="username"') ||
        lower.contains('/account/login') ||
        lower.contains('/dangnhap/login') ||
        lower.contains('id="accountlogin"')) {
      return true;
    }
    return false;
  }

  /// Re-authenticate using saved credentials if available.
  /// FIX #1: Sử dụng Completer mutex — chỉ gọi login() 1 lần duy nhất.
  /// Các caller đến sau trong khi reauth đang diễn ra sẽ await
  /// cùng Completer thay vì tự gọi login() riêng.
  static Future<bool> reauthenticateIfNeeded() async {
    // Nếu đã có reauth đang chạy, chờ kết quả của nó thay vì gọi thêm
    if (_isReauthing && _reauthCompleter != null) {
      print('🔄 [Auth] Reauth đang chạy, chờ kết quả (coalesced)...');
      return _reauthCompleter!.future;
    }

    if (_credentialsRejected) {
      print('🔒 [Auth] Mật khẩu đã bị server từ chối → không tự đăng nhập lại');
      return false;
    }

    if (_savedMssv == null || _savedPassword == null) {
      try {
        final creds = await BgCredentials.load();
        if (creds != null) {
          _savedMssv = creds.mssv;
          _savedPassword = creds.pw;
        } else {
          _lastLoginError = HauSyncError.authFailed;
          _lastLoginMessage = 'Không có thông tin đăng nhập đã lưu';
          return false;
        }
      } catch (_) {
        _lastLoginError = HauSyncError.authFailed;
        _lastLoginMessage = 'Không đọc được thông tin đăng nhập đã lưu';
        return false;
      }
    }

    _isReauthing = true;
    final completer = Completer<bool>();
    _reauthCompleter = completer;
    bool success = false;

    try {
      print('🔄 [Auth] Attempting auto-reauth for $_savedMssv...');
      final err = await login(_savedMssv!, _savedPassword!);
      success = (err == null);
      return success;
    } catch (e) {
      print('⚠️ [Auth] Reauth exception: $e');
      return false;
    } finally {
      if (!completer.isCompleted) {
        completer.complete(success);
      }
      _isReauthing = false;
      _reauthCompleter = null;
    }
  }


  static Map<String, String> get _baseHeaders => {
        'User-Agent':
            'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
                'Chrome/146.0.0.0 Safari/537.36 Edg/146.0.0.0',
        'Accept':
            'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
        'Accept-Language': 'vi-VN,vi;q=0.9,en;q=0.8',
        'Accept-Encoding': 'gzip, deflate',
        'Connection': 'keep-alive',
        'Referer': base,
      };

  static String get _cookieHeader =>
      _cookies.entries.map((e) => '${e.key}=${e.value}').join('; ');

  static void _saveCookies(http.Response r) {
    final raw = r.headers['set-cookie'];
    if (raw == null) return;
    for (final part in raw.split(RegExp(r',(?=[^ ])'))) {
      final eq = part.indexOf('=');
      if (eq < 0) continue;
      final name = part.substring(0, eq).trim();
      final rest = part.substring(eq + 1);
      final value = rest.split(';').first.trim();
      if (name.isNotEmpty && value.isNotEmpty) {
        _cookies[name] = value;
      }
    }
  }

  /// GET không tự theo redirect. Khi phiên hết hạn, API lịch học/lịch thi
  /// redirect 302 về /TrangChu/Home (trang 200, không có form login) — nếu tự
  /// theo redirect thì không phân biệt được với "rỗng" thật.
  static Future<http.Response> getNoRedirect(Uri url,
      {Map<String, String>? headers}) async {
    final req = http.Request('GET', url)..followRedirects = false;
    if (headers != null) req.headers.addAll(headers);
    return http.Response.fromStream(await client.send(req));
  }

  // Expose for api/* classes
  static void saveCookies(http.Response r) => _saveCookies(r);
  static Map<String, String> get authHeaders => _authHeaders;

  static Map<String, String> get _authHeaders => {
        ..._baseHeaders,
        if (_cookies.isNotEmpty) 'Cookie': _cookieHeader,
      };

  // ── LOGIN ──────────────────────────────────────────────────

  /// Lấy __RequestVerificationToken từ trang login (ASP.NET anti-forgery).
  /// Trả về token string, hoặc rỗng nếu không tìm thấy.
  static String _parseCsrfToken(String html) {
    final doc = html_parser.parse(html);
    final input = doc.querySelector('input[name="__RequestVerificationToken"]');
    return input?.attributes['value'] ?? '';
  }

  // Trả về null = thành công, trả về String = thông báo lỗi
  static Future<String?> login(String mssv, String password) async {
    try {
      if (mssv == 'admin' && password == 'admin@123') {
        _currentMssv = mssv;
        _savedMssv = mssv;
        _savedPassword = password;
        return null;
      }

      _cookies.clear();

      // Bước 1: GET trang login để lấy cookie session + __RequestVerificationToken
      final r1 = await client
          .get(Uri.parse('$base/DangNhap/Login'), headers: _baseHeaders)
          .timeout(const Duration(seconds: 20));
      _saveCookies(r1);

      // Bước 2: Parse CSRF token từ HTML trang login
      final csrfToken = _parseCsrfToken(r1.body);
      // Nếu không tìm thấy token → thử lấy từ trang gốc (BASE_URL)
      String resolvedToken = csrfToken;
      if (resolvedToken.isEmpty) {
        final r0 = await client
            .get(Uri.parse(base), headers: _baseHeaders)
            .timeout(const Duration(seconds: 20));
        _saveCookies(r0);
        resolvedToken = _parseCsrfToken(r0.body);
      }

      // Bước 3: POST login kèm CSRF token (giống check_endpoint.py)
      final request =
          http.Request('POST', Uri.parse('$base/DangNhap/LoginUser'));
      request.headers.addAll({
        ..._baseHeaders,
        'Content-Type': 'application/x-www-form-urlencoded',
        'Origin': base,
        'Referer': '$base/DangNhap/Login',
        'Cache-Control': 'max-age=0',
        'Upgrade-Insecure-Requests': '1',
        if (_cookies.isNotEmpty) 'Cookie': _cookieHeader,
      });
      request.bodyFields = {
        'Role': '0',
        'UserName': mssv,
        'Password': password,
        if (resolvedToken.isNotEmpty)
          '__RequestVerificationToken': resolvedToken,
      };
      request.followRedirects = false;

      final streamed =
          await client.send(request).timeout(const Duration(seconds: 20));
      final r2 = await http.Response.fromStream(streamed);
      _saveCookies(r2);

      final location = r2.headers['location'] ?? '';

      // Sai mật khẩu → location chứa ?message=...
      if (location.contains('message=')) {
        // Decode message từ URL để hiển thị đúng tiếng Việt
        final uri = Uri.tryParse(location);
        final message =
            uri?.queryParameters['message'] ?? 'Sai tài khoản hoặc mật khẩu';
        return _loginFailed(HauSyncError.wrongCredentials, message);
      }

      // Server không redirect (404/500/200...) → endpoint đổi hoặc lỗi server, không coi là đăng nhập thành công
      if (r2.statusCode != 302) {
        return _loginFailed(HauSyncError.authFailed,
            'Đăng nhập thất bại (HTTP ${r2.statusCode})');
      }

      // Đúng mật khẩu → location không chứa message, redirect về trang chủ
      _currentMssv = mssv;
      _savedMssv = mssv;
      _savedPassword = password;
      _lastLoginError = null;
      _lastLoginMessage = null;
      _credentialsRejected = false;
      _lastAuthOkAt = DateTime.now();
      _loginGen++;
      return null; // null = thành công
    } on SocketException {
      return _loginFailed(HauSyncError.network, 'Không có kết nối mạng');
    } on TimeoutException {
      return _loginFailed(HauSyncError.network, 'Hết thời gian chờ');
    } on http.ClientException {
      return _loginFailed(HauSyncError.network, 'Không có kết nối mạng');
    } catch (e) {
      return _loginFailed(HauSyncError.authFailed, 'Lỗi: $e');
    }
  }

  /// Ghi lại lý do đăng nhập thất bại và trả về [message] (giữ nguyên kiểu trả về của [login]).
  static String _loginFailed(HauSyncError error, String message) {
    _lastLoginError = error;
    _lastLoginMessage = message;
    if (error == HauSyncError.wrongCredentials) _credentialsRejected = true;
    return message;
  }

  static bool get isLoggedIn =>
      (_currentMssv == 'admin') ||
      (_cookies.containsKey('ASP.NET_SessionId') && _currentMssv != null);

  static void logout() {
    _cookies.clear();
    _currentMssv = null;
    _savedMssv = null;
    _savedPassword = null;
    _credentialsRejected = false;
    _lastLoginError = null;
    _lastLoginMessage = null;
    _syncErrors.clear();
    _lastAuthOkAt = null;
  }

  // ── SESSION CHECK ──────────────────────────────────────────

  static Future<bool> checkSession() async {
    try {
      if (_currentMssv == 'admin') return true;

      final r = await GlobalApiQueue.instance.enqueue(
        () => client
            .get(
              Uri.parse('$base/TrangChu/Home'),
              headers: _authHeaders,
            )
            .timeout(const Duration(seconds: 45)),
        priority: RequestPriority.high,
      );
      _saveCookies(r);
      return r.statusCode == 200 && !isLoginPage(r.body);
    } catch (_) {
      return false;
    }
  }

  // ── HTML TABLE PARSER (2D Grid with Rowspan & Colspan Support) ──
  static List<Map<String, String>> parseTable(String html) => _parseTable(html);
  static dynamic parseHtml(String html) => html_parser.parse(html);
  static String hash(String s) => _hash(s);

  /// Parse physical HTML rows into a 2D logical grid supporting both rowspan and colspan.
  static List<List<String>> parseTableGrid(List<dynamic> trs) {
    final grid = <List<String>>[];
    final occupied = <String>{}; // Track occupied coordinates: "$r,$c"

    for (int r = 0; r < trs.length; r++) {
      final tds = trs[r].querySelectorAll('td');
      if (tds.isEmpty) continue;

      int c = 0;
      for (final td in tds) {
        while (occupied.contains('$r,$c')) {
          c++;
        }

        final val = td.text.trim();
        final rs = int.tryParse(td.attributes['rowspan'] ?? '1') ?? 1;
        final cs = int.tryParse(td.attributes['colspan'] ?? '1') ?? 1;

        for (int dr = 0; dr < rs; dr++) {
          final targetRow = r + dr;
          for (int dc = 0; dc < cs; dc++) {
            final targetCol = c + dc;
            occupied.add('$targetRow,$targetCol');

            while (grid.length <= targetRow) {
              grid.add(<String>[]);
            }
            while (grid[targetRow].length <= targetCol) {
              grid[targetRow].add('');
            }
            grid[targetRow][targetCol] = val;
          }
        }
        c += cs;
      }
    }
    return grid;
  }

  static List<Map<String, String>> _parseTable(String html) {
    try {
      final doc = html_parser.parse(html);
      final table = doc.querySelector('table');
      if (table == null) return [];

      final headerCells = table.querySelectorAll('th');
      final headers = headerCells.isNotEmpty
          ? headerCells.map((e) => e.text.trim()).toList()
          : table
                  .querySelector('tr')
                  ?.querySelectorAll('td')
                  .map((e) => e.text.trim())
                  .toList() ??
              [];

      if (headers.isEmpty) return [];

      final trs = table.querySelectorAll('tbody tr');
      if (trs.isEmpty) return [];

      final grid = parseTableGrid(trs);
      final rows = <Map<String, String>>[];

      for (final gridRow in grid) {
        if (gridRow.isEmpty) continue;
        final row = <String, String>{};
        for (var i = 0; i < headers.length && i < gridRow.length; i++) {
          row[headers[i]] = gridRow[i];
        }
        for (var i = 0; i < gridRow.length; i++) {
          row['_col$i'] = gridRow[i];
        }
        if (row.values.any((v) => v.isNotEmpty)) rows.add(row);
      }
      return rows;
    } catch (_) {
      return [];
    }
  }

  static String _hash(String s) => md5.convert(utf8.encode(s)).toString();

  // ── SEED ADMIN MOCK DATA ───────────────────────────────────
  // Nạp toàn bộ dữ liệu mẫu vào DB admin một lần duy nhất (idempotent).
  // An toàn khi gọi nhiều lần — chỉ insert nếu DB admin đang rỗng.
  static Future<void> seedAdminMockData() async {
    if (_currentMssv != 'admin' || !MockData.isEnabled) return;
    final alreadySeeded = await DatabaseService.isAdminSeeded();
    if (alreadySeeded) {
      print('✅ Admin DB đã có data, bỏ qua seed.');
      return;
    }
    print('🌱 Đang seed dữ liệu mẫu vào Admin DB...');

    // 1. Thông tin sinh viên
    await DatabaseService.saveStudent(MockData.student);

    // Dọn dẹp bản ghi lịch học và lịch thi cũ để nạp mới toàn bộ 28 ca học & lịch thi đan xen
    final d = await DatabaseService.db;
    await d.delete('lich_hoc', where: 'is_manual = 0');
    await d.delete('lich_thi', where: 'is_manual = 0');

    // 2. Lịch học
    await ScheduleDb.saveLichHoc(MockData.getLichHoc());

    // 3. Lịch thi
    await ScheduleDb.saveLichThi(MockData.getLichThi());

    // 4. Điểm chi tiết
    final diem = MockData.getDiem();
    final rawList = diem
        .map((d) => {
              'tenMonHoc': d.tenMonHoc,
              'maMonHoc': d.maMonHoc,
              'soTinChi': d.soTinChi,
              'componentScore': d.componentScore,
              'examScore': d.examScore,
              'avgGrade': d.avgGrade,
              'diemTongKet': d.diemTongKet,
              'xepLoai': d.xepLoai,
              'hocKy': d.hocKy,
              'namHoc': d.namHoc,
              'canVote': d.canVote,
              'is_overview': 0,
              'mssv': 'admin',
            })
        .toList();
    await GradeDb.saveDiem(rawList);

    // 4.1 Điểm Overview (Tab Tổng quan)
    final overview = MockData.getDiemOverview();
    final rawOverview = overview
        .map((d) => {
              'tenMonHoc': d.tenMonHoc,
              'maMonHoc': d.maMonHoc,
              'soTinChi': d.soTinChi,
              'componentScore': d.componentScore,
              'examScore': d.examScore,
              'avgGrade': d.avgGrade,
              'diemTongKet': d.diemTongKet,
              'xepLoai': d.xepLoai,
              'hocKy': 0,
              'namHoc': 'Overview',
              'is_overview': 1,
              'mssv': 'admin',
            })
        .toList();
    await GradeDb.saveDiem(rawOverview);

    // 5. Học phí
    await MockData.populateFinance();

    // 6. Tổng kết học tập & Tính toán GPA biểu đồ
    await GradeDb.saveDiemSummary(MockData.getDiemSummary());
    await GradeDb.recalculateSemesterSummaries('admin');

    await DatabaseService.setAdminSeeded(true);
    print(
        '✅ Seed Admin DB hoàn tất (student + lịch + điểm + overview + GPA + học phí).');
  }

  // ── THÔNG TIN SINH VIÊN ────────────────────────────────────

  static Future<Student?> fetchThongTinSinhVien() async {
    try {
      if (_currentMssv == 'admin' && MockData.isEnabled) {
        // Seed toàn bộ data nếu chưa có
        await seedAdminMockData();
        return MockData.student;
      }

      final res = await authedGet(
        Uri.parse('$base/SinhVien/ThongTinSinhVien'),
        area: 'Thông tin sinh viên',
        priority: RequestPriority.critical,
      );
      if (!res.ok) return null;
      final r = res.response!;

      final doc = html_parser.parse(r.body);

      String textById(String id) => doc.getElementById(id)?.text.trim() ?? '';
      String valueById(String id) =>
          doc.getElementById(id)?.attributes['value']?.trim() ?? '';

      String spanAfterLabel(String labelText) {
        for (final span in doc.querySelectorAll('span.NoiDungHoSo')) {
          if (span.text.trim().contains(labelText)) {
            final next = span.nextElementSibling;
            if (next != null) return next.text.trim();
          }
        }
        return '';
      }

      String getField(List<String> ids) {
        for (final id in ids) {
          final v = valueById(id);
          if (v.isNotEmpty) return v;
          final t = textById(id);
          if (t.isNotEmpty) return t;
        }
        return '';
      }

      final student = Student(
        mssv: getField(['lblMaSinhVien', 'txtMaSinhVien']).isNotEmpty
            ? getField(['lblMaSinhVien', 'txtMaSinhVien'])
            : (_currentMssv ?? ''),
        hoTen: getField(['lblHoTen', 'txtHoten', 'txtHoTen']),
        ngaySinh: getField(['lblNgaySinh', 'txtNgaySinh']),
        gioiTinh: getField(['lblGioiTinh', 'cbbGioiTinh', 'txtGioiTinh']),
        chuyenNganh: spanAfterLabel('Chuyên ngành'),
        heDaoTao: spanAfterLabel('Hệ đào tạo'),
        nienKhoa: spanAfterLabel('Niên khóa'),
        khoaHoc: spanAfterLabel('Khóa học'),
        cmnd: getField(['CMND', 'txtCMND']),
        email: getField(['Email', 'txtEmail']),
        dienThoai: getField(['Dienthoai_canhan', 'txtDTCaNhan', 'txtDienThoai']),
        queQuan: getField(['Que_quan', 'txtQueQuan']),
        diaChiBaoTin: getField(['Dia_chi_bao_tin', 'txtDiaChiBaoTin', 'txtHKThuongTru', 'txtNoiOHienNay']),
        lastUpdated: DateTime.now(),
      );

      print('👤 [StudentInfo] Fetch thanh cong: ' + student.hoTen + ' (' + student.mssv + ') | CCCD: ' + student.cmnd + ' | SDT: ' + student.dienThoai + ' | Que quan: ' + student.queQuan);

      await DatabaseService.saveStudent(student);
      await DatabaseService.updateCacheMeta('student', _hash(r.body));
      return student;
    } catch (_) {
      return null;
    }
  }

  // ── VOTE ──────────────────────────────────────────────────

  static Future<List<Map<String, String>>> fetchMonCanVote() async {
    try {
      final r = await GlobalApiQueue.instance.enqueue(
        () => client
            .get(
              Uri.parse('$base/KhaoSatDanhGia/KhaoSatChatLuongDay'),
              headers: _authHeaders,
            )
            .timeout(const Duration(seconds: 45)),
        priority: RequestPriority.normal,
      );
      _saveCookies(r);

      final doc = html_parser.parse(r.body);
      return doc
          .querySelectorAll('#cmbMonHocKhaoSat option')
          .where((o) {
            final v = o.attributes['value'] ?? '';
            return v.isNotEmpty && v != '-1';
          })
          .map((o) => {'id': o.attributes['value']!, 'ten': o.text.trim()})
          .toList();
    } catch (_) {
      return [];
    }
  }

  static Future<String?> fetchIdLopTC(String idMonTC, {int cn = 0}) async {
    try {
      final r = await GlobalApiQueue.instance.enqueue(
        () => client
            .post(
              Uri.parse('$base/KhaoSatDanhGia/LoadID_LopTC_By_IDMonTC'),
              headers: {
                ..._authHeaders,
                'Content-Type': 'application/json',
                'X-Requested-With': 'XMLHttpRequest',
              },
              body: jsonEncode(
                  {'IDMonTC': int.tryParse(idMonTC) ?? 0, 'ChuyenNganh': cn}),
            )
            .timeout(const Duration(seconds: 45)),
        priority: RequestPriority.normal,
      );
      _saveCookies(r);
      return r.body.trim().replaceAll('"', '');
    } catch (_) {
      return null;
    }
  }

  static Future<Map<String, int>?> fetchTieuChiInfo(
      String idMonTC, String idLopTC) async {
    try {
      final r = await GlobalApiQueue.instance.enqueue(
        () => client
            .get(
              Uri.parse('$base/KhaoSatDanhGia/LoadTieuChiDanhDia'
                  '?IDMonTC=$idMonTC&IDLopTC=$idLopTC&ChuyenNganh=0'),
              headers: _authHeaders,
            )
            .timeout(const Duration(seconds: 45)),
        priority: RequestPriority.normal,
      );
      _saveCookies(r);

      final body = r.body;
      final countMax = int.tryParse(RegExp(r"CountIDMaxDanhGia\s*=\s*'(\d+)'")
                  .firstMatch(body)
                  ?.group(1) ??
              '23') ??
          23;
      final parentCount = int.tryParse(
              RegExp(r"ParentLess0\s*=\s*'(\d+)'").firstMatch(body)?.group(1) ??
                  '4') ??
          4;

      return {'countMax': countMax, 'parentCount': parentCount};
    } catch (_) {
      return null;
    }
  }

  static Future<bool> submitVote({
    required String idMonTC,
    required String idLopTC,
    required int mucDo,
    required int countMax,
    required int parentCount,
    String nhanXet = '',
  }) async {
    try {
      final ids =
          List.generate(countMax - parentCount, (i) => parentCount + 1 + i);
      final ketQua = '0,${ids.map((id) => 'YK_${mucDo}_$id').join(',')}';

      final r = await GlobalApiQueue.instance.enqueue(
        () => client
            .post(
              Uri.parse('$base/KhaoSatDanhGia/LuuKetQuaDanhGiaMonHoc'),
              headers: {
                ..._authHeaders,
                'Content-Type': 'application/json',
                'X-Requested-With': 'XMLHttpRequest',
              },
              body: jsonEncode({
                'KetQua': ketQua,
                'IDMon': idMonTC,
                'IDLop': idLopTC,
                'NhanXet': nhanXet,
              }),
            )
            .timeout(const Duration(seconds: 45)),
        priority: RequestPriority.normal,
      );
      _saveCookies(r);
      return r.body.trim().replaceAll('"', '') == 'True';
    } catch (_) {
      return false;
    }
  }

  // Lấy năm bắt đầu học từ MSSV (2 số đầu)
  /// VD: "2355..." → 2023
  static int getNamBatDauFromMssv(String mssv) {
    if (mssv.length < 2) return DateTime.now().year - 2;
    final prefix = int.tryParse(mssv.substring(0, 2)) ?? 23;
    return 2000 + prefix;
  }

  static Future<bool> voteMonHoc(
      {required String idMonTC, required int mucDo}) async {
    final idLop = await fetchIdLopTC(idMonTC);
    if (idLop == null || idLop.isEmpty) return false;
    final info = await fetchTieuChiInfo(idMonTC, idLop);
    if (info == null) return false;
    return submitVote(
      idMonTC: idMonTC,
      idLopTC: idLop,
      mucDo: mucDo,
      countMax: info['countMax'] ?? 23,
      parentCount: info['parentCount'] ?? 4,
    );
  }

  // ── CHƯƠNG TRÌNH ĐÀO TẠO CHÍNH ──────────────────────────────
  /// Trả về list môn học với keys:
  /// khoi, ky, ma, ten, elearning (0/1), tu_chon (0/1), tin_chi, tong_tiet
  static Future<List<Map<String, String>>> fetchChuyenNganhChinh() async {
    try {
      // Không thuộc lượt đồng bộ chung nên không ghi lỗi (area: null)
      final res = await authedGet(
        Uri.parse('$base/SinhVien/ChuyenNganhChinh'),
        area: null,
      );
      if (!res.ok) return [];
      final r = res.response!;

      final doc = parseHtml(r.body);
      // Try common table selectors
      final table = doc.querySelector('table.table') ??
          doc.querySelector('.table-bordered') ??
          doc.querySelector('table');
      if (table == null) return [];

      final rows = table.querySelectorAll('tr');
      if (rows.length < 2) return [];

      final result = <Map<String, String>>[];
      String currentKhoi = '';
      String currentKy = '';

      for (int i = 1; i < rows.length; i++) {
        final cells = rows[i].querySelectorAll('td');
        if (cells.isEmpty) continue;

        final cnt = cells.length;
        int offset = 0;

        // Bảng có tối đa 10 cột:
        // [0]Khối [1]Kỳ [2]Mã [3]Tên [4]EL [5]TC [6]SoTC [7]TongTiet [8]ChiTiet [9]TaiLieu
        // Khi Khối rowspan nhiều dòng → các dòng con sẽ thiếu 1-2 cell đầu
        if (cnt >= 10) {
          currentKhoi = cells[0].text.trim();
          currentKy = cells[1].text.trim();
          offset = 2;
        } else if (cnt == 9) {
          currentKy = cells[0].text.trim();
          offset = 1;
        }
        // cnt <= 8: cùng Khối, cùng Kỳ → offset = 0

        if (cnt - offset < 6) continue; // hàng không đủ dữ liệu

        // Elearning / Tự chọn: check bằng child elements (icon, input...)
        bool hasContent(int idx) {
          if (idx >= cells.length) return false;
          final c = cells[idx];
          return c.text.trim().isNotEmpty || c.children.isNotEmpty;
        }

        final ma = cells[offset].text.trim();
        final ten = cells[offset + 1].text.trim();
        if (ma.isEmpty && ten.isEmpty) continue;

        result.add({
          'khoi': currentKhoi,
          'ky': currentKy,
          'ma': ma,
          'ten': ten,
          'elearning': hasContent(offset + 2) ? '1' : '0',
          'tu_chon': hasContent(offset + 3) ? '1' : '0',
          'tin_chi':
              (offset + 4 < cells.length) ? cells[offset + 4].text.trim() : '',
          'tong_tiet':
              (offset + 5 < cells.length) ? cells[offset + 5].text.trim() : '',
        });
      }

      return result
          .where((m) => m['ten']!.isNotEmpty || m['ma']!.isNotEmpty)
          .toList();
    } catch (e) {
      print('fetchChuyenNganhChinh error: $e');
      return [];
    }
  }
}

/// Bug 4 Fix: Credentials riêng cho Background Sync.
/// Hoàn toàn tách biệt với SharedPreferences (chỉ dùng cho autofill UI).
/// BG service CHỈ đọc từ đây — không fallback về SharedPreferences.
class BgCredentials {
  static const _storage = FlutterSecureStorage(
    // Android: EncryptedSharedPreferences; iOS: Keychain
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );
  static const _keyMssv = 'bg_sync_mssv';
  static const _keyPw = 'bg_sync_pw';

  /// Lưu credentials cho background sync (chỉ gọi khi user bật toggle "Đồng bộ nền").
  static Future<void> save(String mssv, String pw) async {
    try {
      await _storage.write(key: _keyMssv, value: mssv);
      await _storage.write(key: _keyPw, value: pw);
      debugPrint('🔐 [BgCredentials] Credentials đã lưu vào Secure Storage cho $mssv');
    } catch (e) {
      debugPrint('⚠️ [BgCredentials] Lỗi ghi Secure Storage: $e');
    }
  }

  /// Đọc credentials. Trả về null nếu không có hoặc rỗng.
  /// Caller PHẢI dừng ngay nếu nhận null — KHÔNG fallback về SharedPreferences.
  static Future<({String mssv, String pw})?> load() async {
    try {
      final mssv = await _storage.read(key: _keyMssv);
      final pw = await _storage.read(key: _keyPw);
      if (mssv == null || mssv.isEmpty || pw == null || pw.isEmpty) return null;
      return (mssv: mssv, pw: pw);
    } catch (e) {
      debugPrint('⚠️ [BgCredentials] Lỗi đọc Secure Storage: $e');
      return null;
    }
  }

  /// Xóa credentials — gọi khi đăng xuất hoặc user tắt "Đồng bộ nền".
  static Future<void> clear() async {
    await _storage.delete(key: _keyMssv);
    await _storage.delete(key: _keyPw);
    debugPrint('🔐 [BgCredentials] Credentials đã xóa khỏi Secure Storage');
  }
}
