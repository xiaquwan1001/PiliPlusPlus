import 'dart:async' show unawaited;
import 'dart:typed_data';

import 'package:piliplusplus/models/user/danmaku_rule.dart';
import 'package:piliplusplus/models/user/info.dart';
import 'package:hive_ce/hive.dart';

abstract final class LocalCacheKey {
  static const String historyPause = 'historyPause',
      blackMids = 'blackMids',
      danmakuFilterRules = 'danmakuFilterRules',
      mixinKey = 'mixinKey',
      timeStamp = 'timeStamp',
      replyCacheCapacity = 'replyCacheCapacity',
      replyCacheRecency = 'replyCacheRecency',
      replyLegacyOwner = 'replyLegacyOwner',
      watchProgressCapacity = 'watchProgressCapacity',
      watchProgressRecency = 'watchProgressRecency';
}

/// 其它箱的单键常量（A3-08 收拢，纯常量替换、不改键值）。
///
/// [LocalCacheKey] 只管 `GStorage.localCache`；这两键分别落在 `userInfo` /
/// `historyWord` 箱，集中放这里避免裸字面量漂移。
abstract final class BoxKey {
  /// `GStorage.userInfo`：当前 main 账号快照（只经 [UserInfoCache] 读写）。
  static const String userInfoCache = 'userInfoCache';

  /// `GStorage.historyWord`：搜索历史列表。
  static const String searchHistory = 'cacheList';
}

/// `GStorage.userInfo` 唯一键（当前 main 账号的用户信息快照）的读写薄层。
///
/// 写侧记录快照自身的 `mid`；读侧按当前账号 `mid` 校验，不匹配（切号/登录
/// 校验失败窗口）一律当作没有缓存，不把上一账号的 uname/face/VIP 读出来。
abstract final class UserInfoCache {
  static const String cacheKey = BoxKey.userInfoCache;

  /// [mid] 名下的快照；匿名（`mid <= 0`）或快照属于别的账号返回 null。
  static UserInfoData? read(Box<UserInfoData> box, {required int mid}) {
    if (mid <= 0) return null;
    final cached = box.get(cacheKey);
    return cached?.mid == mid ? cached : null;
  }

  /// 落盘当前 main 账号的快照；缺有效 mid（未登录/字段缺失）不写，避免毒化缓存。
  static Future<void> save(Box<UserInfoData> box, UserInfoData info) {
    final mid = info.mid;
    if (mid == null || mid <= 0) return Future.value();
    return box.put(cacheKey, info);
  }

  static Future<void> clear(Box<UserInfoData> box) => box.delete(cacheKey);
}

/// 弹幕屏蔽规则（`GStorage.localCache` 的 [LocalCacheKey.danmakuFilterRules]）
/// 的单一写出口。
///
/// 两个来源：播放页「举报并拉黑」只追加 UID；屏蔽页离开时整份提交（云端同步
/// + 页内增删）。两处都先读箱再按操作语义合并，不再各写各的整对象快照。
abstract final class DanmakuRuleStore {
  static RuleFilter read(Box<dynamic> box) {
    final raw = box.get(LocalCacheKey.danmakuFilterRules);
    return raw is RuleFilter ? raw : RuleFilter.empty();
  }

  static Future<void> _write(Box<dynamic> box, RuleFilter rules) =>
      box.put(LocalCacheKey.danmakuFilterRules, rules);

  /// 播放页举报拉黑：只把 [uid] 并进箱内规则，其余字段保留箱内最新值
  /// （不拿 `ctr.filters` 的旧快照覆盖屏蔽页刚做的增删）。返回合并后的规则。
  static RuleFilter addUid(Box<dynamic> box, String uid) {
    final current = read(box);
    if (current.dmUid.add(uid)) {
      current.count++;
      _write(box, current);
    }
    return current;
  }

  /// 屏蔽页离开时提交：按合并语义写回，返回合并结果。
  ///
  /// [removedUids] 是本次在屏蔽页显式删除的 UID（云端规则存的是 midHash）；
  /// 没有它，并集会把刚删掉的 UID 规则复活。
  static RuleFilter saveSynced(
    Box<dynamic> box, {
    required RuleFilter incoming,
    Set<String> removedUids = const {},
  }) {
    final merged = mergeSynced(
      stored: read(box),
      incoming: incoming,
      removedUids: removedUids,
    );
    _write(box, merged);
    return merged;
  }

