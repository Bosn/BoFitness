# BoFit

[English](README.md) · **简体中文**

BoFit 是一款离线使用的 iPhone 力量训练记录工具。它能记住上次的重量和次数，也能分别统计准备、发力和组间休息的时间。无需注册账号，训练记录保存在手机上，当前动作可同步到配对的 Apple Watch。

## 用 BoFit 记录一次训练

<p>
  <a href="docs/screenshots/train.png"><img src="docs/screenshots/train.png" width="200" alt="训练首页建议练腿，并显示上一次练腿的日期"></a>
  <a href="docs/screenshots/rest.png"><img src="docs/screenshots/rest.png" width="200" alt="组间休息计时器与刚完成一组的重量、次数"></a>
  <a href="docs/screenshots/insights.png"><img src="docs/screenshots/insights.png" width="200" alt="分析页显示训练总量、训练日和器械腿弯举的重量变化"></a>
  <a href="docs/screenshots/history.png"><img src="docs/screenshots/history.png" width="200" alt="历史页按月份排列训练，显示练过的肌群和每次训练的结果"></a>
</p>

截图来自 iPhone 模拟器，使用虚构的训练记录。点按图片可查看大图。

- **选今天练的部位。** BoFit 会从近期的肌群组合中推荐休息时间最长的一组，并标出上次训练日期。你也可以自己选择部位，在开始前记下今天的状态。
- **逐组记录重量和次数。** 选好练过的动作后，BoFit 会填入上次训练第一组的重量和次数。训练时可以同时参考上次最好成绩和历史最佳。前两组可分别标为热身。点按**完成本组**后，这组进度立即变绿并开始休息。正式组刷新重量纪录时会播放短暂的烟花。记错了可以更正，原来的计时会保留。锁屏也能查看已经休息了多久。
- **回看进步发生在哪一组。** 在「历史」里可以看到每一组的记录、训练笔记和刷新的个人最佳成绩。「分析」按 7 天、30 天或 90 天展示训练频率、准备与发力及休息各用了多久，还能查看同一动作在历次训练中的最大重量变化。
- **带走自己的训练记录。** 可以将一次训练复制为 JSON，也可以导出全部记录、仅导出新增训练，或按日期范围导出。全量导出包含最新笔记及更正过的数据，也可通过导入备份恢复训练记录。

## 从源码安装

在装有 Xcode 27.1 或更高版本的 Mac 上，克隆项目并打开 Xcode 工程。

```sh
git clone https://github.com/Bosn/BoFitness.git BoFit
cd BoFit
open BoFit.xcodeproj
```

**用模拟器体验**

1. 在 Xcode 工具栏中选择 **BoFit** 方案，将运行目标设为 iPhone 模拟器。界面适配了 iPhone 16 Pro Max 及后续 Pro Max 机型，以及 iPhone Duo 的外屏和展开后的内屏。
2. 按 **⌘R** 构建并启动应用，在「训练」页选择肌群，点按「开始训练」即可体验。

**安装到自己的 iPhone**

1. 打开 **Xcode → Settings → Apple Accounts**，添加自己的 Apple 账户。在左侧项目导航中点选蓝色的 **BoFit** 工程，分别为 **BoFit**、**BoFitActivity** 和 **BoFitWatch** 三个目标打开 **Signing & Capabilities**，勾选 **Automatically manage signing** 并选中同一个开发团队。
2. 将 iPhone 连接到 Mac 并解锁，按提示信任这台电脑，在 Xcode 中选择这台 iPhone 作为运行目标。如果系统提示开启开发者模式，在手机「设置 → 隐私与安全性 → 开发者模式」中启用，重启并解锁后确认。
3. 在 Xcode 中按 **⌘R** 安装并启动 BoFit。签名标识符、个人团队签名续期和保留数据更新的方法见[真机安装指南](docs/INSTALL_ON_IPHONE.md)。

**使用 Apple Watch**

在 iPhone 上开始训练、选择动作后，打开配对手表上的 BoFit。点「完成本组」开始组间休息，再点「开始下一组」继续。点重量或次数后，转动数码表冠调整，重量每格 0.5 kg，再点「完成」保存。向下滚动可结束训练或关闭新纪录语音播报。手表暂时断连时会保留当前动作和待同步的操作，重连后如有冲突则以手机记录为准。

要记录心率和活动热量，请先结束苹果「体能训练」里的训练，再在手表上的 BoFit 点「开始记录」，允许访问「健康」。组间休息和切换动作时会持续记录，结束后会将力量训练存入「健康」。手机断连时请在手表上结束训练。点「跳过」仍可操作训练组。计时始终显示秒数，垂腕时的刷新频率取决于常亮设置和 watchOS。

界面支持简体中文、英语、日语和韩语，可在「设置」中选择语言、外观和重量单位。换器械时也可以在重量输入框上方切换千克（kg）和磅（lb）。导出的数据统一使用千克。

首次打开 BoFit 后，长按主屏幕，选择「编辑 → 添加小组件」，搜索 **BoFit** 并添加小号或中号的「每周训练」组件。它会显示从周一开始的训练次数、总时长和训练日，点按即可在「分析」中查看当周详情。

## 开发与验证

在装有 Xcode 和 iPhone 模拟器的 Mac 上运行以下命令。

```sh
swift test
python3 scripts/check_localizations.py
python3 scripts/changelog.py --check
./scripts/ci/build.sh .build/build.log
./scripts/ci/ui-tests.sh .build/shots
```

在 Xcode 中选择 **BoFitWatch** 方案和手表模拟器，按 **⌘U** 可测试表冠、完成本组、开始下一组和结束训练。

界面测试会用虚构数据生成截图，输出到 `.build/shots/tour/`。可设置 `BOFIT_SIMULATOR_UDID` 指定测试模拟器。模拟器启用简体拼音软键盘后，设置 `BOFIT_TEST_PINYIN=1` 即可测试实际按键和选词。修改翻译后，运行 `python3 scripts/check_localizations.py --write` 重新生成字符串目录。

提交拉取请求，或推送至 `main`、`work/<topic>`、`release/<version>` 分支时，都会触发持续集成检查。每次运行的截图保留七天。[产品规格](docs/PRODUCT_SPEC.md) · [规格归档](docs/specs/README.md) · [贡献指南](AGENTS.md) · [更新日志](CHANGELOG.md)

## 许可证

[Apache License 2.0](LICENSE)
