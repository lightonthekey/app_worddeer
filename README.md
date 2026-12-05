# app_worddeer · 词鹿英语

英语单词学习 App（Flutter / Android）。词库来自 tooldeer.com 的 6 个英语小工具，A1–C1 共 7201 词。

## 目录结构

```
app_worddeer/
├─ design/            ← ★ HTML 原型文件夹（做功能前先在这里出效果）
│  ├─ game-v2.html    可玩原型：配对棋盘 v2（巩固台 + 4 行棋盘 + 结算）
│  ├─ demo1.html      闯关首页参考原型（级别→单元→关卡链、会员锁、付费墙）
│  ├─ shots/          原型截图存档
│  └─ README.md       原型工作流 + 已定稿规则（务必先读）
├─ lib/
│  ├─ main.dart       入口，4 tab 壳（学习/复习/词典/我的）
│  ├─ bank.dart       词库加载（assets/words.json，远程包优先）
│  ├─ progress.dart   SRS 间隔重复（7 档，10 分钟→30 天，box≥5 掌握）
│  ├─ curriculum.dart 课程进度（级别 / 每关 20 词 / 每 5 关复习 / 主题 / 今日目标）
│  ├─ backend.dart    后台地址单点 + 统一 JSON 请求（{code,message,data}）
│  ├─ auth.dart       账号（登录/注册/会话恢复/登出）
│  ├─ content_sync.dart 词库内容包同步（改词不发版）
│  ├─ progress_sync.dart 学习进度云同步（本地优先 + 异步增量）
│  ├─ entitlement.dart 会员权益（付费墙唯一数据源）
│  ├─ pay.dart        支付（下单/凭证校验/恢复购买/删号，沙箱 mock 占位扣款）
│  ├─ audio.dart      发音（先读本地缓存，未命中下载落盘；默认跟随后台域名，--dart-define=AUDIO_BASE 可覆盖）
│  ├─ crash.dart      崩溃上报（Sentry；--dart-define=SENTRY_DSN 注入，未配置时只打日志）
│  ├─ confetti.dart   配对成功的纸屑粒子（Canvas + Ticker，固定 1/60 步长）
│  ├─ ui.dart         主题/配色
│  ├─ preview.dart    无需首页直达各玩法（--dart-define 或路由 ?q=flash|choice|spell|listen）
│  ├─ match_probe.dart 配对棋盘截图入口（跑自动演示并导出帧，仅开发用）
│  ├─ session_choice_probe.dart 选择题版「练一下」截图（390×844 手机框 + 底部手势条）
│  └─ pages/          home / match（配对棋盘 v2 + 巩固台）/ session / review / dict / me / login / paywall / checkin
├─ windows/           桌面预览工程（430x900 手机比例窗口，仅用于快速看 UI）
├─ assets/            words.json（7201 词，8 元组紧凑数组）
├─ design/app-icon/   图标母版 + 导出脚本（export-apple-icons.sh / export-android-icons.py）
├─ tools/asset_build/ 词库再生成脚本（TSV 源；build_db.py 是早期 SQLite 方案，App 已不用）
└─ test/              冒烟测试 + 配对游戏回归（4 行首屏 / 巩固台左移 / 配错不换位 / 整局结算）
                       + 答题页回归（单题答完不跳结算页 / 反馈面板不重复释义 /
                         小屏不溢出 / 底部安全区留白）
```

## 购买与删号（第 5 项）

- `pages/paywall.dart` 点开通：`Pay.createOrder` →（扣款占位）→ `Pay.verify` →
  服务端校验凭证 → 事务内发权益 → `Ent.refresh`。全程服务端判定，客户端拿不到凭证就开通不了
- **扣款占位**：沙箱联调用 `mock:txid:original:product_id` 凭证（服务端 `pay.sandbox: true`
  才接受）；接真实 IAP 只改 `Pay.purchase`，换成 StoreKit 调起支付并返回 JWS
- **恢复购买**：verify 成功的凭证留存在 prefs，换机/重装后 `Pay.restore` 批量上交补录；
  同一交易号跨账号会被服务端唯一约束拒绝（防薅）
- **删除账号**：我的页底部红色入口（Apple 审核硬性要求），服务端硬删账号/进度/权益，
  订单匿名保留（财务凭证 + 防收据重放）

## 会员与付费墙（第 4 项）

