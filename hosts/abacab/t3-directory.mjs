import { execFile } from "node:child_process";
import { createHash } from "node:crypto";
import { readFileSync } from "node:fs";
import { createServer } from "node:http";
import { isIPv4 } from "node:net";
import { homedir } from "node:os";
import { join } from "node:path";
import { promisify } from "node:util";

const { origin, environments } = JSON.parse(readFileSync(process.argv[2], "utf8"));
const run = promisify(execFile);

const copyScript = `
const feedback = document.getElementById("copy-feedback");
const access = document.getElementById("link-access");
if (access) {
  const field = document.getElementById("link-command");
  const command = field.defaultValue.slice(0, field.defaultValue.lastIndexOf(" --access "));
  const updateCommand = () => {
    field.value = command + " --access " + access.value;
    feedback.textContent = "";
  };
  access.addEventListener("change", updateCommand);
  updateCommand();
  access.parentElement.hidden = false;
}
for (const button of document.querySelectorAll("[data-copy]")) {
  const field = document.getElementById(button.dataset.copy);
  button.hidden = false;
  button.addEventListener("click", async () => {
    feedback.textContent = "";
    try {
      await navigator.clipboard.writeText(field.value);
      feedback.textContent = button.dataset.copied;
    } catch {
      field.focus();
      field.select();
      feedback.textContent = "Copy the selected text manually.";
    }
  });
}
`;
const copyScriptHash = createHash("sha256").update(copyScript).digest("base64");

async function commandJson(file, args, timeout = 3000) {
  const { stdout } = await run(file, args, { timeout, maxBuffer: 128 * 1024 });
  return JSON.parse(stdout);
}

async function canPair(address) {
  if (!address || !isIPv4(address)) return false;
  try {
    const [{ Self }, { Node, UserProfile }] = await Promise.all([
      commandJson("tailscale", ["status", "--json", "--peers=false"]),
      commandJson("tailscale", ["whois", "--json", address]),
    ]);
    const owner = Self?.UserID;
    return Number.isSafeInteger(owner) && owner > 0 && !Self.Tags?.length &&
      Node?.User === owner && !Node.Tags?.length && UserProfile?.ID === owner &&
      Node.Addresses?.includes(`${address}/32`);
  } catch {
    return false;
  }
}

async function environmentIdentity(environment) {
  try {
    const response = await fetch(`http://${environment.upstream}/.well-known/t3/environment`, {
      redirect: "error",
      signal: AbortSignal.timeout(3000),
    });
    if (!response.ok) {
      await response.body?.cancel();
      return null;
    }
    const { environmentId } = await response.json();
    return typeof environmentId === "string" && environmentId ? environmentId : null;
  } catch {
    return null;
  }
}

function environmentCommand(environment, args) {
  if (environment.sshTarget) {
    // OpenSSH invokes the remote shell. Only the configured environment and
    // fixed arguments go into the command.
    const baseDir = environment.sshBaseDir
      ? ` --base-dir '${environment.sshBaseDir.replaceAll("'", "'\\''")}'`
      : "";
    return commandJson("ssh", [
      "-n", "-T", "-o", "BatchMode=yes", "-o", "StrictHostKeyChecking=yes", "-o", "UpdateHostKeys=no",
      "-o", "ClearAllForwardings=yes", "-o", "ForwardAgent=no", "-o", "ConnectTimeout=5",
      environment.sshTarget, `${environment.sshT3 ?? "t3"} ${args.join(" ")}${baseDir}`,
    ], 12000);
  }
  return commandJson("t3", [...args, "--base-dir", join(homedir(), ".t3")], 12000);
}

async function createPairing(id, environment) {
  if (!(await environmentIdentity(environment))) throw new Error("T3 is unavailable");
  const issued = await environmentCommand(environment, [
    "auth", "pairing", "create", "--json", "--ttl", "5m", "--label", `directory-${id}`,
  ]);

  if (typeof issued.credential !== "string" || !issued.credential) throw new Error("Missing pairing code");
  const url = new URL("/pair", environment.url);
  url.hash = new URLSearchParams({ token: issued.credential }).toString();
  return { code: issued.credential, url: url.href };
}

