#!/usr/bin/env node
// Otracker helpers. No dependencies, Node 18+.
//
// Pair a phone:
//   node tools/otracker.mjs pair http://192.168.1.20:4096 'server-password'
//
// Bridge run events to a phone via ntfy. Use the shared OpenCode service URL
// (from `opencode service status`) so events from PC-started sessions arrive:
//   OTRACKER_URL=http://127.0.0.1:49374 \
//   OTRACKER_PASSWORD='service-password' \
//   NTFY_TOPIC='otracker-your-random-topic' \
//   node tools/otracker.mjs notify
//
// Set NTFY_SERVER to use a self-hosted ntfy instance, and NTFY_TOKEN if that
// instance needs a bearer token.

const command = process.argv[2];

function usage() {
  console.log(`Otracker tools

  pair <server-url> [password]
      Create a short-lived pairing code. The password defaults to
      $OTRACKER_PASSWORD.

  notify
      Follow the OpenCode event stream and publish finished runs and
      permission requests. Environment:
        OTRACKER_URL       shared service URL (required; from opencode service status)
        OTRACKER_PASSWORD  service password (required)
        NTFY_TOPIC         ntfy topic; prints to stdout when unset
        NTFY_SERVER        default https://ntfy.sh
        NTFY_TOKEN         optional ntfy bearer token
`);
}

function serverURL(raw) {
  if (!raw) throw new Error("Missing server URL.");
  const withScheme = raw.includes("://") ? raw : `http://${raw}`;
  const url = new URL(withScheme);
  if (url.protocol !== "http:" && url.protocol !== "https:") {
    throw new Error("Only http and https are supported.");
  }
  return url;
}

function endpoint(base, path) {
  const url = new URL(base.toString());
  const basePath = url.pathname.endsWith("/") ? url.pathname.slice(0, -1) : url.pathname;
  url.pathname = basePath + path;
  return url;
}

function authHeader(password) {
  return "Basic " + Buffer.from(`opencode:${password}`, "utf8").toString("base64");
}

async function createPairingCode() {
  const base = serverURL(process.argv[3] || process.env.OTRACKER_URL);
  const password = process.argv[4] || process.env.OTRACKER_PASSWORD;
  if (!password) throw new Error("Missing server password.");

  const response = await fetch(endpoint(base, "/api/pair"), {
    method: "POST",
    headers: { Authorization: authHeader(password), Accept: "application/json" },
  });

  if (!response.ok) {
    if (response.status === 401) throw new Error("The server rejected the password.");
    throw new Error(`Server returned ${response.status}.`);
  }

  const body = await response.json();
  console.log(`Pairing code: ${body.code}`);
  console.log(`Expires in ${Math.round(body.expires_in)} seconds.`);
  console.log("Enter the code in Otracker instead of the password.");
}

const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

async function notify() {
  const base = serverURL(process.env.OTRACKER_URL);
  const password = process.env.OTRACKER_PASSWORD;
  if (!password) throw new Error("Missing OTRACKER_PASSWORD.");

  const topic = process.env.NTFY_TOPIC;
  const ntfyServer = (process.env.NTFY_SERVER || "https://ntfy.sh").replace(/\/+$/, "");
  const ntfyToken = process.env.NTFY_TOKEN || "";
  const titles = new Map();

  async function sessionTitle(id) {
    if (titles.has(id)) return titles.get(id);
    try {
      const response = await fetch(endpoint(base, `/api/session/${encodeURIComponent(id)}`), {
        headers: { Authorization: authHeader(password), Accept: "application/json" },
      });
      if (!response.ok) throw new Error(String(response.status));
      const body = await response.json();
      const title = body?.data?.title || body?.title || "OpenCode session";
      titles.set(id, title);
      return title;
    } catch {
      return "OpenCode session";
    }
  }

  async function publish(title, message, tag) {
    console.log(`[${new Date().toISOString()}] ${title}: ${message}`);
    if (!topic) return;

    const headers = { "Content-Type": "application/json" };
    if (ntfyToken) headers.Authorization = `Bearer ${ntfyToken}`;

    const response = await fetch(`${ntfyServer}/`, {
      method: "POST",
      headers,
      body: JSON.stringify({ topic, title, message, tags: [tag] }),
    });
    if (!response.ok) {
      console.error(`ntfy returned ${response.status}.`);
    }
  }

  const recent = new Map();

  async function handle(event) {
    const data = event?.data || {};
    const id = data.sessionID;
    if (!id) return;

    if (event.type === "permission.asked") {
      const action = data.action || "Action needed";
      const resources = Array.isArray(data.resources) ? data.resources.slice(0, 2).join(", ") : "";
      await publish("Permission needed", resources ? `${action} · ${resources}` : action, "bell");
      return;
    }

    if (event.type === "form.created") {
      const form = data.form || {};
      await publish("Question waiting", form.title || "Open Otracker to answer.", "question");
      return;
    }

    const outcomes = ["session.execution.succeeded", "session.execution.failed", "session.execution.interrupted"];
    if (!outcomes.includes(event.type)) return;

    const key = `${id}:${event.type}`;
    const now = Date.now();
    if (now - (recent.get(key) || 0) < 5000) return;
    recent.set(key, now);

    const title = await sessionTitle(id);
    if (event.type === "session.execution.succeeded") {
      await publish(title, "Run finished.", "white_check_mark");
    } else if (event.type === "session.execution.failed") {
      await publish(title, "Run failed.", "x");
    } else {
      await publish(title, "Run stopped.", "octagonal_sign");
    }
  }

  while (true) {
    try {
      const response = await fetch(endpoint(base, "/api/event"), {
        headers: {
          Authorization: authHeader(password),
          Accept: "text/event-stream",
          "Cache-Control": "no-cache",
        },
      });

      if (response.status === 401) throw new Error("The server rejected the password.");
      if (!response.ok || !response.body) throw new Error(`Server returned ${response.status}.`);

      console.log(`Connected to ${base.origin}. Waiting for events.`);

      const reader = response.body.getReader();
      const decoder = new TextDecoder();
      let buffer = "";

      while (true) {
        const { done, value } = await reader.read();
        if (done) break;
        buffer += decoder.decode(value, { stream: true });

        const blocks = buffer.split("\n\n");
        buffer = blocks.pop() || "";

        for (const block of blocks) {
          for (const line of block.split("\n")) {
            if (!line.startsWith("data:")) continue;
            const payload = line.slice(5).trim();
            if (!payload) continue;
            try {
              await handle(JSON.parse(payload));
            } catch {
              // Ignore malformed events and keep the stream alive.
            }
          }
        }
      }
    } catch (error) {
      console.error(`Stream error: ${error.message}`);
    }

    await sleep(3000);
  }
}

async function main() {
  if (command === "pair") {
    await createPairingCode();
    return;
  }
  if (command === "notify") {
    await notify();
    return;
  }
  usage();
  process.exit(command ? 1 : 0);
}

main().catch((error) => {
  console.error(error.message);
  process.exit(1);
});
