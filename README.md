# LGTV_WebOS

FHEM module (`82_LGTV_WebOS.pm`) for controlling LG Smart TVs running **webOS** over the local network using the LG **SSAP** (Simple Service Access Protocol) WebSocket API.

## Quick Start

```text
define TV LGTV_WebOS 192.168.0.10
```

On first connection, the TV displays a pairing prompt that must be confirmed with the LG remote control. Once paired, the `lgKey` reading is stored automatically for future reconnects.

### Prerequisites

* FHEM `>= 5.00918799` (`FHEM::Meta`)
* Perl `>= 5.016`
* Required Perl modules: `JSON` (or `JSON::MaybeXS` / `Cpanel::JSON::XS` / `JSON::XS` / `JSON::PP`), `IO::Socket::SSL`, `Try::Tiny`, `Date::Parse`, `MIME::Base64`, `Digest::SHA`, `Encode`

---

## Features

* **Real-time event subscriptions** — subscribes natively to WebOS state streams (volume/mute, foreground app, current channel, power state, and current EPG program) for instant updates and automatic re-subscription after QuickStart+ wake-up.
* **Secure & legacy WebSocket transport** — supports encrypted `wss://` (port `3001`) with automatic fallback to `ws://` (port `3000`), handshake timeout watchdog, and optional exponential reconnect backoff.
* **Power, picture & display management** — turn TV on (Wake-on-LAN, custom FHEM/Perl `wakeupCmd`, or SSAP), turn TV off (with `system/power/turnOff` fallback), switch `pictureMode` and `energySaving`, and toggle only the display panel (`screen on|off`) while audio keeps playing.
* **Audio control** — volume slider (`0-100`), step up/down, proper boolean mute/unmute, and audio output routing (`tv_speaker`, `external_arc`, `external_optical`, `bt_soundbar`, etc.).
* **Live TV, EPG & inputs** — channel up/down, switch channel by number or cached channel name, optional recurring EPG (`channelGuide`), and external HDMI/AV input detection & switching.
* **Application & browser control** — launch built-in, dynamically discovered, or raw WebOS app IDs, close apps, and open URLs directly in the TV web browser.
* **Virtual remote control & keyboard (IME)** — emulate LG Magic Remote buttons via the dedicated WebOS pointer input socket, plus text insertion, Enter key, and character deletion for on-screen input fields.
* **Notifications** — display transient toast messages (`screenMsg`) or persistent alert dialogs with confirmation buttons (`screenAlert`).
* **Device & system introspection** — automatic discovery of TV model, webOS product name, firmware version, MAC/device ID, country, power state, sound output, installed apps, inputs, services, and channels.
* **Raw SSAP escape hatch** — send arbitrary `ssap://` requests with custom JSON payloads (`rawCommand`) for advanced automations.

---

## Setters

Syntax: `set <name> <command> [<parameter>]`

### Connection & Power

| Command | Arguments | Description |
| :--- | :--- | :--- |
| `connect` | — | Opens the WebSocket connection to the TV (triggers pairing if needed; no-op if already connected). |
| `disconnect` | — | Cleanly closes the main and pointer WebSocket connections. |
| `reconnect` | — | Cleanly closes any active connection, resets reconnect backoff, and opens a fresh WebSocket connection. |
| `pairing` | — | Sends a pairing request to the TV (resets fallback state and re-registers). |
| `statusRequest` | — | Immediately triggers a full refresh on an active connection (status, system/software info, sound output, launch points, and EPG on Live TV), or connects immediately if disconnected and not disabled. |
| `on` | — | Powers on the TV via `wakeOnLanMAC`, `wakeupCmd`, or `ssap://system/turnOn` (resets backoff and schedules a quick reconnect after WoL/`wakeupCmd`). |
| `off` | — | Powers off the TV (`ssap://system/turnOff`). |
| `screen` | `on` \| `off` | Turns only the display panel on or off while keeping the TV and audio active. |
| `pictureMode` | `<mode>` | Switches the TV picture mode (`vivid`, `standard`, `eco`, `cinema`, `sports`, `game`, `expert1`, `expert2`, `filmMaker`, `aps`). |
| `energySaving` | `<mode>` | Controls energy-saving level (`off`, `min`, `med`, `max`, `auto`, `screen_off`, `screen_on`). |
| `showHome` | — | Opens the WebOS Home launcher bar. |
| `showSettings` | — | Opens the TV system settings menu. |

### Audio & Sound Output

