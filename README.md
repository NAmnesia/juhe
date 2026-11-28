# 聚合 (Juhe)

<p align="center">
  <img src="assets/branding/juhe_icon_master.png" width="120" alt="聚合 App Icon" />
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Android-7.0+-3DDC84?logo=android&logoColor=white" alt="Android" />
  <img src="https://img.shields.io/badge/Flutter-3.38+-02569B?logo=flutter&logoColor=white" alt="Flutter" />
  <img src="https://img.shields.io/badge/Release-v1.0.0%2B31-C83025" alt="Version" />
  <img src="https://img.shields.io/badge/License-GPLv3-blue" alt="License" />
</p>

**纯本地运行、零服务端、免 Root 的全渠道快递与取件码整合 Android 客户端。**

基于开源项目 [Granter-z/parcly](https://github.com/Granter-z/parcly)（GPLv3）二次开发，覆盖 **淘宝 / 天猫（含菜鸟驿站）、京东、拼多多（含多多驿站）、顺丰速运、丰巢快递柜及全渠道散件** 的物流追踪、取件码汇总与动态身份码一键出示。

所有账号凭证（Android Keystore AES-GCM 硬件加密）与包裹数据仅保存在手机本地，不上传任何第三方服务器。

---

## 下载安装（Android）

直接下载最新版 Release APK 安装（Android 7.0+ / API 24+，通用架构包 `arm64-v8a` / `armeabi-v7a` / `x86_64`）：

- **[聚合-v1.0.0-android-release.apk](releases/%E8%81%9A%E5%90%88-v1.0.0-android-release.apk)**（约 55.8 MB）

安装前需在系统设置中允许「安装未知来源应用」。

---

## 核心功能

### 1. 多平台电商物流聚合
- **淘宝 / 天猫 & 菜鸟驿站**：直连官方订单与菜鸟多驿站待取列表，自动同步货架取件码与完整官方时间轴，WorkManager 进程外后台保活。
- **京东物流**：支持在途及近期已完成实物订单同步（自动过滤外卖/秒送/虚拟充值单），支持在详情抽屉一键「补拉完整路线」。
- **拼多多零互踢策略**：由于拼多多服务端实行单端互斥登录，本应用移除内置商城，首页与身份码入口默认直跳官方拼多多 App，配合本地通知栏/短信监听实现零互踢汇总。

### 2. 一键出示动态身份码
- 首页与独立「身份码」栏目提供 **淘宝身份码、菜鸟身份码、拼多多（多多驿站）身份码** 快捷入口。
- 支持**分平台独立打开策略**（淘宝/菜鸟默认内置 WebView 免登直开并自动回写会话；拼多多默认直跳官方 App 避免抢号），并支持在 App 内热更新编辑 H5 链接与 Deep Link。

### 3. 独立「单号查件」栏目
- 与电商自动同步列表隔离的独立本地存储，支持粘贴单号、备注命名、承运商自动识别（修正 15 位 `77` 开头申通号段）与**手动指定/一键切换快递公司**。
- **多源查询引擎**：已同步数据复用 → 在线权威号段识别 → 菜鸟官方接口 → 百度实时轨迹 API → 本地短信/通知库按尾号自动回填取件码。
- **全承运商内置网页查件兜底**：京东官查、顺丰官查及全快递公司内置 H5 查件页，遇到需要校验收件人手机后四位的加密单号也能直接查询。
- 按驿站归属自动/手工绑定对应身份码，在查件卡片上一键出示。

### 4. 免 Root 本地短信与系统通知栏取件码识别
- 按需授权系统短信权限或通知使用权（`NotificationListenerService`），全程本地正则解析，不联网、不上传正文，摘要自动脱敏 11 位手机号。
- 覆盖顺丰签收码、丰巢智能柜、菜鸟驿站、多多驿站、兔喜/妈妈驿站、近邻宝、速递易等，并支持用户**自定义正则表达式**适配地方小驿站。
- 捕获到的取件码自动与电商包裹和单号查件卡片智能去重融合；独立散件自动置顶到首页待取件区。

### 5. 档案式构成主义视觉体系
- 暖纸浅色 / 炭灰深色双主题、档案索引标头、构成主义朱红警示色与悬浮液态玻璃胶囊导航。
- 定制构成主义风格 Android 自适应图标（含 Android 13+ Monochrome 主题图标）。

---

## 本地构建（开发者）

环境要求：Flutter `>=3.38.0`、Dart `^3.6.0`、JDK 17、Android SDK（`minSdk 24`）。

```bash
git clone https://github.com/NAmnesia/juhe.git
cd juhe
flutter pub get
flutter analyze
flutter test
flutter build apk --release
```

---

## 开源致谢与许可证

- 本项目基于 [Granter-z/parcly](https://github.com/Granter-z/parcly) 进行二次开发，完整保留并遵循 **[GNU General Public License v3.0 (GPLv3)](LICENSE)** 协议开源。
- 身份码路由与本地取件码解析思路亦参考了 `QuickJump`、`pinduoduo-quick`、`shareven/parcel`、`PickCode` 等开源社区实践。
