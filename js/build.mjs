// Construit Rose/Resources/pronote-engine.js (Pawnote + polyfills) pour JavaScriptCore.
import * as esbuild from "esbuild";
import fs from "node:fs";

// Pawnote officiel, recompilé depuis ses sources (vendor/pawnote) avec le correctif
// de connexion Pronote 2026 (voir vendor/pawnote/ROSE-PATCHES.md).
const vendor = new URL("./vendor/pawnote/src/", import.meta.url).pathname;
await esbuild.build({
  entryPoints: ["src/engine.js"],
  bundle: true,
  format: "iife",
  platform: "neutral",
  mainFields: ["module", "main"],
  target: "es2020",
  external: ["crypto"],
  minify: !process.argv.includes("--dev"),
  outfile: "../Rose/Resources/pronote-engine.js",
  alias: { pawnote: vendor + "rose-entry.ts", "~": vendor.replace(/\/$/, "") },
  tsconfigRaw: { compilerOptions: { verbatimModuleSyntax: false } },
  logLevel: "info",
});
