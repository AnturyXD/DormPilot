# DormPilot · 宿舍智控台

夜里 29 ℃，高温通风想开风扇，夜间静音却要求关机。哪条规则会生效？DormPilot 可以在手机上改动条件、预演结果，再按执行顺序查看每台设备为什么改变或保持原状。所有环境和设备都在本地模拟，无需账号、网络或真实硬件。

[本版实录 · 61 秒](docs/Threshold.mp4)　·　[昼夜场景演示 · 62 秒](docs/DormPilot.mp4)　·　[软件需求说明书](docs/软件需求说明书.md)　·　[41 项测试输出](docs/evidence/audit-after.txt)　·　[实测截图](docs/screenshots)

<table>
  <tr>
    <td align="center"><img src="docs/screenshots/31-preview50.jpeg" alt="微调至 50 lx 预览风扇关闭和两项冲突" width="235"><br>微调光照</td>
    <td align="center"><img src="docs/screenshots/33-priority.jpeg" alt="自定联动 8 提至 P100" width="235"><br>调整优先级</td>
    <td align="center"><img src="docs/screenshots/41-restored-record.jpeg" alt="重启后查到风扇由关变开，静音请求被拦截" width="235"><br>重启后查阅</td>
  </tr>
</table>

## 只改变 1 lx，风扇会怎样？

先用「午后」把环境设为 32 ℃、32%、850 lx，手动将风扇、台灯、加湿器关闭，拉开窗帘。保留五条默认规则启用。实录沿用已有存档，演示前停用了上一轮创建的 #6，#7 已删除。全新安装时新规则编号为 #6，结论相同。

1. 在「规则」中[新建](docs/screenshots/27-new.jpeg)照度 ≤ 50 lx、开启风扇、优先级 75 的规则。[确认已保存](docs/screenshots/28-saved.jpeg)后回到模拟舱。可先尝试照度 < 0 lx，[编辑器会解释为什么无法保存](docs/screenshots/26-unreachable.jpeg)。
2. 拖动照度滑块，再用两侧加减按钮精调读数。对照下面三轮，每轮先看预览，再点「运行联动」。切换场景和改读数本身都不会执行规则。

| 设备时间 | 读数与优先级 | 运行结果 | 证据 |
| --- | --- | --- | --- |
| 04:19:56 | 51 lx、P75 | 两条低照度风扇规则都未命中。高温通风开启风扇，暗光照明开灯，干燥加湿开启加湿器。共 3 项变化、0 项冲突 | [预览](docs/screenshots/29-preview51.jpeg) · [执行](docs/screenshots/30-result51.jpeg) |
| 04:20:03 | 50 lx、P75 | 只点一次减号。静音规则的两个条件同时成立，P90 先关风扇。P75 和 P60 都想开风扇，出现 2 项冲突 | [预览](docs/screenshots/31-preview50.jpeg) · [执行](docs/screenshots/32-conflicts.jpeg) |
| 04:20:19 | 50 lx、P100 | [仅提高新规则的优先级](docs/screenshots/34-modified.jpeg)。风扇重新开启，P90 的反向请求计 1 项冲突，P60 同向请求记为重复 | [预览](docs/screenshots/35-preview.jpeg) · [执行](docs/screenshots/36-reversed.jpeg) · [其余明细](docs/screenshots/37-details.jpeg) |

3. 等「已保存」后强停并重启。[进程查询](docs/evidence/threshold-restore.txt)依次为 5685、空、9905。[停止前](docs/screenshots/38-before.jpeg)和[重启后](docs/screenshots/39-restored.jpeg)均为 32 ℃、32%、50 lx，四台设备全开。[规则页](docs/screenshots/40-restored-rule.jpeg)保留 P100 和 #6 停用设置。记录页可分别回看 [P100](docs/screenshots/41-restored-record.jpeg) 和 [P75](docs/screenshots/42-previous.jpeg)。

两段视频均为 HDC 采集的本地模拟器画面。新版视频按采样时间编码，跳过 14 个全黑的无效采样，图 32 取自该次采集的第 153 帧。图 39 为同一次重启后从历史页返回的截图。

## 从午后到夜晚