| Command | Arguments | Description |
| :--- | :--- | :--- |
| `volume` | `0-100` (slider) | Sets the exact volume level. |
| `volumeUp` | — | Increases volume by 1. |
| `volumeDown` | — | Decreases volume by 1. |
| `mute` | `on` \| `off` | Mutes or unmutes TV audio using JSON boolean values. |
| `soundOutput` | `<output>` | Switches audio output (`tv_speaker`, `external_arc`, `external_optical`, `external_speaker`, `lineout`, `headphone`, `bt_soundbar`, `tv_external_speaker`, `tv_speaker_headphone`, `wisa_speaker`, or custom value). |

### Channels, Inputs & Display

| Command | Arguments | Description |
| :--- | :--- | :--- |
| `channelUp` | — | Switches to the next TV channel. |
| `channelDown` | — | Switches to the previous TV channel. |
| `channel` | `<number\|name>` | Switches to a channel by number (preferring cached `channelId` when available) or by fuzzy station name. |
| `station` | `<stationName>` | Switches to a cached TV station by name (case- and whitespace-insensitive). |
| `input` | `<inputLabel\|inputId>` | Switches to a discovered external input (e.g. `HDMI_1`, `HDMI_2`), `LiveTV`, or a raw WebOS `inputId`. |
| `3D` | `on` \| `off` | Turns 3D playback mode on or off (on TVs supporting 3D). |
| `clearInputList` | — | Clears the cached list of external inputs. |

### Applications & Browser

| Command | Arguments | Description |
| :--- | :--- | :--- |
| `launchApp` | `<appName\|appId>` | Launches a built-in app, dynamically discovered app, or raw WebOS app ID (case-insensitive with aliases like `livetv`, `youtube`, `amazon`, `netflix`, `browser`; e.g. `TV`, `Netflix`, `YouTube`, `Disney+`, `JellyFin`, `org.example.app`). |
| `closeApp` | `[<appName\|appId>]` | Closes the specified application, or the currently active foreground app if omitted. |
| `openURL` | `<http(s)://url>` | Opens the specified URL in the TV's built-in web browser. |
| `clearAppList` | — | Clears the cached list of dynamically discovered applications. |

### Media Playback, Remote Control & Keyboard (IME)

| Command | Arguments | Description |
| :--- | :--- | :--- |
| `play` | — | Media playback play command. |
| `pause` | — | Media playback pause command. |
| `stop` | — | Media playback stop command. |
| `rewind` | — | Media playback rewind command. |
| `fastForward` | — | Media playback fast-forward command. |
| `skipForward` | — | Media playback skip-forward command. |
| `skipBackward` | — | Media playback skip-backward command. |
| `remoteControl` | `<button>` | Sends a remote button via the pointer input socket (`HOME`, `BACK`, `ENTER`, `UP`, `DOWN`, `LEFT`, `RIGHT`, `MENU`, `EXIT`, `INFO`, `GUIDE`, `LIST`, `PLAY`, `PAUSE`, `STOP`, `REWIND`, `FASTFORWARD`, `RECORD`, `VOLUMEUP`, `VOLUMEDOWN`, `MUTE`, `CHANNELUP`, `CHANNELDOWN`, `POWER`, `DASH`, `ASTERISK`, `CC`, `RED`, `GREEN`, `YELLOW`, `BLUE`, `NETFLIX`, `AMAZON`, `MYAPPS`, `PROGRAM`, `QMENU`, `ASPECT_RATIO`, `SAP`, `AD`, `CLICK`, `0`–`9`). |
| `sendText` | `<text>` | Inserts text into an active on-screen input field (`com.webos.service.ime/insertText`). |
| `sendEnterKey` | — | Sends the Enter/Submit key to an active on-screen input field. |
| `deleteCharacters` | `[<count>]` | Deletes characters backwards from an active input field (default: `1`). |

### Notifications

| Command | Arguments | Description |
| :--- | :--- | :--- |
| `screenMsg` | `<message>` | Displays a short toast notification (3–5s) on the TV screen. |
| `screenAlert` | `<message>` | Displays a persistent alert dialog with an `OK` button on the TV screen. |

### Queries & Raw Commands

