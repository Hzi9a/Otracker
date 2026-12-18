# Otracker 1.6.0

Pick the agent and run slash commands from the app, and answer questions from
sessions started on your computer right from the home screen.

## What it does

- Starts on a new chat with a prompt and an attachment button.
- Keeps sessions in a searchable slide-out sidebar.
- Picks an agent and a model for a new chat, or switches the agent and model
  of an existing session.
- Runs slash commands from the composer's command picker, or by sending
  `/command args` like in the OpenCode TUI.
- Shows pending questions from any active session on the home screen and in
  the sidebar, so questions asked in sessions started on the computer can be
  answered immediately.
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

Point Otracker at the shared OpenCode background service that your terminal
sessions use. Expose it and pair:

```sh
opencode service set hostname 0.0.0.0
opencode service status
opencode pair
```

Enter the service address and the pairing code from the link. A separate
`opencode serve` process shares session history but cannot see pending
questions or permissions from sessions running on the shared service.

Use Tailscale or OpenTunnel rather than exposing the service publicly.

## Notes

- Questions and permission approvals from computer-started sessions only
  appear when Otracker and those sessions use the same OpenCode service.
- The UI preview needs a web app served by the computer.
- Background alerts are best effort once iOS suspends the app; the ntfy bridge
  in `tools/` is the reliable path and installs as a systemd user service.
- No analytics and no third-party service in the app.
- Not affiliated with Anomaly. OpenCode is a trademark of Anomaly.