**App 里没有任何 `if (vip)` 的业务判断**，也没有硬编码"免费几关/几个主题"。
锁不锁只问 `Ent`：`canLevel(lv)` / `canUnit(index)` / `canTheme(index)`，
答案来自后台 `GET /api/v1/worddeer/entitlement` 的 `limits`（后台「会员套餐」页可改，不发版）。

- 拉取时机：启动、登录/登出、打开付费墙前；失败沿用上次缓存
- 离线兜底：没有缓存用内置保守免费档（A1/A2、每级 2 关、每级 1 个主题）
- 缓存里记着到期时间的，本地判定已过期立即按免费算，不等服务器
- 免费额度学完后，首页主卡片变成开通引导，而不是卡在第 3 关反复点
- `pages/paywall.dart`：套餐对比 + 权益列表 + 开通/恢复购买占位；**第 5 项**接 IAP 时只改 `_buy`

## 已移植：首页 / 主题 / 打卡（对照 `design/home-pick.html`）

原稿：`design/home-v3-terrace.html`（首页台地地图）、`theme-v2-ladder.html`（主题阶梯）、
`checkin.html`（连胜日历）。

**首页**（`lib/pages/home.dart`）
- 三种模式共用顶栏：左上角级别胶囊 → **从顶栏下方滑出**的下拉面板（级别 / 本级别进度 /
  今日目标 / 已掌握·待复习·易错 / 换主题·去复习·打卡）；右上角火焰直连打卡页。
- 关卡沿一条正弦曲线向下（一个周期 5 关，幅度 ±68 且随屏宽收窄），
  每 5 个学习关 + 1 个复习关裹进一块交替色带（台地），色块本身就是进度条。
- 走过的段画实线、没走的画圆点虚线；当前关带柔光圈 + 🚩 + 侧面的「继续 · U9」标签。
- 打开首页自动滚到当前关（`_autoScrolled` 记已滚过的目标，重建不会把人拽回去）。
- 当前关的标签放在**节点侧面**而不是正下方：正下方会和下一关撞在一起（下一关常往那侧偏）。

**关卡表**（`lib/curriculum.dart`）
- `perUnit = 20`，`learnPerReview = 5`；关数**按词库算**（`ceil(词数/20)` 个学习关，
  每 5 个之后插一关复习，复习关 = 这 5 关的 100 词）。A1 现在是 53 + 10 = 63 关。
- 界面上的「x / y 关」「已学 x / y 词」全部走 `unitCountOf()` / `wordCountOf()`，不再有 12。

**主题**（同一文件 `_themeBody`）
- 卡牌左右交错（奇数张缩进 46）+ 卡间直角折线（`_LadderPainter`，几何确定，不依赖布局回调）。
- 每张卡带 44dp 主题图标；四种状态：已学完 / 当前（紫卡 + 卡内进度条）/ 未开始 / 会员金锁。
- 底部常驻「继续 · 主题名」，指向第一个没学完的主题。

**打卡**（`lib/pages/checkin.dart` + `lib/checkin.dart`）
- 数据源是 `Progress.days`（`Set<String>` 按天存），不再用计数器：
  跨天/改系统时间都不会漂移，而且画得出历史。日历与「最长连胜」都从这一份算。
- 学完任意一关就算打卡：`Curriculum.addToday()` → `Progress.markCheckin()`。
- 算法（`MonthGrid` / `runsIn` / `longestRun` / `countInWeek`）单独放 `lib/checkin.dart`，
  不依赖 Flutter，`test/checkin_test.dart` 直接测，不用起整棵树。

## 已移植：配对棋盘 v2（`lib/pages/match.dart`）

首页点关卡或主题进入 —— 两种模式共用同一套棋盘（只有一种展示方式：左列英文、右列中文），
仅结算文案按场景区分（「本关完成」/「主题完成」）。自由练习仍走 `session.dart` 的四选一·拼写·听音混排。
原稿是 `design/game-v2.html`（可玩原型），逻辑、配色、时间轴逐项对齐。

**布局**（自上而下）：标题栏 + 计时 → 进度条 → **巩固台** → 4 行棋盘 → 底部提示。

**手感（2026-11-30 调整）**
- 卡片**高度由内容撑开**，只保一个 58dp 下限（原来 4 行 `Expanded` 撑满，真机约 150dp）。
  一局要配 10 对，手指从第一行划到最后一行来回几十次，撑满屏幕的写法打两关手腕就酸。
  释义长的牌自然高一点、短的矮一点，左右两列各流各的 —— 这是刻意的参差感。
