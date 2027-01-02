<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="../res/logo-header-dark.svg">
    <img src="../res/logo-header.svg" alt="Remlay" width="360">
  </picture><br>
  [<a href="../README.md">English</a>]
</p>

Remlay 是一款对接自建服务器的远程桌面客户端，支持 Windows、macOS、Linux、Android
和 iOS。它基于 [RustDesk](https://github.com/rustdesk/rustdesk) 开发，协议保持兼容；
配套的服务端（带用户账号、设备管理、Web 控制台和网页端）见
[remlay-server](https://github.com/Remlay/remlay-server)。

> [!Caution]
> Remlay 是远程控制工具。未经设备所有者同意而接入设备属于违法行为，也违背本项目的初衷。

## 界面预览

<table>
  <tr>
    <th align="center">桌面端</th>
    <th align="center">移动端</th>
  </tr>
  <tr>
    <td align="center" width="74%">
      <img src="images/desktop.png" alt="Remlay 桌面端" width="100%">
    </td>
    <td align="center" width="26%">
      <img src="images/mobile.jpg" alt="Remlay 移动端" width="100%">
    </td>
  </tr>
</table>

## 与 RustDesk 的区别

- 系统可见之处均为 Remlay（可执行文件、安装包、服务、包标识与 D-Bus 名称、`remlay://`
  协议），可以和 RustDesk 装在同一台机器上，互不共用配置。
- 不内置公共服务器。服务器由你自己填写，或在编译时写入（见下文）。
- 自定义客户端配置（`custom.txt`）和签名的服务器配置串使用独立的签名密钥。
- 不再向 RustDesk 的发布源检查更新。
- 默认启用 WebRTC：优先尝试直连，连不通再走中继。需要配合 Remlay 服务端（由它转发
  信令）。STUN/TURN 服务器由服务端下发；服务端未配置时，使用客户端内置的公共 STUN。

主界面保留 “Powered by RustDesk” 字样，“关于”页同时注明两个项目。

## 构建

构建方式与上游一致，参见 [RustDesk 构建文档](https://rustdesk.com/docs/zh-cn/dev/build/)。
包名和可执行文件名为 `remlay`。

```sh
git clone --recurse-submodules https://github.com/Remlay/remlay
cd remlay
python3 build.py --flutter
```

若要让安装包自带服务器地址，编译时设置：

| 变量 | 含义 |
| --- | --- |
| `RENDEZVOUS_SERVER` | ID 服务器，`host` 或 `host:port` |
| `RS_PUB_KEY` | 服务器公钥（`id_ed25519.pub` 的内容） |
| `API_SERVER` | API 与 Web 控制台地址，如 `https://remote.example.com`；留空则按 `http://<host>:21114` 推导 |

不设置时客户端没有默认服务器，需要在「设置 → 网络」里填写、导入配置串，或用
`custom.txt` 预置。

## 跟进上游

`upstream` 指向 RustDesk 仓库。合并上游后重新套用品牌：

```sh
python3 res/rebrand/rebrand.py            # 预览
python3 res/rebrand/rebrand.py --apply
python3 res/rebrand/gen_icons.py          # 仅在更换 logo 后需要
```

脚本只改用户和操作系统能看到的名称，内部标识符、第三方驱动名、翻译键和上游链接保持
不动，规则写在脚本开头。logo 母版在 `res/rebrand/logo/`。

## 隐私

客户端只与你配置的 ID、中继、API 服务器以及你所连接的设备通信；为了获知自身的公网
地址以便直连，它还会查询 STUN 服务器：优先使用服务端下发的，否则使用内置的公共
STUN（小米、哔哩哔哩、芒果 TV、Google、Cloudflare）。它不会联系 Remlay 或 RustDesk
项目方。服务器的运营者能看到哪些设备 ID 在线；启用 API 服务器时，还能看到
设备上报的连接记录。会话内容在两台设备之间端到端加密。

## 许可

与 RustDesk 相同，采用 AGPL-3.0，见 [LICENCE](../LICENCE)。Remlay 是社区分支，与
RustDesk 项目无隶属关系，也未获其背书。
