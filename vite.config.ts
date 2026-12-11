import { defineConfig } from "vite";
import crystal from "vite-plugin-crystal";
import { precompressPlugin } from "./frontend/precompress.js";

export default defineConfig({
  plugins: [
    crystal({
      input: ["frontend/main.ts"],
      refresh: ["src/views/**/*.ecr"],
      sri: true,
    }),
    precompressPlugin(),
  ],
});