- **不再"先量字再定死高度"**：真实字体折行偶尔比量出来多一行，卡片就会被判溢出
  （红黑条纹）。现在尺寸来自真实布局；"放不放得下"只用「一行高度 × 行数」估上限，
  估高一点最多是保守，不会算漏。
- 副文字（音标 / 释义）各放大一号（12.5 / 12），**最多两行**，第三行起用省略号收掉。
- 卡片间距 **7dp**（12 显得太散，一行行分得太开，扫视要多跳一截）；屏幕高、牌矮时行距会
  自适应拉到最多 14dp，剩下来的才给底部休息区 —— 否则高屏上牌挤在上面、下面空一大片。
- 卡片**上下内边距 12dp**（原来 6）：字贴着上下边框时，两行释义会糊成一整块色块，
  分不清"这是牌"还是"这是文字"。行距收窄 + 留白加厚，净高度基本不变但呼吸感不同。
- 牌面主文字字重 **w500**（原来 w600）。w600 在中文字体里没有对应字面，会落到 w700
  的字形上，看着就是"加粗"，跟释义的粗细差太多。
- 牌桌**不再贴屏幕底边**：剩下的空间留给拇指当休息区，底部提示 `_foot()` 跟着牌桌走，
  不再钉在屏幕最底边 —— 否则中间会空出一条很突兀的带子。极矮屏（<600）上牌桌
  外面套了一层可滚动容器兜底，多出的十几像素能滑到，而不是画溢出条。
- `test/match_test.dart` 的「小屏不溢出」守这条。
- **点英文卡会读一遍发音**（`Voice.say`）。配对游戏里没有别的入口能听发音，
  边配边听，音和形才对得上；连点两次会打断上一声，由 `Voice` 自己处理。
- 配对成功换成合成的双音提示（`lib/sfx.dart` → `assets/sounds/success.wav`），
  监听网页工具 `engmatch.html` 的音色（660Hz→880Hz，各 0.12s），结算放四音琶音（523/659/784/1046）；
  「我的 → 设置 → 游戏音效」可单独关掉。

**规则**
- 左列英文、右列中文，**4 行**。开局两列各自打乱，配对的两张通常不在同一行，靠词义找，不靠位置。
- **英文列位置固定**：哪格消失就补哪格，位置永远不动，当「锚点」用。
- **中文列每次配对后整列重排**，且保证没有任何一行左右是同一个词 ——
  只换一格的话位置固定下来，用户闭眼点同一行就能连对；整列洗开就没有这个漏洞。
- 点左边英文再点右边中文：判定正确 → 两张变绿轻轻一抬 → **合拢飞向巩固台** → 棋盘原地补新词。
- 判错：只有被点的两张变红上下颠（420ms），颠完恢复白卡。**不退场、不换词、不挪位**，
  同一个词的另一半也不做任何标记（变了就等于把答案指出来）。
- 桌面清空且队列空 → 结算（配对 / 一次选对 / 最高连击）。

**巩固台**（顶部那条 76dp 的区域）
- 一关的词**全留着**（最多 10 对），左旧右新，位置本身就是时间顺序。
- 一屏露 **3 个整格 + 左边缘前一格的一小条（1/5）**。词还少（≤3 个）时用铺满宽度，
  齐整好看；超过 3 个槽宽自动收窄，滚到最右时左边天然露出一截邻居卡 ——
  这就是"这排还能往左滑"的暗示。之前一屏正好 3 格严丝合缝，看着像静态表格，
  没人会想到能滑。
- 新词落位时绿框 + 放大字号高亮 2 秒；轨道**只在贴着最右时**跟拍，
  用户自己往回翻就不抢（认 `UserScrollNotification`，程序自己滚不发）。

**中文释义**：中文卡主行是 `zh`，副行是 `detail`（完整释义，最多 2 行，超出用省略号截断）。
自己玩的时候会看释义，所以不复用旧的「缩略成 2 条义项」那套（`_brief` 已删）。

**动效时间轴**（`_T` 常量，微调节奏只改这一处）