| Command | Arguments | Description |
| :--- | :--- | :--- |
| `getServiceList` | — | Queries available WebOS services and populates `service_*` readings. |
| `getChannelList` | — | Queries and caches the TV channel list (updates `channelCount`). |
| `getChannelProgramInfo` | — | Queries EPG program list (current and next show titles, descriptions, ratings, and times). |
| `getCurrentProgramInfo` | — | Queries lightweight current EPG program details (`getChannelCurrentProgramInfo`). |
| `getAppList` | — | Queries and caches all installed applications (`listApps`). |
| `getLaunchPoints` | — | Queries and caches user-launchable applications (`listLaunchPoints`). |
| `getExternalInputList` | — | Queries connected external input devices. |
| `getSystemInfo` | — | Queries TV hardware/system info (`modelName`, `receiverType`, `serialNumber`). |
| `getSoftwareInfo` | — | Queries TV firmware info (`productName`, `firmwareVersion`, `modelCode`, `deviceId`, `country`). |
| `getPowerState` | — | Queries detailed WebOS power/screen state (`powerState`, `screen`). |
| `getSoundOutput` | — | Queries the currently active audio output route (`soundOutput`). |
| `rawCommand` | `<ssap://uri> [<jsonPayload>]` | Sends an arbitrary SSAP request with an optional JSON object payload. |

---

## Getters

Syntax: `get <name> <command>`

| Command | Description |
| :--- | :--- |
| `appList` | Lists all built-in and dynamically discovered applications with their WebOS app IDs. |
| `channelList` | Displays the cached TV channel list (sorted by channel number; run `set <name> getChannelList` first). |
| `inputList` | Displays all discovered external inputs with their `inputId` and `appId`. |
| `serviceList` | Displays the cached list of WebOS services and versions (run `set <name> getServiceList` first). |
| `systemInfo` | Returns a formatted summary of known system and software readings (`modelName`, `productName`, `firmwareVersion`, `modelCode`, `receiverType`, `serialNumber`, `deviceId`, `country`, `powerState`, `soundOutput`). |

---

## Attributes

| Attribute | Values | Default | Description |
| :--- | :--- | :--- | :--- |
| `disable` | `0` \| `1` | `0` | Disables periodic polling and closes the active socket connection. |
| `interval` | integer `>= 5` | `10` | Polling interval in seconds for cyclic status updates. |
| `port` | `auto` \| `3001` \| `3000` | `auto` | Connection mode: `auto` tries WSS on port `3001` first and falls back to WS on port `3000`; `3001` forces WSS only; `3000` forces WS only. |
| `connectTimeout` | number `> 0` and `<= 10` | `0.1` | TCP/SSL socket connect timeout in seconds. |
| `keepAliveCheckTime` | integer (seconds) | `0` (off) | Monitors incoming TCP socket activity and closes stale connections if no data arrives within the configured time, preventing FHEM freezes. |
| `autoDiscoverApps` | `0` \| `1` | `1` | Automatically queries `listLaunchPoints` after pairing so all installed TV apps become available in `launchApp`. |
| `useSubscriptions` | `0` \| `1` | `1` | Enables real-time WebOS event subscriptions (`subscribe`) with automatic re-subscription after QuickStart+ standby wake-up. |
| `reconnectBackoff` | `0` \| `1` | `0` | Enables exponential reconnect backoff (up to 60s) while the TV is unreachable/off; resets immediately upon successful registration. |
| `channelGuide` | `0` \| `1` | `0` | Enables periodic TV Guide (EPG) polling (`channelCurrent*` / `channelNext*` readings) while watching Live TV. |
| `pingPresence` | `0` \| `1` | `0` | Enables non-blocking background `ping` presence checks (creates `presence` reading and closes stale sockets when `absent`). |
| `wakeOnLanMAC` | MAC address | — | Network MAC address of the TV (e.g. `AA:BB:CC:DD:EE:FF`) used by `set <name> on` to send a UDP Wake-on-LAN magic packet. |
| `wakeOnLanBroadcast` | IPv4 broadcast | `255.255.255.255` | Broadcast address used for Wake-on-LAN packets (e.g. `192.168.0.255`). |
| `wakeupCmd` | FHEM or `{ Perl }` command | — | Custom command executed by `set <name> on` when `wakeOnLanMAC` is not set (e.g. IR blaster or smart plug). Supports FHEM commands or Perl code enclosed in `{ ... }`. |

*(Standard FHEM reading attributes such as `event-on-change-reading` and `event-on-update-reading` are also supported.)*

---

## Special Features

### 1. Automatic WebOS 25/26 Pairing Fallback (`403` Blacklisted Certificate)
Newer LG webOS firmware versions (webOS 25/26+) reject the legacy hardcoded `com.lge.test` certificate signature with `403 Pairing rejected`. The module detects this automatically on the `register` response, strips the legacy signed block, merges all permissions into an unsigned manifest, and retries pairing seamlessly—preserving full compatibility with both older and latest LG TVs.

