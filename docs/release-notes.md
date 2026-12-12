# Otracker 1.5.0

The Lock Screen Live Activity now keeps a persistent list of sessions showing
the model, project, live elapsed time, and whether each run is working,
finished, failed, or stopped. Multi-field question forms and permission
prompts are included.

## What it does

- Starts on a new chat with a prompt and an attachment button.
- Keeps sessions in a searchable slide-out sidebar.
- Picks a model for a new chat, or switches the model of an existing session.
- Shows pending permission questions and lets you approve or reject them.
- Answers the agent's multi-field question forms with validation.
- Shows a persistent Lock Screen Live Activity with the model, project,
  elapsed time, and state of each session.
- Sends photos and files as inline attachments.
- Dictates prompts with the microphone; the finished sentence is appended to
  what you already typed.
- Shows a running timer in the session and in the sidebar.
- Renders assistant Markdown, code blocks, lists, and links.
- Follows the transcript, including tool calls and shell previews.
- Opens a diff of every changed file in the session.
- Loads a web dev server in a UI preview and captures a shareable snapshot.
- Posts local notifications when a run finishes, fails, or asks for
  permission. An optional ntfy bridge covers alerts when iOS has suspended the
  app and can start at boot.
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
- The UI preview needs a web app served by the computer.
- Background alerts are best effort once iOS suspends the app; the ntfy bridge
  in `tools/` is the reliable path and installs as a systemd user service.
- No analytics and no third-party service in the app.
- Not affiliated with Anomaly. OpenCode is a trademark of Anomaly.
