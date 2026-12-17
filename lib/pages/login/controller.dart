import 'dart:async';
import 'dart:io';

import 'package:piliplusplus/common/dial_prefix.dart';
import 'package:piliplusplus/common/widgets/button/icon_button.dart';
import 'package:piliplusplus/common/widgets/radio_widget.dart';
import 'package:piliplusplus/http/init.dart';
import 'package:piliplusplus/http/loading_state.dart';
import 'package:piliplusplus/http/login.dart';
import 'package:piliplusplus/models/common/account_type.dart';
import 'package:piliplusplus/models/login/captcha_config.dart';
import 'package:piliplusplus/models/login/model.dart';
import 'package:piliplusplus/pages/login/geetest/geetest_webview_dialog.dart';
import 'package:piliplusplus/utils/accounts.dart';
import 'package:piliplusplus/utils/accounts/account.dart';
import 'package:piliplusplus/utils/platform_utils.dart';
import 'package:piliplusplus/utils/theme_utils.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/services.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

part 'controller_login_flows.dart';

/// 登录页四个提交入口，各自独立计在途（发码在途不该挡住「登录」）。
enum LoginSubmitEntry { cookie, password, smsCode, smsSendCode }

/// 同一入口的在途守卫：连点/双击时第二次调用直接丢弃。
///
/// 没有它时两个并发登录都会成功并各跑一遍 `setAccount`，并各执行一次
/// `Get.back()`——第二次 pop 会弹掉登录页下面那一层。
class LoginSubmitGuard {
  final RxSet<LoginSubmitEntry> inFlight = RxSet();

  bool isInFlight(LoginSubmitEntry entry) => inFlight.contains(entry);

  /// 已在途则不执行 [body]；否则登记后执行，结束（含异常）后释放。
  Future<void> run(LoginSubmitEntry entry, Future<void> Function() body) async {
    if (!inFlight.add(entry)) return;
    try {
      await body();
    } finally {
      inFlight.remove(entry);
    }
  }
}

