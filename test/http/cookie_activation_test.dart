import 'dart:io' show File;

import 'package:piliplusplus/http/init.dart';
import 'package:piliplusplus/utils/global_data.dart';
import 'package:piliplusplus/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../utils/fake_box.dart';

void main() {
  setUpAll(() {
    // [GlobalData] 构造期读 Pref.picQuality / Pref.blackMids，需要先注入箱子。
    GStorage.setting = FakeBox<dynamic>('setting');
    GStorage.localCache = FakeBox<dynamic>('localCache');
  });

  group('Request.activateCookies（F3-11 setCookie 异步化）', () {
    test('顺序：refresh 完成后才 setWebCookie', () async {
      final log = <String>[];
      Future<void> refresh() async {
        log.add('refresh:start');
        await Future<void>.delayed(const Duration(milliseconds: 10));
        log.add('refresh:end');
      }

      Future<void> setWebCookie() => Future.sync(() => log.add('cookie'));

      await Request.activateCookies(
        refresh: refresh,
        setWebCookie: setWebCookie,
      );

      expect(log, ['refresh:start', 'refresh:end', 'cookie']);
    });

    test('refresh 抛异常：setWebCookie 仍执行且总体不抛', () async {
      var cookieRan = false;
      Future<void> refresh() async => throw StateError('refresh down');
      Future<void> setWebCookie() async => cookieRan = true;

      await expectLater(
        Request.activateCookies(refresh: refresh, setWebCookie: setWebCookie),
        completes,
      );
      expect(cookieRan, isTrue, reason: '单点失败必须降级继续');
    });

    test('setWebCookie 抛异常：不抛到调用方', () async {
      var refreshed = false;
      Future<void> refresh() async => refreshed = true;
      Future<void> setWebCookie() async => throw StateError('cookie down');

      await expectLater(
        Request.activateCookies(refresh: refresh, setWebCookie: setWebCookie),
        completes,
      );
      expect(refreshed, isTrue);
    });

    test('两个都抛：仍正常完成，不抛到启动链', () async {
      Future<void> refresh() async => throw StateError('a');
      Future<void> setWebCookie() async => throw StateError('b');

      await expectLater(
        Request.activateCookies(refresh: refresh, setWebCookie: setWebCookie),
        completes,
      );
    });
  });

  group('Request.restoreStartupCoins（冷启动硬币快照顺序）', () {
    tearDown(() => GlobalData().coins = null);

    test('refresh 完成后才读取登录态和 userInfoCache（缓存命中直接回填）', () async {
      final log = <String>[];
      var loggedIn = false;
      double? cachedMoney;

      Future<void> refresh() async {
        log.add('refresh:start');
        await Future<void>.delayed(const Duration(milliseconds: 10));
        loggedIn = true;
        cachedMoney = 12.5;
        log.add('refresh:end');
      }

      await Request.activateCookies(
        refresh: refresh,
        restoreCoins: () => Request.restoreStartupCoins(
          isLogin: () {
            log.add('isLogin');
            return loggedIn;
          },
          cachedMoney: () {
            log.add('cachedMoney');
            return cachedMoney;
          },
          fetchCoin: () async {
            log.add('setCoin');
          },
        ),
        setWebCookie: () async {
          log.add('cookie');
        },
      );

      expect(log, [
        'refresh:start',
        'refresh:end',
        'isLogin',
        'cachedMoney',
        'cookie',
      ], reason: '用户快照必须在 refresh 回填账号后才能读取');
      expect(GlobalData().coins, 12.5);
    });

    test('refresh 后已登录但无缓存：触发 setCoin（注入避免真实网络）', () async {
      final log = <String>[];
      var loggedIn = false;

      await Request.activateCookies(
        refresh: () async {
          log.add('refresh');
          loggedIn = true;
        },
        restoreCoins: () => Request.restoreStartupCoins(
          isLogin: () => loggedIn,
          cachedMoney: () => null,
          fetchCoin: () async {
            log.add('setCoin');
            GlobalData().coins = 7.0;
          },
        ),
        setWebCookie: () async {
          log.add('cookie');
        },
      );

      expect(log, ['refresh', 'setCoin', 'cookie']);
      expect(GlobalData().coins, 7.0);
    });

    test('refresh 后仍是匿名：不读缓存也不触发 setCoin', () async {
      final log = <String>[];

      await Request.activateCookies(
        refresh: () async => log.add('refresh'),
        restoreCoins: () => Request.restoreStartupCoins(
          isLogin: () {
            log.add('isLogin');
            return false;
          },
          cachedMoney: () {
            log.add('cachedMoney');
            return 99.0;
          },
          fetchCoin: () async {
            log.add('setCoin');
          },
        ),
        setWebCookie: () async => log.add('cookie'),
      );

      expect(log, ['refresh', 'isLogin', 'cookie']);
      expect(GlobalData().coins, isNull);
    });

    test('硬币恢复抛异常：不抛到调用方，也不阻断 setWebCookie', () async {
      final log = <String>[];

      await expectLater(
        Request.activateCookies(
          refresh: () async => log.add('refresh'),
          restoreCoins: () async => throw StateError('coin down'),
          setWebCookie: () async => log.add('cookie'),
        ),
        completes,
      );
      expect(log, ['refresh', 'cookie']);
    });

    test(
      '接线：setCookie 把 restoreStartupCoins 接到 activateCookies，且不在 refresh 前同步求值',
      () {
        final src = File('lib/http/init.dart').readAsStringSync();
        expect(src, contains('restoreCoins: restoreStartupCoins,'));

        final start = src.indexOf('static Future<void> setCookie()');
        final end = src.indexOf('@visibleForTesting', start);
        expect(start, greaterThanOrEqualTo(0));
        final body = src.substring(start, end);
        expect(body.contains('Accounts.main.isLogin'), isFalse);
        expect(body.contains('Pref.userInfoCache'), isFalse);
      },
    );
  });
}