### 2. Full RFC 6455 WebSocket Framing
Incoming and outgoing WebSocket traffic is framed according to RFC 6455:
* Cryptographically random 16-byte `Sec-WebSocket-Key` and case-insensitive `Sec-WebSocket-Accept` verification.
* Automatic masked `PONG` responses to TV `PING` frames and clean teardown on `CLOSE` frames.
* Handles fragmented messages (`FIN=0`), multiple coalesced frames in a single TCP read, and large responses up to 1 MB (such as large channel or app lists).

### 3. Cross-Generation Screen Power Control (`screen on|off`)
`set <name> screen off` turns off the OLED/LCD panel while keeping audio playing (e.g., Spotify or radio). It automatically uses the modern webOS 5+ endpoint (`com.webos.service.tvpower/power/turnOffScreen`) and falls back seamlessly to the webOS 4.x legacy endpoint (`com.webos.service.tv.power/turnOffScreen`) upon `404`, including handling the known webOS 4.x `POWER_ERROR_0005` quirk on `turnOnScreen`.

### 4. Non-Blocking Pointer Input Socket (`remoteControl`)
Sending a `remoteControl` button dynamically requests a secondary pointer socket (`getPointerInputSocket`), queues button presses while establishing the WebSocket upgrade, and registers the secondary socket in FHEM's `%selectlist` via `directReadFn` so FHEM never blocks. Subsequent button presses reuse the open pointer socket immediately.

### 5. Dynamic App Discovery & Direct App ID Support
With `autoDiscoverApps` enabled (default), the module automatically fetches installed apps via `listLaunchPoints` after registration and adds them to the `launchApp` dropdown and foreground app resolution. You can also launch or close any app directly by its raw WebOS package ID (e.g. `set TV launchApp org.jellyfin.webos`).

### 6. Smart Unsupported-Endpoint Suppression
If the TV responds with `404 no such service or method` to a polled endpoint (for example, `get3DStatus` on post-2016 LG TVs without 3D hardware), the module remembers the unsupported endpoint for the current connection and stops polling it, reducing TV load and log noise.

### 7. Flexible Power-On & Raw SSAP Commands
* **Power-on priority:** `wakeOnLanMAC` -> `wakeupCmd` (FHEM command or `{ Perl }` executed in `main`) -> `ssap://system/turnOn`.
* **Raw SSAP:** Power users can invoke any WebOS endpoint directly, for example:
  ```text
  set TV rawCommand ssap://settings/getSystemSettings {"category":"picture","keys":["brightness","contrast"]}
  ```

### 8. Real-Time Subscriptions, QuickStart+ Wake-Up & Secure Key Persistence
* **Push subscriptions (`useSubscriptions`):** Instead of waiting for the next polling cycle, the TV pushes volume, mute, app, channel, power-state, and current EPG updates immediately. During QuickStart+ / Always Ready standby (`Active Standby`, `Suspend`, `Power Off`) or WebSocket server shutdown (`CLOSE` code `1001` `server shutting down` / `1013` `Try Again Later` / HTTP `503`), `state`, `power`, and `screen` accurately report `off` without `on`/`off` flapping, and subscriptions renew automatically when the TV wakes back to `Active`.
* **Persistent pairing key (`KeyValueFn`):** The negotiated `lgKey` is persisted in both the `lgKey` reading and FHEM's internal `KeyValue` store (`setKeyValue`/`getKeyValue`), migrated automatically on `rename` (`RenameFn`), and cleaned up on `delete` (`DeleteFn`).
* **Handshake watchdog & backoff:** A 10-second handshake timeout resets stalled connections automatically, and optional `reconnectBackoff` reduces reconnect attempts up to 60s while the TV is off.

---

## Used branching model
* Master branch: Production version (copy of [fhem/fhem-mirror/blob/master/fhem/FHEM/82_LGTV_WebOS.pm](https://github.com/fhem/fhem-mirror/blob/master/fhem/FHEM/82_LGTV_WebOS.pm))
* Devel branch: Latest development version

## Community support
The FHEM Forum is available [here](https://forum.fhem.de/) for general support.
In case you have a specific question about this module, it is recommended to find the right sub-forum.
It can either be found from the module info card using the FHEM Installer (e.g. using command `search <MODULE_NAME>`) or it can be determined from the [MAINTAINER.txt](https://github.com/fhem/fhem-mirror/blob/master/fhem/MAINTAINER.txt) file.

## Bug reports and feature requests
Identified bugs and feature requests are tracked using [Github Issues](https://github.com/fhem/LGTV_WebOS/issues).

## Pull requests / How to participate into development
You are invited to send pull requests to the devel branch whenever you think you can contribute with some useful improvements to the module. The module maintainer will review your code and decide whether it is going to be part of the module in a future release.