  /// 纯函数：合并屏蔽页提交的 [incoming] 与箱内已有 [stored]。
  ///
  /// - 关键词 / 正则：屏蔽页是唯一来源（云端全量 + 页内增删/编辑），以
  ///   [incoming] 为准；
  /// - UID：播放页举报拉黑也会写，取并集；但 [removedUids] 里的 UID 若只
  ///   存在于 [stored]（页内已删），不再复活，[incoming] 显式带回来的仍生效。
  static RuleFilter mergeSynced({
    required RuleFilter stored,
    required RuleFilter incoming,
    Set<String> removedUids = const {},
  }) {
    final dmUid = <String>{
      ...incoming.dmUid,
      ...stored.dmUid.where((uid) => !removedUids.contains(uid)),
    };
    return RuleFilter(
      incoming.dmFilterString.toSet().toList(),
      [...incoming.dmRegExp],
      dmUid,
    );
  }
}

/// 账号维度的键。多个账号共用一个 Hive 箱，键里不带 mid 就会互相覆盖/
/// 串数据（AUDIT 2026-12-10 §1.3 P2）。
///
/// 登录态（mid > 0）一律用 `<mid>_<id>`；匿名/未登录（mid <= 0）沿用升级前的
/// 旧键 `<id>`，既有数据继续可读。
///
/// 迁移语义（三条，别只改一半）：
/// - 读：mid > 0 只读 scoped 键，**不**回落旧键 —— 旧键里是身份不明的数据，
///   回落会让后登录的账号看到前一个账号的进度；
/// - 写：一旦有 mid 就只写 scoped 键，旧键不再被写；
/// - 旧数据：不删。匿名用户仍读得到，登录用户读自己的 scoped 数据。
abstract final class AccountScopedKey {
  /// 播放进度（`GStorage.watchProgress`）。
  static String watchProgress({required int mid, required int cid}) =>
      mid > 0 ? '${mid}_$cid' : '$cid';

  /// 观看历史暂停状态的**服务端快照**（`GStorage.localCache`）。
  /// `Pref.historyPause` 读的就是当前账号的这一份（`HistoryPauseStore`）。
  static String historyPause(int mid) => mid > 0
      ? '${LocalCacheKey.historyPause}_$mid'
      : LocalCacheKey.historyPause;

  /// 本地缓存的「我的评论」（`GStorage.reply`）。
  static String reply({required int mid, required String id}) =>
      mid > 0 ? '${mid}_$id' : id;

  /// 升级前写入的旧键：只有 id，没有 mid 前缀。
  static bool isLegacy(String key) => !key.contains('_');

  /// [key] 是否是 [mid] 名下的 scoped 键。
  static bool ownedBy(String key, int mid) =>
      mid > 0 && key.startsWith('${mid}_');
}

/// `GStorage.watchProgress` 的账号维度读写 + 每账号容量上限。
/// 播放页与下载页都必须走这里，任一处用裸 cid 就会覆盖别人的进度。
///
/// 容量与淘汰顺序仿 [ReplyCache]：顺序表记在 `GStorage.localCache` 的
/// [recencyCacheKey]（尾部最近写入），上限按账号算（默认 [defaultCapacity]）。
/// 单测可显式传 [meta] 注入元数据箱；不传时使用已打开的 `localCache` 箱，
/// 箱未打开则退化为进程内内存记账（仍按上限淘汰，只是不跨重启持久化）。
abstract final class WatchProgressStore {
  /// 每个账号各自的条数上限。
  static const int defaultCapacity = 500;

  /// `GStorage.localCache` 里记录淘汰顺序的键。
  static const String recencyCacheKey = LocalCacheKey.watchProgressRecency;

  /// `GStorage.localCache` 里覆盖 [defaultCapacity] 的键（正整数才生效）。
  static const String capacityCacheKey = LocalCacheKey.watchProgressCapacity;

  static final Map<String, List<String>> _memoryRecency = {};

  static int capacityOf(Object? raw) =>
      raw is int && raw > 0 ? raw : defaultCapacity;

  static Box<dynamic>? _resolveMeta(Box<int> box, Box<dynamic>? meta) {
    if (meta != null) return meta;
    if (Hive.isBoxOpen('localCache')) return Hive.box<dynamic>('localCache');
    return null;
  }