下述图 01～23 和第一段昼夜场景录屏来自 [ec90f8b](https://github.com/AnturyXD/DormPilot/tree/ec90f8b) 版本。当前版本增加了精调按钮、保存反馈和冲突编号。

1. 使用五条默认规则运行「午后自习」。[运行前](docs/screenshots/01-afternoon.jpeg)风扇、台灯、加湿器关闭，窗帘拉开。温度 32 ℃、湿度 32%、照度 850 lx。系统开风扇、开加湿器、关窗帘。此时有 [3 项变化](docs/screenshots/02-afternoon-result.jpeg)。
2. 切到「闷热夜晚」并运行。照度 20 lx、温度 29 ℃ 同时满足夜间静音的两个条件。P90 的静音先关风扇，P60 的高温通风被标成[冲突](docs/screenshots/04-conflict.jpeg)。台灯打开。加湿器没有匹配动作，保留上一轮的开启状态。
3. 在「规则」中新建「夜间通风」，选照度 ≤ 50 lx、开启风扇、优先级 75。可以添加第二个条件、切换开关或取消编辑。使用单条件配置保存，启用后再次运行。此时 P90 仍决定关闭，即使风扇已经关闭，另外两次开机请求仍记为[冲突](docs/screenshots/10-two-conflicts.jpeg)。
4. 将「夜间通风」改为 P100，保持环境不变，再运行。风扇开启，P90 的关机请求记为冲突，P60 的同向请求记为重复。在记录页切回[上一轮](docs/screenshots/19-previous.jpeg)，当时的 P75 保持不变。
5. 等待「已保存」后停止应用进程并重启。核对设备、环境、规则和历史。模拟器实测中，进程从 9879 变为 12542，中间没有存活进程。[重启前](docs/screenshots/15-before.jpeg)、[重启后](docs/screenshots/16-after.jpeg)、[恢复的规则](docs/screenshots/17-restored-rule.jpeg)和[恢复的明细](docs/screenshots/18-restored-record.jpeg)可与[进程日志](docs/evidence/restore.txt)交叉核对。

手动设置同样会保存。另一次实测将三项读数调为 20 ℃、26%、680 lx，分别见[自定义环境](docs/screenshots/20-custom.jpeg)和[重新启动](docs/screenshots/21-custom-restored.jpeg)。

## 运行工程

本次构建使用 Windows、DevEco Studio 5.0.13.230、HarmonyOS SDK 5.0.5（API 17）、Huawei_Phone 本地模拟器和 Hypium 1.0.21。应用包名为 `com.antury.dormpilot`。单人项目由 [AnturyXD](https://github.com/AnturyXD) 负责，使用 Codex 辅助编码与验证。

1. 克隆到不含中文、空格的普通短路径，例如 `D:\Dev\DormPilot`。本次开发环境中，Hvigor 会拒绝含中文的项目路径。打开含 `build-profile.json5` 的根目录。
2. 通过 DevEco Studio 的 SDK 管理器准备 API 17，等待项目同步并安装依赖。选择 API 17 手机模拟器，在 entry 下运行 EntryAbility。首次启动载入五条示例规则。
3. 使用命令行时先配置 DevEco 自带的 JBR、Node、OHPM、Hvigor、HDC 和 SDK 路径。以下为 Windows PowerShell 命令。若工具目录未在 PATH 中，请使用它们的完整路径。

```powershell
ohpm install
hvigorw --mode module -p product=default -p module=entry@default -p buildMode=debug assembleHap --no-daemon
hvigorw --mode module -p product=default -p module=entry@ohosTest -p buildMode=debug assembleHap --no-daemon
hdc list targets
```

下面以本次使用的本地模拟器为例。设备编号以实际列表为准。测试包和主包要一起安装。未签名调试包仅用于允许安装的开发模拟器，真机需在本地配置自己的签名。

```powershell
$target = '127.0.0.1:5555'
hdc -t $target install -r entry/build/default/outputs/default/entry-default-unsigned.hap entry/build/default/outputs/ohosTest/entry-ohosTest-unsigned.hap
hdc -t $target shell aa test -b com.antury.dormpilot -m entry_test -s unittest OpenHarmonyTestRunner -w 60000
hdc -t $target shell aa start -a EntryAbility -b com.antury.dormpilot
```

以 Hypium 的 `Tests run: 41, Failure: 0, Error: 0, Pass: 41, Ignore: 0` 为通过依据。仅看命令退出码会遗漏断言失败。D 组只创建并清理 `dp_test_*` 实验文件。核对重启时，等到模拟舱右上角显示「已保存」，再执行以下命令。两次启动之间的进程查询应为空。

```powershell
hdc -t $target shell pidof com.antury.dormpilot
hdc -t $target shell aa force-stop com.antury.dormpilot
hdc -t $target shell pidof com.antury.dormpilot
hdc -t $target shell aa start -a EntryAbility -b com.antury.dormpilot
hdc -t $target shell pidof com.antury.dormpilot
```

## 数据与执行顺序

```mermaid
flowchart TD
  A[模拟舱与设备开关] --> S[页面快照]
  B[规则编辑器] -->|校验后保存| S
  S -->|预览或运行| E[规则排序与判定]
  E -->|仅预览| A
  E -->|确认运行| R[新设备状态与本轮明细]
  R --> S
  R --> H[逐轮查阅]
  S -->|串行保存| J[分段编码与双槽存储]
  J --> P[(Preferences)]
  P -->|启动时校验并恢复| S
```

| 源码 | 负责的行为 |
| --- | --- |
| [Model.ets](entry/src/main/ets/domain/Model.ets) | 三个环境指标，四类设备，五条预置规则，允许 0～12 条规则及每条 1～2 个条件 |
| [Engine.ets](entry/src/main/ets/domain/Engine.ets) | 按优先级降序、编号升序执行。每台设备的第一个命中动作锁定该轮决定 |
| [Codec.ets](entry/src/main/ets/domain/Codec.ets) | 检查版本、编号、范围、设备与历史，拒绝非法快照 |
| [Journal.ets](entry/src/main/ets/data/Journal.ets) | 写队列与双槽分段保存。当前槽损坏时尝试上一槽，两份均不可用时提示处理 |
| [Index.ets](entry/src/main/ets/pages/Index.ets) 与 [RuleEditor.ets](entry/src/main/ets/pages/RuleEditor.ets) | 手动模拟、结果预览、规则编辑和按轮次回查。预览不写入历史 |

记录只保留最近 10 轮。「夜间」由低照度模拟，没有使用时钟或后台定时器。页面按创建编号倒序展示，执行顺序以记录页为准。每个存档槽最多 64 段，每段最多 1800 个 UTF-16 码元，这是应用设定的上限。双槽共享同一份本地首选项文件，无法抵御整份文件丢失或应用卸载。

读取端口暂时不可用时只提供重试。若当前槽内容损坏，可回退到有效备份。索引丢失且两槽都可读时无法判断新旧，应用会提示用户选择重读或确认重置。写入失败时会尝试撤回缓存中的目标槽段数和索引，页面显示重试入口。若写入和回滚持续同时失败，仍无法保证新修改已落盘。

## 测试与回归

| 设备端 Hypium 用例 | 数量 | 主要断言 |
| --- | ---: | --- |
| [E01～E18](entry/src/ohosTest/ets/test/Engine.test.ets) | 18 | 双条件、等值、同级优先、同名冲突、空规则、独立快照、无解区间与预览一致性 |
| [C01～C06](entry/src/ohosTest/ets/test/Codec.test.ets) | 6 | 往返恢复、截断 JSON、版本错误、重复编号、越界阈值 |
| [J01～J13](entry/src/ohosTest/ets/test/Journal.test.ets) | 13 | 用内存端口模拟临时读错、写入和落盘失败、损坏回退、索引丢失、超限及排队保存 |
| [D01～D04](entry/src/ohosTest/ets/test/DeviceStore.test.ets) | 4 | 在真实 Preferences 文件比较缓存和重新打开的值，验证十轮数据完整恢复 |

[首次运行](docs/evidence/baseline.txt)的 E10 检出规则浅拷贝。对返回值改名或修改嵌套阈值会影响输入。[修复](https://github.com/AnturyXD/DormPilot/commit/54bc4a2)后原组 [19 项全部通过](docs/evidence/fixed.txt)。加入首批存储用例后，[25 项通过](docs/evidence/final.txt)。

[第二次复核](docs/evidence/audit-before.txt)新增 J07～J13，32 项中 7 项失败。例如 J11 让最新槽的第一段临时读取失败，旧逻辑直接返回旧数据。用户再保存就可能覆盖有效进度。[修复存档处理](https://github.com/AnturyXD/DormPilot/commit/52809cf)并补充规则和设备实测后，[41 项全部通过](docs/evidence/audit-after.txt)。

### 同名实例读到新值，能证明写盘成功吗？

D01～D03 先将 20 写入文件，再写入 51。[模拟器日志](docs/evidence/preferences.txt)显示，三组同名读取均为 51。移除实例缓存重新打开后，仅 put 的一组读回 20，异步 flush 和同步 flushSync 两组均为 51。正式页面等待异步 flush 完成后再提示保存成功。D04 通过业务接口连续保存 10 轮、清除实例缓存并重新打开，完整快照与预期一致。进程重启另由实录和 PID 记录验证。

## 技术参考

[华为用户首选项接口说明](https://developer.huawei.com/consumer/cn/doc/HarmonyOS-references/js-apis-data-preferences/)和本地 API 17 SDK 的 `ets/api/@ohos.data.preferences.d.ts` 用于核对重载版本。get、put、flush 基础异步接口从 API 9 提供，本工程使用的 getPreferences(context, options) Promise 重载从 API 10 提供，实验中的 flushSync 从 API 14 提供。[HarmonyOS V5 持久化指南](https://developer.huawei.com/consumer/en/doc/harmonyos-guides-V5/data-persistence-by-preferences-V5/)用于核对写入顺序。[ArkTS 持久化指南](https://developer.huawei.com/consumer/cn/doc/harmonyOS-guides/data-persistence-by-preferences/)用于比较 XML 和 API 18 起的 GSKV。本次只在 API 17 上验证了默认 XML 模式。