const entries = Object.entries(environments);

function shortCache(load) {
  let snapshot;
  let expiresAt = 0;
  return () => {
    if (!snapshot || Date.now() >= expiresAt) {
      expiresAt = Infinity;
      snapshot = load().finally(() => { expiresAt = Date.now() + 15000; });
    }
    return snapshot;
  };
}

const reachability = shortCache(async () => new Map(await Promise.all(
  entries.map(async ([id, environment]) => [id, await environmentIdentity(environment)]),
)));

const peerLinks = shortCache(async () => {
  const identities = await reachability();
  const names = new Map(entries.flatMap(([id, { label }]) => {
    const identity = identities.get(id);
    return identity ? [[identity, label]] : [];
  }));
  return Promise.all(entries.map(async ([id, environment]) => {
    if (!identities.get(id)) return { source: environment.label, message: "Environment unreachable." };
    try {
      const links = await environmentCommand(environment, ["environment", "list", "--json"]);
      if (!Array.isArray(links)) throw new Error("Invalid link status");
      return {
        source: environment.label,
        links: links.map(({ environmentId, label, status }) => ({
          label: names.get(environmentId) ?? (typeof label === "string" ? label : "Unknown target"),
          status,
        })),
      };
    } catch {
      return {
        source: environment.label,
        message: environment.sshTarget ? "Couldn’t read links over SSH." : "Couldn’t read links on abacab.",
      };
    }
  }));
});

const escape = (value) => value.replace(/[&<>"]/g, (char) => ({
  "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;",
})[char]);

function light(status) {
  if (status === "reachable") return '<span class="status up">Reachable</span>';
  if (status === "unreachable") return '<span class="status down">Unreachable</span>';
  if (status === "expired") return '<span class="status expired">Expired</span>';
  return '<span class="status">Unknown</span>';
}

async function directoryPage(result = "") {
  const identities = await reachability();
  const rows = entries.map(([id, { label, url }]) => `
  <li>
    <div><h2>${escape(label)} ${light(identities.get(id) ? "reachable" : "unreachable")}</h2>
      <a href="${escape(url)}">${escape(url)}</a></div>
    <form class="actions" method="post" action="/pair/${encodeURIComponent(id)}">
      <button aria-label="Create pairing code for ${escape(label)}">Create pairing code</button>
      <button formaction="/link/${encodeURIComponent(id)}" aria-label="Create environment link command for ${escape(label)}">Create link command</button>
    </form>
  </li>`).join("");
  return page("T3 Environments", "/", `${result}<p>Reachability checked from abacab.</p><ul class="directory">${rows}</ul>`);
}

async function linksPage() {
  const sources = await peerLinks();
  const groups = sources.map(({ source, links, message }) => {
    const destinations = links?.length
      ? `<ul>${links.map(({ label, status }) => `<li>${escape(label)} ${light(status)}</li>`).join("")}</ul>`
      : `<p>${escape(message ?? "No outgoing links.")}</p>`;
    return `<li class="link-group"><h2>From ${escape(source)}</h2>${destinations}</li>`;
  }).join("");
  return page("Peer links", "/links", `<p>Outgoing links as reported by each environment.</p><ul class="directory">${groups}</ul>`);
}