  static List<String> _readRecency(Box<int> box, Box<dynamic>? meta) {
    final raw = meta != null
        ? meta.get(LocalCacheKey.watchProgressRecency)
        : _memoryRecency[box.name];
    return raw is List ? raw.whereType<String>().toList() : <String>[];
  }

  static Future<void> _saveRecency(
    Box<int> box,
    Box<dynamic>? meta,
    List<String> recency,
  ) {
    if (meta != null) {
      return meta.put(LocalCacheKey.watchProgressRecency, recency);
    }
    _memoryRecency[box.name] = recency;
    return Future.value();
  }

  static bool _visible(String key, int mid) => mid > 0
      ? AccountScopedKey.ownedBy(key, mid)
      : AccountScopedKey.isLegacy(key);

  /// 读 [mid] 名下 [cid] 的进度。
  ///
  /// 升级前的键只有 cid（全账号共用），登录态下摊上一个 mid 就没有记录
  /// ⇒ 离线下载视频的续播位置与「已看」标记会整体归零。所以 scoped 键命中
  /// 失败时把旧键的值搬到当前 mid 名下（每对 `<mid>_<cid>` 只搬一次）；
  /// **不删旧键**，匿名态（`mid <= 0` 直接读旧键）照旧可读。
  static int? read(
    Box<int> box, {
    required int mid,
    required int cid,
    Box<dynamic>? meta,
  }) {
    final key = AccountScopedKey.watchProgress(mid: mid, cid: cid);
    final scoped = box.get(key);
    if (scoped != null || mid <= 0) return scoped;
    final legacy = box.get('$cid');
    if (legacy == null) return null;
    box.put(key, legacy);
    final resolvedMeta = _resolveMeta(box, meta);
    final recency = _readRecency(box, resolvedMeta)
      ..remove(key)
      ..add(key);
    unawaited(_evict(box, resolvedMeta, mid, recency, touched: key));
    return legacy;
  }

  static Future<void> save(
    Box<int> box, {
    required int mid,
    required int cid,
    required int progress,
    Box<dynamic>? meta,
  }) async {
    final key = AccountScopedKey.watchProgress(mid: mid, cid: cid);
    await box.put(key, progress);
    final resolvedMeta = _resolveMeta(box, meta);
    final recency = _readRecency(box, resolvedMeta)
      ..remove(key)
      ..add(key);
    await _evict(box, resolvedMeta, mid, recency, touched: key);
  }

  static Future<void> delete(
    Box<int> box, {
    required int mid,
    required Iterable<int> cids,
    Box<dynamic>? meta,
  }) async {
    final keys = [
      for (final cid in cids)
        AccountScopedKey.watchProgress(mid: mid, cid: cid),
    ];
    await box.deleteAll(keys);
    final resolvedMeta = _resolveMeta(box, meta);
    final recency = _readRecency(box, resolvedMeta)
      ..removeWhere(keys.contains);
    await _saveRecency(box, resolvedMeta, recency);
  }

  static Future<void> _evict(
    Box<int> box,
    Box<dynamic>? meta,
    int mid,
    List<String> recency, {
    String? touched,
  }) async {
    final existing = box.keys.whereType<String>().toSet();
    recency.removeWhere((key) => !existing.contains(key));
    // 顺序表里没有的键（旧版本写入、迁移遗留）插到本次 touch 的 key 之前：
    // 宁可晚一轮淘汰，也不把用户既有数据当「最旧」优先删掉；同时不能把
    // 本次刚写的进度排到它们前面（否则存量超上限时首个被删的就是新进度）。
    final insertAt = touched == null ? recency.length : recency.indexOf(touched);
    var cursor = insertAt < 0 ? recency.length : insertAt;
    for (final key in existing) {
      if (!recency.contains(key)) {
        recency.insert(cursor, key);
        cursor++;
      }
    }
    // 上限按账号算：只淘汰本账号自己的最旧条目，别的账号与旧键不陪葬。
    final mine = [
      for (final key in recency)
        if (_visible(key, mid)) key,
    ];
    final capacity = capacityOf(meta?.get(LocalCacheKey.watchProgressCapacity));
    while (mine.length > capacity) {
      final key = mine.removeAt(0);
      recency.remove(key);
      await box.delete(key);
    }
    await _saveRecency(box, meta, recency);
  }
}

