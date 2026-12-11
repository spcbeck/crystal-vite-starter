import { readdir, readFile, stat, writeFile } from "node:fs/promises";
import path from "node:path";
import { brotliCompressSync, constants, gzipSync } from "node:zlib";
import type { Plugin } from "vite";

const COMPRESSIBLE_EXTENSIONS = new Set([
  ".js",
  ".css",
  ".svg",
  ".json",
  ".html",
  ".txt",
]);

function isErrnoWithCode(error: unknown, code: string): boolean {
  return (
    typeof error === "object" &&
    error !== null &&
    "code" in error &&
    error.code === code
  );
}

async function walkFiles(dir: string): Promise<string[]> {
  let entries;
  try {
    entries = await readdir(dir, { withFileTypes: true });
  } catch (err) {
    if (isErrnoWithCode(err, "ENOENT")) {
      return [];
    }
    throw err;
  }

  const files: string[] = [];
  for (const entry of entries) {
    const fullPath = path.join(dir, entry.name);
    if (entry.isDirectory()) {
      files.push(...(await walkFiles(fullPath)));
    } else if (entry.isFile()) {
      files.push(fullPath);
    }
  }
  return files;
}

/**
 * Generates `.br` and `.gz` precompressed sidecar files for compressible assets
 * meeting `minBytes` whenever the compressed output is strictly smaller.
 */
export async function precompressDirectory(
  dir: string,
  minBytes = 512,
): Promise<number> {
  const files = await walkFiles(dir);
  let created = 0;

  for (const filePath of files) {
    const ext = path.extname(filePath).toLowerCase();
    if (!COMPRESSIBLE_EXTENSIONS.has(ext)) {
      continue;
    }

    const info = await stat(filePath);
    if (info.size < minBytes) {
      continue;
    }

    const source = await readFile(filePath);
    const brotli = brotliCompressSync(source, {
      params: {
        [constants.BROTLI_PARAM_QUALITY]: 11,
      },
    });
    if (brotli.byteLength < source.byteLength) {
      await writeFile(`${filePath}.br`, brotli);
      created += 1;
    }

    const gzip = gzipSync(source, { level: 9 });
    if (gzip.byteLength < source.byteLength) {
      await writeFile(`${filePath}.gz`, gzip);
      created += 1;
    }
  }

  return created;
}

/**
 * Vite build plugin generating `.br` and `.gz` sidecars compatible with `StaticAssets::Handler`.
 */
export function precompressPlugin(
  outDir = "public/build/assets",
  minBytes = 512,
): Plugin {
  let rootDir = process.cwd();

  return {
    name: "crystal-vite-starter:precompress",
    apply: "build",
    configResolved(config) {
      rootDir = config.root;
    },
    async closeBundle() {
      const targetDir = path.isAbsolute(outDir)
        ? outDir
        : path.resolve(rootDir, outDir);
      await precompressDirectory(targetDir, minBytes);
    },
  };
}
