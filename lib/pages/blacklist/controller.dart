import 'package:piliplusplus/common/widgets/dialog/dialog.dart';
import 'package:piliplusplus/http/black.dart';
import 'package:piliplusplus/http/loading_state.dart';
import 'package:piliplusplus/http/video.dart';
import 'package:piliplusplus/models_new/blacklist/data.dart';
import 'package:piliplusplus/models_new/blacklist/list.dart';
import 'package:piliplusplus/pages/common/common_list_controller.dart';
import 'package:piliplusplus/utils/accounts.dart';
import 'package:piliplusplus/utils/extension/num_ext.dart';
import 'package:piliplusplus/utils/global_data.dart';
import 'package:piliplusplus/utils/storage_pref.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:material_ui/material_ui.dart';

class BlackListController
    extends CommonListController<BlackListData, BlackListItem> {
  int? _total;

  Set<int> get blackMids => GlobalData().blackMids;

  /// 本地黑名单增删立即落盘（A3-03）：走 `Pref` 薄出口（同步
  /// `GlobalData().blackMids`），不再等页面 `onClose` 才写一次。
  void blockMid(int mid) => Pref.setBlackMid(mid);

  /// 移除并返回是否确有该条（视图据此决定是否 `setState`）。
  bool unblockMid(int mid) {
    if (!blackMids.contains(mid)) return false;
    Pref.removeBlackMid(mid);
    return true;
  }

  void blockMids(Iterable<int> mids) {
    final merged = {...blackMids, ...mids};
    if (merged.length == blackMids.length) return;
    Pref.blackMids = merged;
  }

  /// 清空本机屏蔽列表（A3-01）：仅删本地缓存键，不影响云端黑名单。
  ///
  /// 记一次性标记，避免离开页面时 `onClose` 把已拉取的云端列表又并回本地
  /// （那会让登录用户觉得「清空」没生效）。
  bool _clearedLocal = false;

  Future<void> clearLocalBlackMids() {
    _clearedLocal = true;
    return Pref.clearBlackMids();
  }

  @override
  void onInit() {
    super.onInit();
    if (Accounts.main.isLogin) {
      queryData();
    } else {
      loadingState.value = const Error('账号未登录');
    }
  }

  @override
  List<BlackListItem>? getDataList(BlackListData response) {
    _total = response.total;
    return response.list;
  }

  @override
  void checkIsEnd(int length) {
    if (_total != null && length >= _total!) {
      isEnd = true;
    }
  }

  Future<bool> onRemove(BuildContext context, int index, name, mid) async {
    final confirm = await showConfirmDialog(
      context: context,
      title: Text('确定将 $name 移出黑名单？'),
    );
    if (confirm) {
      final result = await VideoHttp.relationMod(mid: mid, act: 6, reSrc: 11);
      if (result.isSuccess) {
        loadingState
          ..value.dataOrNull?.removeAt(index)
          ..refresh();
        _total -= 1;
        SmartDialog.showToast('移除成功');
        return true;
      }
    }
    return false;
  }

  @override
  Future<LoadingState<BlackListData>> customGetData() =>
      BlackHttp.blackList(pn: page);

  @override
  void onClose() {
    super.onClose();
    if (!_clearedLocal) {
      if (loadingState.value case Success(:final response?)) {
        blackMids.addAll(response.map((e) => e.mid!));
      }
    }
    // 清空后没有再新增时不再写回空集合，保留「删键」语义。
    if (!_clearedLocal || blackMids.isNotEmpty) {
      Pref.blackMids = blackMids;
    }
  }
}