class LoginPageController extends GetxController
    with GetSingleTickerProviderStateMixin {
  final TextEditingController telTextController = TextEditingController();
  final TextEditingController usernameTextController = TextEditingController();
  final TextEditingController passwordTextController = TextEditingController();
  final TextEditingController smsCodeTextController = TextEditingController();
  final TextEditingController cookieTextController = TextEditingController();

  late final codeInfo =
      LoadingState<({String authCode, String url})>.loading().obs;

  late final TabController tabController;

  late final CaptchaDataModel captchaData = CaptchaDataModel();
  late final RxInt qrCodeLeftTime = 180.obs;
  late final RxString statusQRCode = ''.obs;

  late var selectedCountryCodeId = Login.dialPrefix.first;
  late String captchaKey = '';
  late final RxInt smsSendCooldown = 0.obs;
  late int smsSendTimestamp = 0;

  // 定时器
  Timer? qrCodeTimer;
  Timer? smsSendCooldownTimer;

  bool _isReq = false;
  bool _isVerifyingCaptcha = false;

  final LoginSubmitGuard submitGuard = LoginSubmitGuard();

  @override
  void onInit() {
    super.onInit();
    tabController = TabController(length: 4, vsync: this)
      ..addListener(_handleTabChange);
  }

  @override
  void onClose() {
    tabController
      ..removeListener(_handleTabChange)
      ..dispose();
    qrCodeTimer?.cancel();
    smsSendCooldownTimer?.cancel();
    telTextController.dispose();
    usernameTextController.dispose();
    passwordTextController.dispose();
    smsCodeTextController.dispose();
    cookieTextController.dispose();
    super.onClose();
  }

  Future<void> refreshQRCode() async {
    final res = await LoginHttp.getHDcode();
    // 请求在飞期间页面可能已被关掉：此时再建 1s 轮询就是一个永远没人 cancel
    // 的 Timer（onClose 只能 cancel 当时的字段），同时白白多一轮风控请求（ F2-04）。
    if (isClosed) return;
    if (res case Success(:final response)) {
      qrCodeTimer?.cancel();
      codeInfo.value = res;
      qrCodeTimer = Timer.periodic(const Duration(milliseconds: 1000), (t) {
        if (isClosed) {
          t.cancel();
          return;
        }
        final left = 180 - t.tick;
        if (left <= 0) {
          t.cancel();
          statusQRCode.value = '二维码已过期，请刷新';
          qrCodeLeftTime.value = 0;
          return;
        }
        qrCodeLeftTime.value = left;
        if (_isReq || tabController.index != 2) return;

        _isReq = true;
        LoginHttp.codePoll(response.authCode).then((value) async {
          _isReq = false;
          if (value['status']) {
            t.cancel();
            statusQRCode.value = '扫码成功';
            await setAccount(
              value['data'],
              value['data']['cookie_info']['cookies'],
            );
            if (isClosed) return;
            Get.back();
          } else if (value['code'] == 86038) {
            t.cancel();
            qrCodeLeftTime.value = 0;
          } else {
            statusQRCode.value = value['msg'];
          }
        });
      });
    }
  }

  void _handleTabChange() {
    if (tabController.index == 2) {
      if (qrCodeTimer == null || !qrCodeTimer!.isActive) {
        refreshQRCode();
      }
    }
  }

  // 申请极验验证码
  Future<void> getCaptcha(
    String geeGt,
    String geeChallenge,
    VoidCallback onSuccess, {
    bool canRefreshRegistration = false,
  }) async {
    if (_isVerifyingCaptcha || isClosed) return;
    _isVerifyingCaptcha = true;
    var succeeded = false;
    try {
      captchaData
        ..validate = null
        ..seccode = null
        ..geetest = null;
      LoginCaptcha session = (
        gt: geeGt,
        challenge: geeChallenge,
        token: captchaData.token,
      );
      if (Platform.isIOS && canRefreshRegistration) {
        // Only SMS verification supports a new registration from preCapture.
        final resolved = await resolveLoginCaptcha(
          session,
          isUnavailable: LoginHttp.isGeetestConfigUnavailable,
          refresh: () async {
            if (isClosed) return null;
            final res = await LoginHttp.preCapture();
            return res['status'] == true
                ? parseLoginCaptcha(res['data'])
                : null;
          },
        );
        if (isClosed) return;
        if (resolved == null) {
          SmartDialog.showToast('验证码服务暂时不可用，请稍后重试或使用扫码登录');
          return;
        }
        session = resolved;
      }

      final res = await GeetestWebviewDialog.geetest(
        session.gt,
        session.challenge,
      );
      if (res == null || isClosed) return;
      final validate = res['geetest_validate'];
      final seccode = res['geetest_seccode'];
      final challenge = res['geetest_challenge'];
      if (validate is! String ||
          validate.isEmpty ||
          seccode is! String ||
          seccode.isEmpty ||
          challenge is! String ||
          challenge.isEmpty) {
        SmartDialog.showToast('验证结果不完整，请重试');
        return;
      }
      captchaData
        ..token = session.token
        ..validate = validate
        ..seccode = seccode
        ..geetest = GeetestData(challenge: challenge, gt: session.gt);
      succeeded = true;
      SmartDialog.showToast('验证成功');
    } catch (_) {
      if (!isClosed) {
        SmartDialog.showToast('加载验证码失败，请稍后重试或使用扫码登录');
      }
    } finally {
      _isVerifyingCaptcha = false;
    }
    if (succeeded && !isClosed) onSuccess();
  }

  static String validateCookie(String cookie) {
    return cookie
        .split(';')
        .where((e) {
          try {
            Cookie.fromSetCookieValue(e.trim());
          } catch (_) {
            return false;
          }
          return true;
        })
        .join(';');
  }

  // cookie登录
  Future<void> loginByCookie() =>
      submitGuard.run(LoginSubmitEntry.cookie, _loginByCookie);

  // app端密码登录
  Future<void> loginByPassword() =>
      submitGuard.run(LoginSubmitEntry.password, _loginByPassword);

  // 短信验证码登录
  Future<void> loginBySmsCode() =>
      submitGuard.run(LoginSubmitEntry.smsCode, _loginBySmsCode);

  // app端验证码
  Future<void> sendSmsCode() =>
      submitGuard.run(LoginSubmitEntry.smsSendCode, _sendSmsCode);

  bool isGeeArgumentValid(String? geeGt, String? geeChallenge) {
    return geeGt?.isNotEmpty == true &&
        geeChallenge?.isNotEmpty == true &&
        captchaData.token?.isNotEmpty == true;
  }

  Future<void> setAccount(Map tokenInfo, List cookieInfo) async {
    final account = LoginAccount(
      BiliCookieJar.fromList(cookieInfo),
      tokenInfo['access_token'],
      tokenInfo['refresh_token'],
    );
    await Future.wait([?account.onChange(), AnonymousAccount().delete()]);
    for (int i = 0; i < AccountType.values.length; i++) {
      if (Accounts.accountMode[i].mid == account.mid) {
        Accounts.accountMode[i] = account;
      }
    }
    if (Accounts.main.isLogin) {
      SmartDialog.showToast('登录成功');
    } else {
      SmartDialog.showToast('登录成功, 请先设置账号模式');
      await switchAccountDialog(Get.context!);
    }
  }

  static Future<void>? switchAccountDialog(BuildContext parentContext) {
    // if (Accounts.account.isEmpty) {
    //   SmartDialog.showToast('请先登录');
    //   return Get.toNamed('/loginPage');
    // }
    final selectAccount = List.of(Accounts.accountMode);
    final options = {
      AnonymousAccount(): '0',
      ...Accounts.account.toMap().map((k, v) => MapEntry(v, k as String)),
    };
    bool quickSelect = selectAccount.every((e) => e == selectAccount.first);
    return showDialog(
      context: parentContext,
      builder: (context) {
        final colorScheme = ColorScheme.of(context);
        return AlertDialog(
          title: Row(
            crossAxisAlignment: .start,
            children: [
              Text.rich(
                style: const TextStyle(height: 1.5),
                TextSpan(
                  children: [
                    const TextSpan(text: '账号切换'),
                    TextSpan(
                      text: '\nmid为0时使用匿名',
                      style: TextStyle(
                        fontSize: 14,
                        color: colorScheme.outline,
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              TextButton(
                style: TextButton.styleFrom(
                  visualDensity: .compact,
                  tapTargetSize: .shrinkWrap,
                ),
                onPressed: () {
                  quickSelect = !quickSelect;
                  (context as Element).markNeedsBuild();
                },
                child: Text(quickSelect ? '详细' : '快速'),
              ),
              IconButton(
                visualDensity: .compact,
                tooltip: '登录',
                onPressed: () async {
                  Get.back();
                  await Get.toNamed('/loginPage');
                  if (parentContext.mounted) {
                    switchAccountDialog(parentContext);
                  }
                },
                iconSize: 18,
                icon: Icon(Icons.login_outlined, color: colorScheme.secondary),
              ),
            ],
          ),
          titlePadding: const .only(left: 22, top: 16, right: 22, bottom: 3),
          contentPadding: const .symmetric(vertical: 5),
          actionsPadding: const .only(left: 16, right: 16, bottom: 10),
          content: SingleChildScrollView(
            child: AnimatedSize(
              curve: Curves.easeIn,
              alignment: .topCenter,
              duration: const Duration(milliseconds: 200),
              child: quickSelect
                  ? Builder(
                      builder: (context) => RadioGroup<Account>(
                        groupValue: selectAccount[0],
                        onChanged: (v) {
                          selectAccount.fillRange(0, selectAccount.length, v);
                          (context as Element).markNeedsBuild();
                        },
                        child: Column(
                          crossAxisAlignment: .start,
                          children: options.entries
                              .map(
                                (entry) => RadioWidget<Account>(
                                  value: entry.key,
                                  title: entry.value,
                                  mainAxisSize: .max,
                                  padding: PlatformUtils.isDesktop
                                      ? const .only(left: 12)
                                      : const .only(
                                          left: 12,
                                          top: 2,
                                          bottom: 2,
                                        ),
                                ),
                              )
                              .toList(),
                        ),
                      ),
                    )
                  : Column(
                      crossAxisAlignment: .start,
                      children: AccountType.values
                          .map(
                            (e) => Builder(
                              builder: (context) => RadioGroup<Account>(
                                groupValue: selectAccount[e.index],
                                onChanged: (v) {
                                  selectAccount[e.index] = v!;
                                  (context as Element).markNeedsBuild();
                                },
                                child: WrapRadioOptionsGroup<Account>(
                                  groupTitle: e.title,
                                  options: options,
                                ),
                              ),
                            ),
                          )
                          .toList(),
                    ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: Get.back,
              child: Text('取消', style: TextStyle(color: colorScheme.outline)),
            ),
            TextButton(
              onPressed: () {
                Get.back();
                for (final type in AccountType.values) {
                  final index = type.index;
                  final account = quickSelect
                      ? selectAccount.first
                      : selectAccount[index];
                  if (account != Accounts.accountMode[index]) {
                    Accounts.set(type, account);
                  }
                }
              },
              child: const Text('确定'),
            ),
          ],
        );
      },
    );
  }
}
