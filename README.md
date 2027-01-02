<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="res/logo-header-dark.svg">
    <img src="res/logo-header.svg" alt="Remlay" width="360">
  </picture><br>
  [<a href="docs/README-ZH.md">中文</a>]
</p>

Remlay is a remote desktop client for Windows, macOS, Linux, Android and iOS that
you run against your own server. It is based on
[RustDesk](https://github.com/rustdesk/rustdesk) and stays compatible with its
protocol; the matching server, with user accounts, device management, a web
console and a browser client, is [remlay-server](https://github.com/Remlay/remlay-server).

> [!Caution]
> Remlay is a remote control tool. Using it to reach devices without their
> owner's consent is illegal and against the purpose of this project.

## Screenshots

<table>
  <tr>
    <th align="center">Desktop</th>
    <th align="center">Mobile</th>
  </tr>
  <tr>
    <td align="center" width="74%">
      <img src="docs/images/desktop.png" alt="Remlay Desktop" width="100%">
    </td>
    <td align="center" width="26%">
      <img src="docs/images/mobile.jpg" alt="Remlay Mobile" width="100%">
    </td>
  </tr>
</table>

## What is different from RustDesk

- The app is named Remlay everywhere the system sees it (executable, packages,
  services, bundle and D-Bus identifiers, the `remlay://` scheme), so it installs
  beside RustDesk without sharing its settings.
- No built-in public server. The server is whatever you configure, or the one
  baked in at build time (see below).
- Its own signing keys for custom client configuration (`custom.txt`) and for
  signed server configuration strings.
- Update checks against RustDesk's release feed are off.
- WebRTC is on by default: a direct connection is tried first and the relay is
  the fallback. It needs the Remlay server, which forwards the signaling. The
  server hands out its STUN/TURN servers; without any, the client uses a
  built-in list of public STUN servers.

The home screen keeps the "Powered by RustDesk" line, and the About page credits
both projects.

## Build

Building works the same way as upstream; follow the
[RustDesk build guide](https://rustdesk.com/docs/en/dev/build/). The package and
executable are called `remlay`.

```sh
git clone --recurse-submodules https://github.com/Remlay/remlay
cd remlay
python3 build.py --flutter
```

To ship builds that already know your server, set these when compiling:

| Variable | Meaning |
| --- | --- |
| `RENDEZVOUS_SERVER` | ID server, `host` or `host:port` |
| `RS_PUB_KEY` | the server's public key (content of `id_ed25519.pub`) |
| `API_SERVER` | API and web console URL, for example `https://remote.example.com`; empty derives `http://<host>:21114` |

A build without them has no default server until one is entered under
Settings → Network, imported as a config string, or preset through `custom.txt`.

## Keeping up with RustDesk

`upstream` is RustDesk's repository. After merging it, re-apply the branding:

```sh
python3 res/rebrand/rebrand.py            # preview
python3 res/rebrand/rebrand.py --apply
python3 res/rebrand/gen_icons.py          # only when the logo changed
```

The script renames what users and the operating system see and leaves internal
identifiers, third-party driver names, translation keys and upstream links
alone; its header lists the rules. The logo lives in `res/rebrand/logo/`.

## Privacy

The client talks to the ID, relay and API servers it is configured with, and to
the devices you connect to. To find its own public address for direct
connections it also queries STUN servers: the ones your server hands out, or
else the built-in public ones (Xiaomi, Bilibili, HiTV, Google, Cloudflare). It
does not contact the Remlay or RustDesk projects.
Whoever operates the server you use can see which device IDs are online and,
when the API server is enabled, the connection log your devices report to it.
Session content is end-to-end encrypted between the two devices.

## License

AGPL-3.0, like RustDesk. See [LICENCE](LICENCE). Remlay is a community fork and
is not affiliated with or endorsed by the RustDesk project.