| 时刻 | 发生什么 |
| --- | --- |
| 0–140ms | 判定缓冲（太短会看不清点了哪两张） |
| 140ms | 两卡变绿 + 轻抬（停在 -3.5px 的悬浮位）；底部显示 `✓ milk = 牛奶`；**立即解锁** |
| 140–620ms | 绿卡原地停留，用户已可点下一组 |
| 620ms | 两张卡藏起来，两个克隆「合拢」飞向巩固台（340ms） |
| 740ms | 棋盘原位补新词（英文格不动，中文列重排） |
| 960ms | 落到巩固台；若已满 3 个，整条左移一格（300ms） |

**关键**：从 140ms 起就不再锁操作。飞行、补位、巩固台左移全是背景动画，手快可以一路配下去。

配错不走上面这条：判定 140ms 后 2 张卡变红抖动 420ms，520ms（`_T.wrong`）时红标撤掉、解锁，牌面完全没动。

实现上两个坑值得记着：
- 巩固台左移用 `AnimationController` + `Transform.translate`，**落位串行化**（`_shelfChain`）：
  左移动画没走完不插下一张，否则第二张会算错位置。
- 卡片坐标要从 `GlobalKey` 的 RenderBox 换算到页面 Stack 坐标系（`_rectOf`），
  飞行的起点是两张卡的中心、终点是目标槽位的中心 —— 位移过程中槽位必须还没开始平移。

纸屑是 Canvas 粒子（`lib/confetti.dart`）：实心色块，重力 `.062/frame²` + 阻力 + 左右摆动 + 自转，寿命 2.7–4.2 秒，前 60% 实心后 40% 淡出；固定 1/60 物理步长，掉帧设备上飘落速度也一致。

三条约束保证纸片「向四周散开」而不是「从中间竖着掉下来压住学习区」：

- **只在两张卡上炸**（各 10 片，合计 20 片；早先各 20 片纸太满，会糊住旁边的牌面），不在两卡连线的中点单开爆点 —— 中点在屏幕中缝，那里的纸片很容易贴着中线往下走。
- **横向速度有下限**（`kMinVx = 1.6`，衰减到底也不低于 1.2）：`vx ≈ 0` 时后半程只剩重力，纸片会变成一条竖线直直落下。
- **下落 260~350px 就开始淡、再掉 90px 彻底消失**（`kFallFadeStart` / `kFallFadeWidth`，每片起始值随机，错开退场），不让长尾穿过下半屏牌面。

回归用例在 `test/confetti_test.dart`：断言「不存在 `vy > 2 && |vx| < 1.2` 且压在中缝的可见纸片」和「下落深度不超过阈值」。

> 粒子层的 Ticker 必须**整个 State 只创建一次**，用 `start()` / `stop()` 控制。
> 早期写成「粒子清空就 stop 并置 null、下次爆炸再 `createTicker`」，
> 但 `SingleTickerProviderStateMixin` 内部也持有 ticker，只允许创建一次，
> 第二次会抛 `multiple tickers were created`，新纸屑没人推进 —— 表现为碎片停在爆点不动、越玩累积越多。
> 回归用例：`test/confetti_test.dart`（连打三轮）、`test/match_test.dart`（连打两对）。
> 想肉眼复现/验证：`flutter run -t lib/match_probe.dart -d windows --dart-define=DEMO=3`，
> 连打三对、每对结束截一张 `flutter-soak-N.png` 并打印 `particles=0`。

> 卡片动画的「重播」判据要用 State 自己记的序号，**不能拿 `old.card.fxNonce` 比**：
> `_CardView` 的 `card` 是一个**可变对象**，`old.card` 和 `widget.card` 指向同一个 `_Card`，
> 所以 `old.card.fxNonce != widget.card.fxNonce` 恒为 false —— 动画只在 `initState` 播过一次，
> 之后 hop / shake / 补位 fade 全都不播，`_t` 停在 1，卡片直接跳到终点姿态
> （用户看到的就是「跳了一下就定格 / 凹进去」）。现在用 `_seen` 字段记住上一版序号来触发。
> 回归用例：`test/match_test.dart` 的「答对的卡只是「轻轻一抬」」，逐 50ms 采样 Transform，
> 断言 hop 全程 `dy ≤ 0`（不许压进桌面）、抬升不超过 12px，且收尾停在 `-3.5px`。

> 补位位置的回归：`test/match_test.dart` 的「补位不再固定在原位」（连打 6 对，检查新词
> 换了格子、且整桌没有一行左右同词）和「一直点同一行不会连对」（模拟用户不动脑，
> 固定点第 2 行 6 次，全程断言那一行左右不是同一对）。

