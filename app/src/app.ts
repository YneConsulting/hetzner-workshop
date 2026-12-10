import { readFileSync } from "node:fs";
import type { IncomingMessage, ServerResponse } from "node:http";

// Change this text, push to main and watch it go live.
export const MESSAGE: string = "Hei fra workshopen!";

// Coolify provides SOURCE_COMMIT. Locally it is "unknown" unless you pass it in.
const commit: string = process.env.SOURCE_COMMIT || "unknown";
const builtAt: string = readBuildTime();

function readBuildTime(): string {
  try {
    // Written by the Dockerfile during the build
    return readFileSync(new URL("../build-time.txt", import.meta.url), "utf8").trim();
  } catch {
    return "not built with Docker";
  }
}

export function handler(req: IncomingMessage, res: ServerResponse): void {
  if (req.url === "/health") {
    res.writeHead(200, { "Content-Type": "application/json" });
    res.end(JSON.stringify({ status: "ok", commit }));
    return;
  }

  if (req.url === "/") {
    res.writeHead(200, { "Content-Type": "text/html; charset=utf-8" });
    res.end(`<!doctype html>
<html lang="no">
  <head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <title>Workshop</title>
    <style>
      body { font-family: system-ui, sans-serif; max-width: 40rem; margin: 15vh auto; padding: 0 1rem; }
      dt { color: #666; margin-top: 1rem; }
      dd { margin: 0; font-family: ui-monospace, monospace; }
    </style>
  </head>
  <body>
    <h1>${MESSAGE}</h1>
    <dl>
      <dt>Commit</dt><dd>${commit}</dd>
      <dt>Bygget</dt><dd>${builtAt}</dd>
    </dl>
  </body>
</html>`);
    return;
  }

  res.writeHead(404, { "Content-Type": "text/plain" });
  res.end("Not found");
}