function page(title, current, content) {
  return `<!doctype html>
<html lang="en">
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="color-scheme" content="light dark">
<title>${title}</title>
<style>
  :root {
    color-scheme: light;
    --ink: #162a43;
    --blue: #2447b7;
    --page: #edf3fc;
    --surface: #fff;
    --line: #cfdbef;
    --field: #fff;
    --button: #e7eeff;
    --button-hover: #d7e3ff;
    --button-line: #adbfed;
    --unknown: #657487;
    --up: #268043;
    --down: #b33140;
    --expired: #a46313;
  }
  @media (prefers-color-scheme: dark) {
    :root {
      color-scheme: dark;
      --ink: #e5edf8;
      --blue: #a2baff;
      --page: #111923;
      --surface: #1b2735;
      --line: #394c63;
      --field: #121d2a;
      --button: #263c5d;
      --button-hover: #304b72;
      --button-line: #6e86a9;
      --unknown: #a4b3c6;
      --up: #6ace90;
      --down: #fb8d99;
      --expired: #edb574;
    }
  }
  * { box-sizing: border-box; }
  body { margin: 0; color: var(--ink); background: var(--page); font: 1rem/1.5 Geist, system-ui, sans-serif; }
  main { max-width: 52rem; margin: auto; padding: clamp(1rem, 6vw, 4rem) 1.25rem; }
  h1 { margin: 0 0 1.25rem; font-size: clamp(2rem, 6vw, 3.25rem); line-height: 1.1; letter-spacing: -.045em; }
  h2 { margin: 0; font-size: 1rem; }
  nav { display: flex; gap: 1rem; }
  nav [aria-current] { font-weight: 700; color: var(--ink); }
  .directory, .result { background: var(--surface); border: 1px solid var(--line); border-radius: .75rem; }
  .directory { margin: 0; padding: 0 1rem; list-style: none; }
  .directory > li, .link-group li { display: flex; align-items: center; justify-content: space-between; gap: .75rem 1rem; }
  .directory > li { padding: .85rem 0; }
  .directory > li + li { border-top: 1px solid var(--line); }
  .directory > .link-group { display: block; }
  .link-group ul { list-style: none; padding: .35rem 0 0; }
  .link-group li { padding: .25rem 0; }
  .link-group p { margin: .35rem 0 0; }
  .status { display: inline-flex; align-items: center; gap: .35rem; margin-left: .45rem; font-size: .875rem; font-weight: normal; }
  .status::before { content: ""; width: .55rem; height: .55rem; border-radius: 50%; background: var(--unknown); }
  .status.up::before { background: var(--up); }
  .status.down::before { background: var(--down); }
  .status.expired::before { background: var(--expired); }
  .result { padding: 1rem; margin-bottom: 1rem; border-left: .25rem solid var(--blue); }
  .result p { margin: .5rem 0; }
  a { color: var(--blue); text-underline-offset: .2em; overflow-wrap: anywhere; }
  button, input, select { font: inherit; color: inherit; border-radius: .45rem; padding: .5rem .7rem; }
  button { background: var(--button); border: 1px solid var(--button-line); min-height: 2.75rem; cursor: pointer; }
  button:hover { background: var(--button-hover); }
  input, select { display: block; background: var(--field); border: 1px solid var(--button-line); }
  #link-access { margin: .25rem 0 .75rem; max-width: 100%; }
  .actions { display: flex; flex-wrap: wrap; gap: .5rem; }
  .copy-row { display: flex; gap: .5rem; margin: .25rem 0 .75rem; }
  .copy-row input { flex: 1; min-width: 0; }
  .copy-row button { flex: none; }
  #copy-feedback:empty { margin: 0; }
  :focus-visible { outline: 2px solid var(--blue); outline-offset: 3px; }
  @media (max-width: 38rem) { .directory > li { align-items: flex-start; flex-direction: column; } }
</style>
<main><h1>${title}</h1>
<nav aria-label="Directory"><a href="/"${current === "/" ? ' aria-current="page"' : ""}>Environments</a>
<a href="/links"${current === "/links" ? ' aria-current="page"' : ""}>Peer links</a></nav>
${content}</main>
</html>`;
}

function send(response, status, body) {
  response.writeHead(status, {
    "Content-Type": "text/html; charset=utf-8",
    "Cache-Control": "no-store",
    "Referrer-Policy": "same-origin",
    "X-Content-Type-Options": "nosniff",
    "Content-Security-Policy": `default-src 'none'; script-src 'sha256-${copyScriptHash}'; style-src 'unsafe-inline'; frame-ancestors 'none'; form-action 'self'; base-uri 'none'`,
  });
  response.end(body);
}