/// 「观看历史已暂停」的服务端快照（`GStorage.localCache`），一条 `bool`。
///
/// 写侧是 `UserHttp.pauseHistory` / `UserHttp.historyStatus` 的结果；读侧是
/// `Pref.historyPause`（心跳、直播、专栏的史上上报开关）。升级前只有一个
/// 不带 mid 的全局键，若读侧只认旧键，曾暂停过历史的用户会永久停在已暂停
/// （键值跨升级持久，之后在 App 内恢复历史也无效）。
abstract final class HistoryPauseStore {
  /// 当前 [mid] 的快照。旧键（升级前身份不明的全局值）搬到第一个读它的
  /// 登录账号名下并清掉 —— 只有一次归属，别的账号不会继承；匿名态先读旧键。
  /// 读失败（箱未初始化/已关闭）一律按「未暂停」处理：这里只产出一个上报
  /// 提示，不值得让调用方崩。
  static bool read(Box<dynamic> box, {required int mid}) {
    final key = AccountScopedKey.historyPause(mid);
    try {
      final scoped = box.get(key);
      if (scoped is bool) return scoped;
      if (mid <= 0) return false;
      final legacy = box.get(LocalCacheKey.historyPause);
      if (legacy is! bool) return false;
      box
        ..put(key, legacy)
        ..delete(LocalCacheKey.historyPause);
      return legacy;
    } catch (_) {
      return false;
    }
  }

  static Future<void> save(
    Box<dynamic> box, {
    required int mid,
    required bool paused,
  }) => box.put(AccountScopedKey.historyPause(mid), paused);
}

/// `GStorage.reply`（本地「我的评论」缓存，开关 `Pref.saveReply`）的
/// 账号维度 + LRU 上限。
///
/// 箱与元数据箱由调用方注入（生产为 `GStorage.reply` / `GStorage.localCache`），
/// 所以能脱离 App 初始化单测。淘汰顺序记在元数据箱里，形如
/// `['1_117', '2_118']`，尾部是最近写入的键。本箱没有单条读，读都是整箱列取，
/// 因此「最近使用」= 最近写入/更新。
///
/// 一个箱装所有账号，但 [capacity] 是**每个账号**各自的条数上限：淘汰只动
/// 写入方自己的条目，别的账号不会因为这里写了几条就被连带删掉（B3-02）。
class ReplyCache {
  factory ReplyCache({
    required Box<Uint8List> box,
    required Box<dynamic> meta,
    required int mid,
    int? capacity,
  }) => ReplyCache._(
    box,
    meta,
    mid,
    capacity ?? capacityOf(meta.get(LocalCacheKey.replyCacheCapacity)),
  );

  ReplyCache._(this._box, this._meta, this.mid, this.capacity);

  /// 每个账号各自的条数上限。
  static const int defaultCapacity = 200;

  /// `GStorage.localCache` 里覆盖 [defaultCapacity] 的键（正整数才生效）。
  static const String capacityCacheKey = LocalCacheKey.replyCacheCapacity;

  /// `GStorage.localCache` 里记录淘汰顺序的键。
  static const String recencyCacheKey = LocalCacheKey.replyCacheRecency;

  /// `GStorage.localCache` 里记录「旧键归给了哪个账号」的键。
  static const String legacyOwnerCacheKey = LocalCacheKey.replyLegacyOwner;

  static int capacityOf(Object? raw) =>
      raw is int && raw > 0 ? raw : defaultCapacity;

  final Box<Uint8List> _box;
  final Box<dynamic> _meta;
  final int mid;
  final int capacity;

  List<String> get _recency {
    final raw = _meta.get(LocalCacheKey.replyCacheRecency);
    return raw is List ? raw.whereType<String>().toList() : <String>[];
  }

  Future<void> _saveRecency(List<String> recency) =>
      _meta.put(LocalCacheKey.replyCacheRecency, recency);

  bool _visible(String key) => mid > 0
      ? AccountScopedKey.ownedBy(key, mid)
      : AccountScopedKey.isLegacy(key);

  /// 当前账号可见的评论缓存（会先做旧键迁移）。
  List<Uint8List> values() {
    adoptLegacyKeys();
    return [
      for (final key in _box.keys)
        if (_visible(key as String)) _box.get(key)!,
    ];
  }

