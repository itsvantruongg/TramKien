import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:Tram_Kien/services/hau_api_service.dart';

/// Kiểm tra HauApiService.authedGet bằng MockClient (không gọi server thật).
/// Tài khoản giả: test_user / test_pw.
void main() {
  const loginPage =
      '<form><input name="__RequestVerificationToken" value="tok"/></form>';
  final dataUrl = Uri.parse('${HauApiService.base}/TraCuuHocPhi/Index');

  late int dataCalls;
  late int loginPosts;

  /// [dataResponses]: các phản hồi lần lượt cho trang dữ liệu.
  /// [loginLocation]: header Location khi POST LoginUser (null → trả 404).
  void mock(List<http.Response Function()> dataResponses,
      {String? loginLocation = '/TrangChu/Home'}) {
    HauApiService.client = MockClient((req) async {
      final path = req.url.path;
      if (path == '/DangNhap/Login') return http.Response(loginPage, 200);
      if (path == '/DangNhap/LoginUser') {
        loginPosts++;
        if (loginLocation == null) return http.Response('not found', 404);
        return http.Response('', 302, headers: {
          'location': loginLocation,
          'set-cookie': 'ASP.NET_SessionId=s$loginPosts; path=/',
        });
      }
      if (path == dataUrl.path) {
        final i = dataCalls++;
        return dataResponses[i.clamp(0, dataResponses.length - 1)]();
      }
      return http.Response('unexpected $path', 500);
    });
  }

  http.Response ok() => http.Response('<table>${'x' * 300}</table>', 200);
  http.Response expired() =>
      http.Response('', 302, headers: {'location': '/TrangChu/Home'});

  setUp(() async {
    dataCalls = 0;
    loginPosts = 0;
    HauApiService.logout();
    // Đăng nhập giả để có thông tin đăng nhập đã lưu cho reauth
    mock([ok]);
    expect(await HauApiService.login('test_user', 'test_pw'), isNull);
    loginPosts = 0;
  });

  tearDown(HauApiService.logout);

  test('200 → ok, không đăng nhập lại', () async {
    mock([ok]);
    final res = await HauApiService.authedGet(dataUrl, area: 'Học phí');
    expect(res.ok, isTrue);
    expect(loginPosts, 0);
    expect(HauApiService.takeSyncErrors(), isEmpty);
  });

  test('302 → đăng nhập lại → gửi lại → ok', () async {
    mock([expired, ok]);
    final res = await HauApiService.authedGet(dataUrl, area: 'Học phí');
    expect(res.ok, isTrue);
    expect(loginPosts, 1);
    expect(dataCalls, 2);
  });

  test('302 hai lần → authFailed, ghi lỗi theo khu vực', () async {
    mock([expired, expired]);
    final res = await HauApiService.authedGet(dataUrl, area: 'Học phí');
    expect(res.error, HauSyncError.authFailed);
    expect(HauApiService.takeSyncErrors()['Học phí']?.error,
        HauSyncError.authFailed);
  });

  test('404 → server', () async {
    mock([() => http.Response('nf', 404)]);
    final res = await HauApiService.authedGet(dataUrl, area: 'Học phí');
    expect(res.error, HauSyncError.server);
  });

  test('mất mạng → network', () async {
    HauApiService.client =
        MockClient((_) async => throw const SocketException('offline'));
    final res = await HauApiService.authedGet(dataUrl, area: 'Học phí');
    expect(res.error, HauSyncError.network);
  }, timeout: const Timeout(Duration(seconds: 30)));

  test('endpoint đăng nhập đổi (404) → authFailed, không coi là thành công',
      () async {
    mock([expired], loginLocation: null);
    final res = await HauApiService.authedGet(dataUrl, area: 'Học phí');
    expect(res.error, HauSyncError.authFailed);
    expect(HauApiService.credentialsRejected, isFalse);
  });

  test('sai mật khẩu → wrongCredentials, sau đó không gửi login nữa',
      () async {
    mock([expired], loginLocation: '/DangNhap/Login?message=Sai%20mat%20khau');
    final res = await HauApiService.authedGet(dataUrl, area: 'Học phí');
    expect(res.error, HauSyncError.wrongCredentials);
    expect(res.detail, 'Sai mat khau');
    expect(HauApiService.credentialsRejected, isTrue);
    expect(loginPosts, 1);

    final res2 = await HauApiService.authedGet(dataUrl, area: 'Học phí');
    expect(res2.error, HauSyncError.wrongCredentials);
    expect(loginPosts, 1, reason: 'không được thử lại mật khẩu sai');
  });

  test('sessionRecentlyOk: true sau đăng nhập, false sau đăng xuất', () {
    expect(HauApiService.sessionRecentlyOk(), isTrue);
    expect(HauApiService.sessionRecentlyOk(Duration.zero), isFalse);
    HauApiService.logout();
    expect(HauApiService.sessionRecentlyOk(), isFalse);
  });

  test('2 request cùng hết phiên → chỉ đăng nhập lại 1 lần', () async {
    // Request thứ 2 nhận 302 chỉ sau khi lượt đăng nhập lại của request 1 đã xong
    final loginDone = Completer<void>();
    var calls = 0;
    HauApiService.client = MockClient((req) async {
      final path = req.url.path;
      if (path == '/DangNhap/Login') return http.Response(loginPage, 200);
      if (path == '/DangNhap/LoginUser') {
        loginPosts++;
        Future(() => loginDone.complete());
        return http.Response('', 302, headers: {
          'location': '/TrangChu/Home',
          'set-cookie': 'ASP.NET_SessionId=s$loginPosts; path=/',
        });
      }
      final i = calls++;
      if (i == 0) return expired();
      if (i == 1) {
        await loginDone.future;
        await Future.delayed(const Duration(milliseconds: 50));
        return expired();
      }
      return ok();
    });
    final results = await Future.wait([
      HauApiService.authedGet(dataUrl, area: 'A'),
      HauApiService.authedGet(dataUrl, area: 'B'),
    ]);
    expect(results.every((r) => r.ok), isTrue);
    expect(loginPosts, 1);
  });

  test('area null → không ghi lỗi', () async {
    mock([() => http.Response('nf', 404)]);
    await HauApiService.authedGet(dataUrl, area: null);
    expect(HauApiService.takeSyncErrors(), isEmpty);
  });
}
