# Otracker 1.0.0

The first public build of Otracker, a native iPhone client for an OpenCode
server you run yourself.

## What it does

- Lists live sessions and shows working state with an elapsed timer.
- Sends prompts to the agent on your computer and stops a running agent.
- Follows the transcript, including tool calls and shell previews.
- Opens a diff of every changed file in the session.
- Posts local notifications when a run finishes, fails, or asks for
  permission. An optional ntfy bridge covers alerts when iOS has suspended the
  app.
- Stores the server password or pairing token in the iOS keychain.

## Install

- **TrollStore**: `Otracker.ipa`
- **Sideloadly / AltStore**: `Otracker.ipa`
- **Rootless jailbreak**: `Otracker-rootless.deb`
- **Roothide bootstrap**: `Otracker-roothide.deb`
- **FridaCodeManager / Nyxian**: `Otracker-fcm.zip`

The IPA is unsigned and contains no developer identity.

## Requirements

- Jailbroken iOS 15.0 or later. iPhone 8 Plus is supported.
- OpenCode v2 on the computer: `npm install -g @opencode/cli`.

Start the server with a password and bind it where the phone can reach it:

```sh
OPENCODE_SERVER_PASSWORD='choose-a-strong-password' \
  opencode serve --hostname 0.0.0.0 --port 4096
```

Use Tailscale rather than exposing the server to the public internet.

## Notes

- Permissions can be watched but not approved from the phone yet.
- Background alerts are best effort once iOS suspends the app; the ntfy bridge
  in `tools/` is the reliable path.
- No analytics and no third-party service in the app.
- Not affiliated with Anomaly. OpenCode is a trademark of Anomaly.