  /// 当前账号名下的 `rpid -> 值`，**不**做旧键迁移：身份不明的旧键不属于
  /// 任何账号，不进导出归档（`reply.json` 只装当前账号的评论）。
  Map<String, Uint8List> visibleEntries() {
    final prefix = mid > 0 ? '${mid}_' : null;
    final entries = <String, Uint8List>{};
    for (final key in _box.keys.cast<String>()) {
      if (!_visible(key)) continue;
      final id = prefix == null ? key : key.substring(prefix.length);
      entries[id] = _box.get(key)!;
    }
    return entries;
  }

  /// 迁移：升级前的键只有 rpid、没有 mid 维度，整箱数据身份不明。
  ///
  /// 只有这台设备的评论箱**还没有任何 scoped 键**（升级后没写过，也没导过
  /// 别的账号的数据）时，才把旧键一次性搬到当前账号名下（值不动、不丢数据），
  /// 并把归属记进 [legacyOwnerCacheKey]。箱里一旦已经有 scoped 数据，旧键再
  /// 归给现在打开页面的账号，就是把上一个账号的评论不可逆地错标到这个人名下
  /// （B3-02），此时保持旧键原样：登录账号看不到它，匿名态（`mid <= 0`）照旧读。
  void adoptLegacyKeys() {
    if (mid <= 0) return;
    final legacy = [
      for (final key in _box.keys)
        if (AccountScopedKey.isLegacy(key as String)) key,
    ];
    if (legacy.isEmpty) return;
    final owner = _meta.get(LocalCacheKey.replyLegacyOwner);
    if (owner is int) {
      if (owner != mid) return;
    } else if (_box.keys.any(
      (key) => !AccountScopedKey.isLegacy(key as String),
    )) {
      return;
    }
    final adopted = <String>[];
    for (final oldKey in legacy) {
      final value = _box.get(oldKey);
      final newKey = AccountScopedKey.reply(mid: mid, id: oldKey);
      if (value != null && !_box.containsKey(newKey)) {
        _box.put(newKey, value);
        adopted.add(newKey);
      }
      _box.delete(oldKey);
    }
    _meta.put(LocalCacheKey.replyLegacyOwner, mid);
    if (adopted.isNotEmpty) {
      // 迁移来的条目此前不参与 LRU 记账，补进顺序表尾部（不是队首）：
      // 否则下一次 `_evict` 会把它们当成最旧，优先删掉用户刚迁过来的数据。
      _saveRecency(_recency..addAll(adopted));
    }
  }

  /// [entries] 的键是 rpid 十进制串。
  Future<void> putAll(Map<String, Uint8List> entries) async {
    if (entries.isEmpty) return;
    final recency = _recency;
    final scoped = <String, Uint8List>{};
    for (final entry in entries.entries) {
      final key = AccountScopedKey.reply(mid: mid, id: entry.key);
      scoped[key] = entry.value;
      recency
        ..remove(key)
        ..add(key);
    }
    await _box.putAll(scoped);
    await _evict(recency);
  }

  Future<void> put(String id, Uint8List data) => putAll({id: data});

  Future<void> delete(String id) async {
    final key = AccountScopedKey.reply(mid: mid, id: id);
    await _box.delete(key);
    await _saveRecency(_recency..remove(key));
  }

  /// 只清当前账号的缓存，别的账号不受影响。
  Future<void> clear() async {
    final keys = [
      for (final key in _box.keys)
        if (_visible(key as String)) key,
    ];
    if (keys.isEmpty) return;
    await _box.deleteAll(keys);
    await _saveRecency(_recency..removeWhere(keys.contains));
  }

  Future<void> _evict(List<String> recency) async {
    final existing = _box.keys.cast<String>().toSet();
    recency.removeWhere((key) => !existing.contains(key));
    // 顺序表里没有的键（旧版本写入、迁移遗留）没有可靠的写入时间，追加到
    // 队尾而不是插队首：宁可晚一轮淘汰，也不把用户数据当「最旧」优先删掉。
    for (final key in existing) {
      if (!recency.contains(key)) recency.add(key);
    }
    // 上限按账号算：只淘汰本账号自己的最旧条目，别的账号的缓存不陪葬。
    final mine = [
      for (final key in recency)
        if (_visible(key)) key,
    ];
    while (mine.length > capacity) {
      final key = mine.removeAt(0);
      recency.remove(key);
      await _box.delete(key);
    }
    await _saveRecency(recency);
  }
}
