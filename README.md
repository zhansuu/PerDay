<div align="center">

<img src="web/icons/Icon-192.png" alt="PerDay Logo" width="88" height="88" />

# PerDay

**极简、开源、本地优先的个人数字资产与每日成本管理台**

使用 **Dart + Flutter** 构建，支持桌面端与移动端。数据保存在本机 SQLite，填入你自己的 WebDAV 即可多端端到端加密同步。

[![Flutter](https://img.shields.io/badge/Flutter-%3E%3D3.44.0-02569B?logo=flutter&logoColor=white)](https://flutter.dev)
[![Dart](https://img.shields.io/badge/Dart-%3E%3D3.12.0-0175C2?logo=dart&logoColor=white)](https://dart.dev)
[![License: MIT](https://img.shields.io/badge/License-MIT-10A37F.svg)](LICENSE)
[![Platforms](https://img.shields.io/badge/Platforms-Windows%20%7C%20Android%20%7C%20macOS%20%7C%20iOS%20%7C%20Linux%20%7C%20Web-0F766E)](#快速开始)
[![Community: LINUX DO](https://img.shields.io/badge/Community-LINUX%20DO-1C1C1E)](https://linux.do/)

[问题反馈](https://github.com/zhansuu/PerDay/issues) · [安全说明](SECURITY.md) · [参与贡献](CONTRIBUTING.md) · [LINUX DO](https://linux.do/)

</div>

---

## 为什么做 PerDay？

日常订阅、手机套餐、服务器 VPS、域名、网盘会员、水电燃气……这些长期支出的价格散落在月付、季付、年付之间，很难一眼看清**每天到底要花多少钱**、**某项服务已经用了多久**。

**PerDay** 放弃了繁琐的逐笔对账与服务器账号绑定，只保留你真正关心的核心信息：

- **一眼看清每日与每月成本**：顶部直接汇总所有「使用中」资产的**每日总成本**与**每月平均成本**，支持多币种（CNY、USD、EUR、JPY、HKD、GBP、SGD）。
- **极简服务录入**：新增资产只需填写**服务名称**、**开通日期**、**付费周期**（月付 / 三月付 / 年付 / 一次性）、**购买价格**与**续费价格**（完美区分首年优惠价与次年续费价）。
- **自动推算周期时间线**：无需手工点击「已付款」，点击任意资产即可查看已使用天数、累计支出、下次续费日期以及自动推算的周期消费时间线。
- **随时暂停 / 恢复服务**：列表行与详情页均支持一键暂停服务；已暂停的服务自动停止计入每日与每月平均成本，并冻结使用天数与周期推算。
- **内置 45+ 常用厂家与生活图标**：
  - **AI**：ChatGPT、Gemini、Claude、DeepSeek、Copilot / GitHub、Cursor、Midjourney 等
  - **通信**：中国联通、中国移动、中国电信、中国广电、宽带、手机套餐
  - **影音 / 网盘**：爱奇艺、腾讯视频、哔哩哔哩、Netflix、YouTube、Spotify、百度网盘、阿里云盘、iCloud、OneDrive、QQ / SVIP 等
  - **云与生活通用**：VPS / 云服务器、域名、Cloudflare、NAS、水费、电费、燃气、房租 / 物业、房贷、车贷、保险、健身、电商会员等
  - 输入服务名称自动匹配，也支持手动搜索和更换。

---

## 零知识端到端加密 WebDAV 同步

PerDay 不提供也不需要任何中心化账号或托管服务器，你只需填写自己的 WebDAV（如坚果云、Nextcloud、Alist、NAS WebDAV 等）即可跨设备同步：

- **客户端端到端加密**：所有业务记录在离开设备前均使用 **PBKDF2-HMAC-SHA256（210,000 次迭代）+ AES-256-GCM** 加密。同步口令仅保留在本地系统安全存储（`flutter_secure_storage`），不上传至任何服务器。
- **不可变增量批次 + 版本向量**：同步时只交换加密后的不可变批次文件（`AssetDesk/vault.json` 与 `AssetDesk/changes/batch-*.json`），不上传整库 SQLite 文件；利用版本向量（Vector Clock）自动合并无冲突更新，并发冲突时保留本机与远端双版本供用户手动选择。
- **服务端要求**：WebDAV 服务端需支持基础目录操作（`PROPFIND`、`MKCOL`、`GET`、`PUT`、`DELETE`）。支持条件创建请求头 `If-None-Match: *` 的服务（如 Nextcloud）将启用原子初始化；不支持的服务（如坚果云、Alist 等）会自动启用兼容模式（建议先在单台设备完成首次同步初始化后再连接其他设备）。
- **同步方向可选**：支持**双向同步**（合并双端变更）、**保存到云端**（仅上传本机更改）与**从云端读取**（仅拉取云端数据到本地）。
- **数据可移植**：支持完整 **JSON 备份**导出/恢复（不包含 WebDAV 凭据）与 **CSV 表格**导入/导出（带电子表格公式注入防护）。

---

## 快速开始

### 1. 克隆仓库

```sh
git clone https://github.com/zhansuu/PerDay.git
cd PerDay
```

### 2. 环境要求

- **Flutter SDK**：`>= 3.44.0`（Dart `>= 3.12.0`）
- **Windows**：开启系统「开发者模式」（`ms-settings:developers`）并安装 Visual Studio 桌面 C++ 工具链及 **C++ ATL** 组件
- **Android**：JDK 17 与 Android SDK（`compileSdk 37` + Core Library Desugaring）
- **Web**：需先运行一次 `dart run sqflite_common_ffi_web:setup`

### 3. 安装依赖、测试与打包

```sh
flutter pub get

# 代码格式、静态分析与全部测试
dart format lib test
dart analyze
flutter test

# 构建各平台产物
flutter build windows --release
flutter build apk --release
flutter build web
```

---

## 目录结构

```text
lib/
├── app_controller.dart        # 应用状态、资产 CRUD、暂停/恢复、导入导出与自动同步
├── app_info.dart              # 应用名称、版本、GitHub 地址与技术栈元数据
├── main.dart                  # 入口、Material 3 主题与中文本地化
├── data/                      # 本地 SQLite 存储、版本向量合并与冲突管理
├── domain/                    # 统一资产模型与自动周期成本推算引擎
├── platform/                  # 操作系统安全存储、文件选择/保存、本地通知提醒计划
├── sync/                      # AES-256-GCM / PBKDF2 加密、WebDAV 客户端与同步引擎
└── ui/                        # 极简双栏界面（我的资产、设置）、离线图标库与详情时间线
test/                          # 领域模型、周期计算、SQLite、加密同步、提醒与 Widget 测试
```

---

## 安全与开源协议

- 若发现安全漏洞或同步加密问题，请勿在公开 Issue 中粘贴凭据、备份文件或同步口令，请参阅 [SECURITY.md](SECURITY.md)。
- 欢迎通过 Issue 与 Pull Request 参与贡献，开发约定详见 [CONTRIBUTING.md](CONTRIBUTING.md)。
- 本项目基于 [MIT License](LICENSE) 开源。

---

## 社区 / Community

欢迎前往 [LINUX DO](https://linux.do/) 社区交流讨论、反馈建议与分享使用体验。

---

## Star History

<a href="https://www.star-history.com/?repos=zhansuu%2FPerDay&type=date">
 <picture>
   <source media="(prefers-color-scheme: dark)" srcset="https://api.star-history.com/svg?repos=zhansuu/PerDay&type=date&theme=dark" />
   <source media="(prefers-color-scheme: light)" srcset="https://api.star-history.com/svg?repos=zhansuu/PerDay&type=date" />
   <img alt="Star History Chart" src="https://api.star-history.com/svg?repos=zhansuu/PerDay&type=date" />
 </picture>
</a>