const pending = new Set();
const server = createServer({ requestTimeout: 10000, headersTimeout: 5000 }, async (request, response) => {
  if (request.method === "POST" && request.headers.origin !== origin) {
    return send(response, 403, "Open the directory to create a pairing code or link command.");
  }
  if (!(await canPair(request.headers["x-tailnet-peer"]))) {
    return send(response, 403, "Open this directory from a device on abacab’s Tailscale account.");
  }
  if (["GET", "HEAD"].includes(request.method) && request.url === "/") {
    return send(response, 200, await directoryPage());
  }
  if (["GET", "HEAD"].includes(request.method) && request.url === "/links") {
    return send(response, 200, await linksPage());
  }

  const action = request.url.match(/^\/(pair|link)\/([a-z0-9-]+)$/);
  const id = action?.[2];
  if (request.method !== "POST" || !id || !Object.hasOwn(environments, id)) {
    return send(response, 404, "Page not found.");
  }

  const environment = environments[id];
  if (pending.has(id)) return send(response, 409, await directoryPage('<p class="result">A pairing request is already running.</p>'));
  pending.add(id);
  try {
    const { code, url } = await createPairing(id, environment);
    if (action[1] === "link") {
      const quote = (value) => `'${value.replaceAll("'", "'\\''")}'`;
      const command = `t3 environment link ${quote(environment.url)} --pairing-code ${quote(code)} --access full-access`;
      return send(response, 200, await directoryPage(`<section class="result">
        <h2>Link another machine to ${escape(environment.label)}</h2>
        <p>Run this on the other machine to let its agents work on ${escape(environment.label)}.</p>
        <p>Enable <strong>Labs → Linked environments</strong> on both machines. This code expires in five minutes and works once.</p>
        <div hidden>
          <label for="link-access">Access for the other machine</label>
          <select id="link-access">
            <option value="full-access" selected>Full access</option>
            <option value="auto">Auto</option>
            <option value="auto-accept-edits">Auto-accept edits</option>
            <option value="approval-required">Approval required</option>
            <option value="read-only">Read only</option>
          </select>
        </div>
        <label for="link-command">Environment link command</label>
        <div class="copy-row">
          <input id="link-command" type="text" readonly autocomplete="off" spellcheck="false" value="${escape(command)}">
          <button type="button" data-copy="link-command" data-copied="Environment link command copied." hidden>Copy command</button>
        </div>
        <p>If the other machine’s T3 environment uses a custom data directory, append <code>--base-dir &lt;directory&gt;</code>.</p>
        <p id="copy-feedback" role="status"></p>
      </section><script>${copyScript}</script>`));
    }
    return send(response, 200, await directoryPage(`<section class="result">
      <h2>Pair with ${escape(environment.label)}</h2>
      <p>This code expires in five minutes and works once.</p>
      <label for="pairing-code">Pairing code</label>
      <div class="copy-row">
        <input id="pairing-code" type="text" readonly autocomplete="off" spellcheck="false" value="${escape(code)}">
        <button type="button" data-copy="pairing-code" data-copied="Pairing code copied." hidden>Copy code</button>
      </div>
      <label for="pairing-link">Pairing link</label>
      <div class="copy-row">
        <input id="pairing-link" type="text" readonly autocomplete="off" spellcheck="false" value="${escape(url)}">
        <button type="button" data-copy="pairing-link" data-copied="Pairing link copied." hidden>Copy link</button>
      </div>
      <p><a href="${escape(url)}">Open pairing link</a></p>
      <p id="copy-feedback" role="status"></p>
    </section><script>${copyScript}</script>`));
  } catch {
    const message = environment.sshTarget
      ? "Check that T3 is running and abacab can run the T3 CLI over SSH."
      : "Check that the T3 service is running on abacab.";
    return send(response, 502, await directoryPage(`<section class="result">
      <h2>Couldn’t create a code for ${escape(environment.label)}</h2><p>${message}</p>
    </section>`));
  } finally {
    pending.delete(id);
  }
});

server.listen({ fd: 3 });