**看效果**

```bash
# 真机/桌面交互（首页 → 关卡）
flutter run -d windows

# 自动演示并导出关键帧到 design/shots/
#   DEMO=1 正确  2 配错  3 连打三对查纸屑残留  4 答对后悬浮态（4 张）  5 密集连拍（做 GIF）
flutter run -t lib/match_probe.dart -d windows --dart-define=DEMO=1
```

## 工作流（重要）

**做一个功能前，先在 `design/` 用 HTML 实现并确认，再移植到 Flutter。**

1. 改/建 `design/demo*.html`（单文件、无构建、可直接点）
2. 无头 Chrome 截图存到 `design/shots/`（命令见 design/README.md）。
   **该目录已 gitignore**：截图是验证产物，只在本机留档，不进仓库。
3. 交互规则定稿后翻译成 Dart
4. `flutter analyze && flutter test` 通过再提交

## 常用命令

```bash
flutter pub get                 # 拉依赖
flutter analyze                 # 静态检查
flutter test                    # 冒烟测试（注意先清掉代理环境变量）
flutter run -d windows          # 桌面预览（快，改 UI 用这个）
flutter run -d emulator-5554    # 安卓模拟器
flutter build apk --release     # 出包（build/app/outputs/flutter-apk/）

# 带崩溃上报出包（DSN 从 Sentry 项目设置里拿，不要写进仓库）
flutter build appbundle --release \
  --dart-define=SENTRY_DSN=https://<key>@o<org>.ingest.sentry.io/<project>
```

**最省事：双击脚本**
- `run-win.bat` → 在 **Windows 桌面**跑（430x900 手机比例窗口），改 UI 最快，不用等模拟器
- `run.bat` → 在 **Android 模拟器**跑（emulator-5554）

两个脚本都会清代理变量再 `flutter run`（改完代码在终端按 `r` 热重载，`q` 退出）。

Android Studio 里想用绿色 ▶ 运行，需要先装 Flutter 插件：
`File → Settings → Plugins → Marketplace → 搜 Flutter → Install（会连带装 Dart）→ 重启`，
然后 `Settings → Languages & Frameworks → Flutter → Flutter SDK path` 填 `D://flutter`；
重启后右上角 Select Device 选 `Medium_Phone_API_37.0`，Run 配置选 Flutter、Dart entrypoint 选 `lib/main.dart`。

> 本机注意：`flutter test` 需要清空 http_proxy/https_proxy，否则 flutter_tester 的 WebSocket 连不上。
> Gradle 已设 `kotlin.incremental=false`（增量缓存在这台机器上会崩）。

## 已知事项

- **全局字号**：`ui.dart` 的 `kTextScale = 1.08`（约「大一号」），在 `MaterialApp.builder`
  里用 `MediaQuery.withClampedTextScaling` 统一放大，所有页面和 push 出来的路由一起生效；
  上限 `kTextScaleMax = 1.35`，再大的系统字会挤坏卡片。**不要再写 9 / 9.5 号字**，
  最小按 `kMinFontSize = 10` 起（乘完缩放实际 ≥10.8）。
- **单词详情页**：`lib/pages/word_detail.dart`，从词典、复习列表、游戏巩固台的词格都能进。
  内容是「词头 + 美/英双发音 + 释义 + 标签 + 学习记录 + 练一下这个词」，
  进页面自动读一次发音。例句与词形变化库表里还没有，页面底部先留说明。
- **「练一下」是单题场景**：`SessionPage.items.length == 1` 时答完**不自动翻页**，
  「答对了」和这个词留在原地，底部按钮变「完成」直接 pop 回详情页。
  「今天又前进了一步」的结算页只给整轮复习/学习用 —— 练一个词也弹它，
  用户连答案都来不及看（见 `test/session_page_test.dart`）。
  反馈面板只放「单词 + 发音 + 译文」，**不再重复 `w.detail`**：题干卡片上已经整行排过，
  同一段字一屏出现两次，反而分不清哪行是答案。
