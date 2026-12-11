import { spawn } from "node:child_process";
import { watch } from "node:fs";
import path from "node:path";

let crystalProc = null;
let viteProc = null;
let shuttingDown = false;
let restartTimer = null;
let restarting = false;
let restartPending = false;

function pipeLines(stream, prefix, target) {
  let buffer = "";
  stream.setEncoding("utf8");
  stream.on("data", (chunk) => {
    buffer += chunk;
    let newlineIndex = buffer.indexOf("\n");
    while (newlineIndex >= 0) {
      const line = buffer.slice(0, newlineIndex);
      buffer = buffer.slice(newlineIndex + 1);
      target.write(`${prefix} ${line}\n`);
      newlineIndex = buffer.indexOf("\n");
    }
  });
  stream.on("end", () => {
    if (buffer.length > 0) {
      target.write(`${prefix} ${buffer}\n`);
    }
  });
}

function startCrystal() {
  if (shuttingDown) {
    return;
  }
  const child = spawn("crystal", ["run", "src/server.cr"], {
    stdio: ["inherit", "pipe", "pipe"],
  });
  crystalProc = child;
  pipeLines(child.stdout, "[crystal]", process.stdout);
  pipeLines(child.stderr, "[crystal]", process.stderr);

  child.on("exit", () => {
    if (crystalProc === child) {
      crystalProc = null;
    }
    if (restartPending && !shuttingDown) {
      restartPending = false;
      restarting = false;
      startCrystal();
    } else {
      restarting = false;
    }
  });
}

function restartCrystal() {
  if (shuttingDown) {
    return;
  }
  if (restarting) {
    restartPending = true;
    return;
  }
  if (crystalProc === null) {
    startCrystal();
    return;
  }
  restarting = true;
  restartPending = true;
  process.stdout.write("[dev] .cr change detected, restarting Crystal server...\n");
  crystalProc.kill("SIGTERM");
}

function shutdown(exitCode = 0) {
  if (shuttingDown) {
    return;
  }
  shuttingDown = true;
  if (restartTimer !== null) {
    clearTimeout(restartTimer);
  }
  watcher.close();
  if (crystalProc !== null) {
    crystalProc.kill("SIGTERM");
  }
  if (viteProc !== null) {
    viteProc.kill("SIGTERM");
  }
  setTimeout(() => {
    process.exit(exitCode);
  }, 150);
}

viteProc = spawn("npx", ["--no-install", "vite"], {
  stdio: ["inherit", "pipe", "pipe"],
});
pipeLines(viteProc.stdout, "[vite]", process.stdout);
pipeLines(viteProc.stderr, "[vite]", process.stderr);
viteProc.on("exit", (code) => {
  if (!shuttingDown) {
    shutdown(code ?? 0);
  }
});

startCrystal();

const srcDir = path.resolve(process.cwd(), "src");
const watcher = watch(srcDir, { recursive: true }, (_event, filename) => {
  if (filename === null || (!filename.endsWith(".cr") && !filename.endsWith(".ecr"))) {
    return;
  }
  if (restartTimer !== null) {
    clearTimeout(restartTimer);
  }
  restartTimer = setTimeout(() => {
    restartTimer = null;
    restartCrystal();
  }, 250);
});

process.on("SIGINT", () => shutdown(0));
process.on("SIGTERM", () => shutdown(0));
