import 'package:piliplusplus/common/widgets/pair.dart';
import 'package:piliplusplus/common/widgets/reorder_mixin.dart';
import 'package:piliplusplus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:piliplusplus/models/common/enum_with_label.dart';
import 'package:piliplusplus/utils/pref_decode.dart';
import 'package:piliplusplus/utils/storage.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class BarSetPage extends StatefulWidget {
  const BarSetPage({super.key});

  @override
  State<BarSetPage> createState() => _BarSetPageState();
}

class _BarSetPageState extends State<BarSetPage> with ReorderMixin {
  late final String key;
  late final String title;
  late final List<Pair<EnumWithLabel, bool>> list;
  late EdgeInsets padding;

  @override
  void initState() {
    super.initState();
    final Map<String, dynamic> args = Get.arguments;
    key = args['key'];
    title = args['title'];
    final List<EnumWithLabel> defaultBars =
        (args['defaultBars'] as List<EnumWithLabel>).toList();
    // 与读侧 `Pref.tabBarSort`/`navBarSort` 同口径：null / 非 List / 空 List /
    // 全非法项都会回落为全量默认下标；合法非空 List 只保留合法项。
    final order = PrefDecode.indexList(
      GStorage.setting.get(key),
      defaultBars.length,
    );
    final selected = order.toSet();
    final cacheIndex = <int, int>{};
    for (int i = 0; i < order.length; i++) {
      cacheIndex[order[i]] = i;
    }
    final defaultIndex = {
      for (int i = 0; i < defaultBars.length; i++) defaultBars[i].index: i,
    };
    list = defaultBars
        .map(
          (e) => Pair(
            first: e,
            second: selected.contains(e.index),
          ),
        )
        .toList()
      ..sort((a, b) {
        final indexA = cacheIndex[a.first.index] ?? order.length;
        final indexB = cacheIndex[b.first.index] ?? order.length;
        final cmp = indexA.compareTo(indexB);
        if (cmp != 0) return cmp;
        return defaultIndex[a.first.index]!.compareTo(
          defaultIndex[b.first.index]!,
        );
      });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final viewPad = MediaQuery.viewPaddingOf(context);
    padding = .only(top: 10, right: viewPad.right + 34, bottom: viewPad.bottom);
  }

  void saveEdit() {
    GStorage.setting.put(
      key,
      list.where((e) => e.second).map((e) => e.first.index).toList(),
    );
    SmartDialog.showToast('保存成功，下次启动时生效');
  }

  void onReset() {
    Get.back();
    GStorage.setting.delete(key);
    SmartDialog.showToast('重置成功，下次启动时生效');
  }

  void onReorderItem(int oldIndex, int newIndex) {
    list.insert(newIndex, list.removeAt(oldIndex));
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return SimpleScaffold(
      appBar: AppBar(
        title: Text('$title编辑'),
        actions: [
          TextButton(onPressed: onReset, child: const Text('重置')),
          TextButton(onPressed: saveEdit, child: const Text('保存')),
          const SizedBox(width: 12),
        ],
      ),
      body: ReorderableListView(
        onReorderItem: onReorderItem,
        proxyDecorator: proxyDecorator,
        footer: Padding(
          padding: padding,
          child: const Align(
            alignment: Alignment.centerRight,
            child: Text('*长按拖动排序'),
          ),
        ),
        children: list
            .map(
              (e) => CheckboxListTile(
                key: ValueKey(e.hashCode),
                value: e.second,
                onChanged: (bool? value) {
                  e.second = value!;
                  setState(() {});
                },
                title: Text(e.first.label),
                secondary: const Icon(Icons.drag_indicator_rounded),
              ),
            )
            .toList(),
      ),
    );
  }
}
