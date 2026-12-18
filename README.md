# Otracker

<p align="center">
  <img src="docs/icon.png" width="120" alt="Otracker icon">
</p>

A native iPhone client for [OpenCode](https://opencode.ai), the open source
coding agent. Send prompts to the agent running on your computer, watch long
runs from anywhere, and read the diff it produced.

Built for jailbroken iOS 15 and later, including the iPhone 8 Plus. Open the
app, point it at the OpenCode service on your computer, and go.

[![Works with OpenCode](https://opencode.ai/brand/badges/opencode-works-with-a-dark-20.svg)](https://opencode.ai)

<p align="center">
  <img src="docs/ui-preview.png" alt="Otracker UI preview: new chat, live transcript, and session sidebar">
</p>
<p align="center"><sub>UI preview. The shipped app follows this layout and palette.</sub></p>

- ChatGPT-style home with a prompt and an attachment button
- Sessions in a searchable slide-out sidebar
- Agent picker for new chats and existing sessions
- Slash command picker and `/command args` support in the composer
- Model picker for new chats and existing sessions
- Permission questions with Allow once, Always, and Reject
- Multi-field question forms with text, choice, boolean, and number inputs
- Pending questions from any session, including sessions started on the
  computer, answered from the home screen or the session
- Persistent Lock Screen Live Activity with model, project, elapsed time, and run state
- Send prompts, attach photos or files, dictate with the microphone, stop a running agent
- Working timer in the session and sidebar
- Transcript with rendered Markdown, syntax blocks, and tool activity
- Diff preview of every changed file
- Live UI preview of a web dev server, with a shareable snapshot
- Local notifications when a run finishes or asks for permission
- Password or pairing-code login, stored in the iOS keychain
- No account, no telemetry, no third-party server

Otracker is an independent client. It is not affiliated with Anomaly.
OpenCode is a trademark of Anomaly.

## Requirements

- A jailbroken iPhone or iPad on iOS 15.0 or later, plus any unsigned-app
  loader (TrollStore, Sileo, Filza, or a sideload tool).
- OpenCode v2 on a computer: `npm install -g @opencode/cli`, or the v2
  installer from <https://opencode.ai>.
- Phone and computer on the same network, or both on a private Tailscale
  network to work from anywhere.

## Run the server

OpenCode v2 runs terminal sessions on a shared background service. Point the
app at that same service so live questions and permissions from sessions you
started on the computer are visible on the phone. A separate `opencode serve`
process shares session history but not pending questions or permissions, so
answering questions in sessions started on the computer will not work there.

1. Expose the shared service where the phone can reach it (LAN or Tailscale),
   or use the OpenTunnel URL from `opencode api get /api/info`:

   ```sh
   opencode service set hostname 0.0.0.0
   opencode service status
   ```

2. Create a pairing code:

   ```sh
   opencode pair
   ```

   Paste the code from the link after `/auth/connect/` into Otracker. You can
   also use the password in `~/.config/opencode/service.json`.

3. In Otracker enter the service URL (`http://<computer-ip>:<port>`) and the
   pairing code or password.

To use the service over the internet, enable remote pairing with
`opencode pair --remote` or connect through Tailscale. Do not expose the
service directly to the public internet.

## Install

Grab the latest release and pick one of these:

1. **TrollStore** — download `Otracker.ipa`, open it in TrollStore, install.
2. **Sideload** — install the IPA with Sideloadly or AltStore. Free Apple IDs
   must re-sign every 7 days.
3. **Rootless jailbreak (Sileo / Filza)** — download
   `Otracker-rootless.deb` and install it. Roothide bootstraps use
   `Otracker-roothide.deb`. The app appears on the home screen after
   `uicache`.
4. **Build on the device** — FridaCodeManager and Nyxian can import
   `Otracker-fcm.zip`. See [docs/devices.md](docs/devices.md).
5. **Build from source** — see below.

The IPA is unsigned. It contains no provisioning profile and no developer
identity.

## Build

```sh
brew install xcodegen
xcodegen generate
xcodebuild -project Otracker.xcodeproj -scheme Otracker \
  -configuration Release -sdk iphoneos -destination 'generic/platform=iOS' \
  CODE_SIGNING_ALLOWED=NO build
```

Minimum deployment target is iOS 15.0, which covers iPhone 8 Plus and every
arm64 device that can run a modern jailbreak.

## Notifications and startup

While the app is open it receives OpenCode's server-sent event stream, so
status changes are instant and a finished run produces a local notification.
iOS suspends third-party apps in the background, so those alerts are best
effort once the app is closed.

For guaranteed lock-screen alerts, install the notification bridge on the
computer:

```sh
./scripts/setup-ntfy.sh
```

The script asks for the server URL and password, creates a private ntfy topic,
installs a **systemd user service**, enables it at login, and starts it. The
service reconnects forever and also starts automatically at boot when lingering
is enabled (`loginctl enable-linger "$USER"`). Open the topic it prints in the
free ntfy app to receive alerts.

Keep the topic private: anyone who knows it can read the notifications. The
bridge talks to your OpenCode server and to the ntfy endpoint you choose;
Otracker itself never contacts a third party.

## Security

- The server password (or pairing token) is stored in the iOS keychain and
  sent only to the server you configured, using HTTP Basic auth.
- Traffic is plain HTTP by design, because a self-hosted server on a LAN
  usually has no certificate. Use Tailscale, WireGuard, or an SSH tunnel. The
  app allows HTTP so it can talk to those private addresses.
- The app has no analytics, crash reporting, or networking beyond the server
  address you enter.
- Voice dictation uses Apple's Speech framework. It prefers on-device
  recognition; iOS may use Apple's speech service when the language model is
  not available locally.
- There is no default server, account, or personal data in the source.

## Limitations

- Questions and permission approvals from computer-started sessions only
  appear when Otracker is connected to the same OpenCode background service
  that runs those sessions. A separate `opencode serve` process does not share
  pending prompts.
- Reasonings are hidden. Tool calls show a one-line summary.
- The UI preview loads a web app. A native app still needs a screenshot from
  the agent or the computer.
- APNs is not included. A real push certificate needs an Apple Developer
  account, so completion alerts rely on local notifications or the ntfy bridge.

## License

MIT. See [LICENSE](LICENSE).
