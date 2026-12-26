# DormPilot · 宿舍智控台

夜里 29 ℃，高温通风想开风扇，夜间静音却要求关机。哪条规则会生效？DormPilot 可以在手机上改动条件、预演结果，再按执行顺序查看每台设备为什么改变或保持原状。所有环境和设备都在本地模拟，无需账号、网络或真实硬件。

[查看约 62 秒的模拟器录屏](docs/DormPilot.mp4)　·　[软件需求说明书](docs/软件需求说明书.md)　·　[25 项测试输出](docs/evidence/final.txt)　·　[全部实测截图](docs/screenshots)

<table>
  <tr>
    <td align="center"><img src="docs/screenshots/01-afternoon.jpeg" alt="午后自习场景和三项环境读数" width="235"><br>设置环境</td>
    <td align="center"><img src="docs/screenshots/11-priority.jpeg" alt="编辑夜间通风，优先级调至 100" width="235"><br>修改优先级</td>
    <td align="center"><img src="docs/screenshots/14-reversed.jpeg" alt="夜间通风执行，静音请求被拦截" width="235"><br>核对冲突</td>
  </tr>
</table>

## 复现一次冲突

1. 从初始状态运行「午后自习」。温度 32 ℃、湿度 32%、照度 850 lx。系统开风扇、开加湿器、关窗帘。此时有 [3 项变化](docs/screenshots/02-afternoon-result.jpeg)。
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

核对重启时，等到右上角显示「已保存」，再执行以下命令。两次启动之间的进程查询应为空。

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

该版本只保留最近 10 轮。场景按钮只改读数，规则在按下「运行联动」时执行。所谓「夜间」由低照度模拟，没有使用时钟或后台定时器。双槽共享同一份本地首选项文件，不能抵御整份文件丢失或应用卸载。

## 测试与回归

| 设备端 Hypium 用例 | 数量 | 主要断言 |
| --- | ---: | --- |
| [E01～E13](entry/src/ohosTest/ets/test/Engine.test.ets) | 13 | 双条件、等值、同级优先、冲突与重复、空规则、独立快照与记录上限 |
| [C01～C06](entry/src/ohosTest/ets/test/Codec.test.ets) | 6 | 往返恢复、截断 JSON、版本错误、重复编号、越界阈值 |
| [J01～J06](entry/src/ohosTest/ets/test/Journal.test.ets) | 6 | 通过内存存储接口模拟读写失败、损坏回退、排队保存、分段重组 |

[首次运行](docs/evidence/baseline.txt)的 E10 检出规则浅拷贝。对返回值改名或修改嵌套阈值会影响输入。[修复](https://github.com/AnturyXD/DormPilot/commit/54bc4a2)后原组 [19 项全部通过](docs/evidence/fixed.txt)。加入存储组后，[最终 25 项全部通过](docs/evidence/final.txt)。模拟器实际强停和复读另行验证了真实 Preferences 的落盘路径。

## 技术参考

[华为用户首选项接口说明](https://developer.huawei.com/consumer/cn/doc/HarmonyOS-references/js-apis-data-preferences/)用于检查 API 版本和实例缓存限制。[HarmonyOS V5 持久化指南](https://developer.huawei.com/consumer/en/doc/harmonyos-guides-V5/data-persistence-by-preferences-V5/)用于核对写入与 flush 顺序。分段大小同时参考本地 API 17 SDK 的 `ets/api/@ohos.data.preferences.d.ts`。
