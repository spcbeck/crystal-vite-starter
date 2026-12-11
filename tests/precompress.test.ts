import { mkdtemp, readFile, rm, writeFile } from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import { brotliDecompressSync, gunzipSync } from "node:zlib";
import { describe, expect, it } from "vitest";
import { precompressDirectory } from "../frontend/precompress.js";

describe("precompressDirectory", () => {
  it("generates .br and .gz sidecars for compressible assets above threshold and skips tiny files", async () => {
    const tmpDir = await mkdtemp(path.join(os.tmpdir(), "crystal-vite-precompress-"));
    try {
      const largeContent = "export const hello = 'crystal-vite-starter';\n".repeat(40);
      const jsPath = path.join(tmpDir, "app.js");
      const tinyPath = path.join(tmpDir, "tiny.css");
      const pngPath = path.join(tmpDir, "logo.png");

      await writeFile(jsPath, largeContent, "utf8");
      await writeFile(tinyPath, "a{color:#000}", "utf8");
      await writeFile(pngPath, Buffer.alloc(1024, 1));

      const written = await precompressDirectory(tmpDir, 256);
      expect(written).toBe(2);

      const brBytes = await readFile(`${jsPath}.br`);
      const gzBytes = await readFile(`${jsPath}.gz`);
      expect(brotliDecompressSync(brBytes).toString("utf8")).toBe(largeContent);
      expect(gunzipSync(gzBytes).toString("utf8")).toBe(largeContent);

      await expect(readFile(`${tinyPath}.br`)).rejects.toThrow();
      await expect(readFile(`${pngPath}.br`)).rejects.toThrow();
    } finally {
      await rm(tmpDir, { recursive: true, force: true });
    }
  });
});
