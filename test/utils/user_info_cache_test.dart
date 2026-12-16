import 'dart:io';

import 'package:piliplusplus/models/common/account_type.dart';
import 'package:piliplusplus/models/user/info.dart';
import 'package:piliplusplus/services/account_service.dart';
import 'package:piliplusplus/utils/accounts.dart';
import 'package:piliplusplus/utils/accounts/account.dart';
import 'package:piliplusplus/utils/global_data.dart';
import 'package:piliplusplus/utils/storage.dart';
import 'package:piliplusplus/utils/storage_key.dart';
import 'package:piliplusplus/utils/storage_pref.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';

import 'fake_box.dart';

/// A3-02 `userInfoCache` 薄层 + A2-05 切号复位 GlobalData。
///
/// 阴性对照（改回旧实现 → 本文件变红）：
/// - `UserInfoCache.read` 不校验 mid（直接返回箱内快照）：第一组「别的账号/匿名
///   读不到」+ `Pref.userInfoCache` 切号用例红；
/// - `Accounts.set(main, …)` 不清 `userInfoCache`：切号用例红；
/// - `resetForAccountSwitch` 不清 `coins` 或不 `reloadFromPref`：
///   「Accounts.set(main) 清旧快照并复位 GlobalData」红。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late FakeBox<dynamic> setting;
  late FakeBox<dynamic> video;
  late FakeBox<dynamic> localCache;
  late FakeBox<UserInfoData> userInfo;
  late FakeBox<LoginAccount> account;

  UserInfoData info(int mid, {String uname = 'u'}) => UserInfoData()
    ..mid = mid
    ..uname = uname
    ..face = 'face-$mid'
    ..vipStatus = 0;

  LoginAccount loginAccount(int mid) => LoginAccount(
    BiliCookieJar.fromJson({'DedeUserID': '$mid', 'bili_jct': 'c'}),
    'ak-$mid',
    'rf-$mid',
    {AccountType.main},
  )..activated = true;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('piliplus-wc-uicache-');
    Hive.init(tempDir.path);
    // 匿名单例构造时会拉 buvid；单测里替换掉，避免打真实网络
    AnonymousAccount.fetchBuvid = (account) async {};
    setting = FakeBox<dynamic>('setting');
    video = FakeBox<dynamic>('video');
    localCache = FakeBox<dynamic>('localCache');
    userInfo = FakeBox<UserInfoData>('userInfo');
    account = FakeBox<LoginAccount>('account');
    GStorage.setting = setting;
    GStorage.video = video;
    GStorage.localCache = localCache;
    GStorage.userInfo = userInfo;
    Accounts.account = account;
    // `onLogoutMain` 会更新 AccountService 的 face/isLogin
    Get.put(AccountService());
  });

  tearDownAll(() async {
    await tempDir.delete(recursive: true);
  });

  setUp(() {
    setting.data.clear();
    video.data.clear();
    localCache.data.clear();
    userInfo.data.clear();
    account.data.clear();
    Accounts.accountMode[AccountType.main.index] = AnonymousAccount();
  });

  group('UserInfoCache 读写', () {
    test('read 按 mid 校验：别的账号 / 匿名读不到', () {
      userInfo.data[UserInfoCache.cacheKey] = info(100);

      expect(UserInfoCache.read(userInfo, mid: 100)?.uname, 'u');
      expect(
        UserInfoCache.read(userInfo, mid: 200),
        isNull,
        reason: '切号后不能读到上一账号的用户信息快照',
      );
      expect(UserInfoCache.read(userInfo, mid: 0), isNull);
    });

    test('save 落盘；缺有效 mid 不写，避免毒化缓存', () async {
      await UserInfoCache.save(userInfo, info(100, uname: 'alice'));
      expect(userInfo.data[UserInfoCache.cacheKey]?.uname, 'alice');

      await UserInfoCache.save(userInfo, UserInfoData()..uname = 'no-mid');
      expect(
        userInfo.data[UserInfoCache.cacheKey]?.uname,
        'alice',
        reason: 'mid 为空的响应不能覆盖当前账号缓存',
      );
    });

    test('clear 删除唯一键', () async {
      await UserInfoCache.save(userInfo, info(100));
      await UserInfoCache.clear(userInfo);
      expect(userInfo.containsKey(UserInfoCache.cacheKey), isFalse);
    });

    test('Pref.userInfoCache 跟随 Accounts.main.mid', () {
      userInfo.data[UserInfoCache.cacheKey] = info(100);

      Accounts.accountMode[AccountType.main.index] = loginAccount(100);
      expect(Pref.userInfoCache?.mid, 100);

      Accounts.accountMode[AccountType.main.index] = loginAccount(200);
      expect(
        Pref.userInfoCache,
        isNull,
        reason: '切号瞬间（新账号登录校验前）不得展示上一账号信息',
      );

      Accounts.accountMode[AccountType.main.index] = AnonymousAccount();
      expect(Pref.userInfoCache, isNull);
    });
  });

  group('切号复位（A2-05）', () {
    test('Accounts.set(main) 清旧快照并复位 GlobalData', () async {
      Accounts.accountMode[AccountType.main.index] = loginAccount(100);
      userInfo.data[UserInfoCache.cacheKey] = info(100);
      localCache.data[LocalCacheKey.blackMids] = <int>{1, 2};
      setting.data
        ..[SettingBoxKey.defaultPicQa] = 4
        ..[SettingBoxKey.showMedal] = true;

      final gd = GlobalData()
        ..imgQuality = 6
        ..showMedal = false
        ..coins = 50;

      await Accounts.set(AccountType.main, AnonymousAccount());

      expect(
        userInfo.containsKey(UserInfoCache.cacheKey),
        isFalse,
        reason: '切号必须清掉旧账号的 userInfoCache',
      );
      expect(
        Pref.userInfoCache,
        isNull,
      );
      expect(gd.coins, isNull, reason: '上一账号的硬币数不能留到新账号窗口');
      expect(gd.imgQuality, 4, reason: '按当前 Pref 回填 imgQuality');
      expect(gd.showMedal, isTrue, reason: '按当前 Pref 回填 showMedal');
      expect(
        gd.blackMids,
        containsAll(<int>[1, 2]),
        reason: 'blackMids 是设备级黑名单，不随切号清空',
      );
    });
  });
}