- **游戏页字体是临时可调项**（2026-11-30 加，等设计师在手机上定稿后写死）：
  设置页「游戏页字体 · 临时」里四个字号（英文单词 / 中文翻译 / 音标 / 释义）
  各自一条滑杆，外加两组字重胶囊（主文字、副文字）。
  值存在 `AppSettings`（`gameEnSize` / `gameZhSize` / `gamePhSize` / `gameDeSize` /
  `gameMainWeight` / `gameSubWeight`），`match.dart` 的 `_mainStyle` / `_subStyle` 直接读，
  量高度也走同一套，所以改字号不会把牌裁掉。定稿后：把 `kDef*` 默认值改成截图上的数，
  再删掉设置页那一块和 `test/me_page_test.dart` 里的持久化用例即可。
- **答题页底部固定操作区**（`session.dart` 的 `_footer`）：`SafeArea(minimum.bottom: 22)`
  是必须的 —— 全面屏底部有 24~34 的手势条，只给 `padding: 16` 会让「完成」被压在
  手势条底下（小米 13 上实测过）。按钮高度 52、上方 14 的间距 + 顶部发丝线，
  和滚动内容分层；内容不足一屏时用 `ConstrainedBox(minHeight: 视口-32)` 把题干居中，
  底下不会空一大片。单题不显示进度条（只有一题，空槽看着像卡住）。
  回归用例：`test/session_page_test.dart` 里的小屏 320×640 和「底部安全区」两条。
- **答题页字重**：题干单词 / 译文用 `w500`–`w600`（`w700` 太黑）。
  中文字体没有 600 这个字面，写 `w600` 会落到 **700** 的字形上，想要「中等」必须用 `w500`。
- **游戏音效**：`tools/gen_sfx.py` 合成 `assets/sounds/{success,finish}.wav`（无版权素材，
  44.1kHz/16bit 单声道），`lib/sfx.dart` 用**独立的** AudioPlayer 播放 —— 不能和发音共用，
  否则配对成功的音效会把正在播的单词发音掐掉。改音色只改脚本再跑一次。

- **发音**：音频已从 tooldeer 主站迁到 platform_meta 的 `resource/public/audio/eng`
  （7201 词 × 美/英，约 324MB，不入 git），App 走 `/api/v1/worddeer/audio`，
  命中即回一年强缓存。客户端第一次播放会下载并落到 `getApplicationCacheDirectory()/audio`，
  一关开场顺手预取 20 词，之后重听/复习不再走网络；缓存超过 50MB 按最久未播清理到 35MB。
  三步（本地→下载→流式）都失败才弹一次「发音加载失败」，3 秒内不重复弹。
  文件名规则三处必须一致：`audio.dart` `cacheName` / `audio.go` `audioSafeName` /
  `tools/fetch_eng_audio.py` `safe_name`——任何一处改了都会变成「服务器有文件、App 一直下载失败」
- **深色模式**：6 套色板各有一份暗色版（`kDarkPalettes`），「我的 → 外观主题」里选
  跟随系统 / 浅色 / 深色，写盘键 `ui.themeMode`。页面里所有「白底容器」必须用 `kCard`
  （= 亮色纯白 / 暗色抬高一档的深灰），**不要写 `Colors.white`**——那是深色下变成白板的第一来源；
  语义色浅底（`kGreen50` / `kAmber50`）是 getter，会跟着亮度换，所以不能放进 `const` 构造
- C2 级词库为空。主题数两套口径要分清：**内容包下发的是每级 12 个（全校 60）**，
  而内置词库按 `word.topic` 推导会得到 A1 41 个（全校 131）——首次离线启动、
  还没同步过内容包时看到的是后者，联网同步后会变 60。改文案别写死数字（用 `themeCount()`）
- **真实内购尚未接入**：`Pay.purchase` 只在 debug 包造 mock 凭证；
  release 包会直接抛「内购暂未开放」，避免服务端 sandbox 开着时被白拿会员。
  接 IAP 时只改 `Pay.purchase`，把 App 返回的凭证交给 `Pay.verify`，其余流程不变。
- **正式签名未配置**：把上传密钥放到 `android/key.properties`（四行：
  `storeFile` / `storePassword` / `keyAlias` / `keyPassword`），
  `app/build.gradle.kts` 会自动启用 `release` 签名；没有该文件时 release 包
  退回 debug 签名并在构建日志里警告 —— 这种包不能上架。
- **图标**：iOS 15 个尺寸 + macOS 7 个 + Android 传统 5 个密度 + 自适应图标（`mipmap-anydpi-v26`）
  都是小鹿脸，母版在 `design/app-icon/source/`，改图后跑两个导出脚本（见该目录 README）。
- **崩溃上报**：`lib/crash.dart`，用 Sentry 而不是 Firebase —— Crashlytics 走 Google Play
  服务，中国大陆的安卓机基本没装 GMS，崩溃发不出去。DSN 用 `--dart-define=SENTRY_DSN=...`
  注入，**没注入时 SDK 完全不启动**，只装一个打日志的兜底 handler，本地/内测包不受影响。
  只收崩溃（`tracesSampleRate = 0`、会话统计关闭、不自动带 IP），登录后只挂账号数字 id，
  不发用户名。`_boot` 里单模块初始化失败会作为非致命事件上报（tag `where=boot.xxx`）。
  Dart 崩溃要看到函数名，出包时加 `--obfuscate --split-debug-info=build/symbols`，
  并把 `build/symbols` 用 `sentry-cli debug-files upload` 传到同一个项目（不上传就只有地址）。
- **Android 打包**：`flutter build apk --release` 出的是 3 个 ABI 的通用包（约 59MB，含 Sentry 原生库），
  上架请用 `flutter build appbundle`（商店按机器下发，用户实际只下 ~20MB），
  或 `--split-per-abi` 自出三个包。
- 设计原型中已定稿的规则（每关 20 词、4 对 4、错词回流、每 5 关复习、主题每级只开第一个…）见 `design/README.md`

## 健壮性约定（改动时别破坏）

| 位置 | 约定 |
|---|---|
| `main.dart` `_boot()` | 每个模块单独 try/catch。以前串行 await，词库包结构不对就永久白屏；失败要 `Crash.report(where: 'boot.xxx')` |
| `crash.dart` | 所有网络/存储类新模块的首次初始化失败都走 `Crash.report`，别只 `debugPrint` —— 用户看不到的失败只能靠上报发现 |
| `bank.dart` `applyRaw` | 逐行容错 + 跳过坏行；一条有效词都没有时**保留现有词库** |
| `bank.dart` `load()` | 远程包读不出来 / 解析不出词条，都要回退内置 `assets/words.json` |
| `auth.dart` `UserInfo` | 昵称是选填的，界面一律用 `displayName` / `initial`，不要直接 `.characters.first` |
| `pages/login.dart` | **注册必须勾协议 + 昵称按 rune 计 ≤16**（与后台 `utf8.RuneCountInString` 同口径）。登录模式不显示勾选框；协议链接用 `openLegal()`，别改成自造 URL |
| `progress_sync.dart` | 同步收尾只清「本轮确实推成功」的脏标记（按 `last` 快照比对），同步期间的新进度必须留下 |
| `curriculum.dart` | debug 演示数据只留内存（`_demo`），用户真开始学时要 `_endDemo()` 清掉并落盘 |
| `curriculum.dart` `unitsOf` | 关数按词库算，别写死；复习关取「最近 5 个学习关」，且整个级别学完不再补复习关 |
| `progress.dart` `days` | 打卡按天存 `Set`，别改回计数器（跨天/改时间会漂移，且画不出日历） |
| `entitlement.dart` `canUnit` / `canTheme` | 会员一律直接放行；后台额度只用来限制免费档，不能反过来锁会员 |
| `entitlement.dart` `Limits.fromJson` | `units_per_level` / `themes_per_level` 上限 999（别写回 12：A1 有 63 关、41 个主题，会被静默截断） |
| `pages/session.dart` `SessionPlan.build` | 每日新词/复习量取 `min(用户设置, 权益上限)`，会员过期后不能继续按旧额度学 |
| `android/src/main/AndroidManifest.xml` | `allowBackup="false"`（prefs 里有 token）；**不要**加 `usesCleartextTraffic`，明文只允许 debug/profile 包 |
| 界面文案 | 词数 / 主题数 / 版本号一律从 `bankSummary()` / `themeCount()` / `kAppVersion` 取，不写死 |
| 容器底色 | 一律 `kCard` / `kCardAlt` / `kBg`，`Colors.white` 只用于「压在彩色上的文字和图标」 |
| 语义色浅底 | `kGreen50` / `kAmber50` 是 getter（随亮暗切换），不能写进 `const` |
| 无障碍 | 纯颜色表达状态的地方（关卡节点、主题卡、答题选项）都要带 `Semantics` 的 label/selected，图标按钮带 `tooltip` |

