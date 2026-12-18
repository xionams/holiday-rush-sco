// Interactive API docs (Community Idea DPI-I-767), run after `vite build`:
// - docs/openapi.yaml, the one source of the API reference, becomes dist/apidocs/openapi.json, which
//   HolidayRush.API.v1 serves at /api/holidayrush/v1/openapi.json;
// - Swagger UI's static files (swagger-ui-dist, pinned in package.json) are copied to dist/apidocs/, served by IRIS
//   as /sam/apidocs/ and loaded by the page at /api/holidayrush/v1/docs. No CDN: the docs work offline.
import { copyFileSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { createRequire } from "node:module";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { parse } from "yaml";

export const UI_FILES = ["swagger-ui-bundle.js", "swagger-ui.css", "LICENSE", "NOTICE"];

/** Parses the OpenAPI YAML; throws on a YAML error or a document without openapi and paths. */
export function specFromYaml(text) {
  const spec = parse(text, { prettyErrors: true });
  if (!spec || typeof spec.openapi !== "string" || typeof spec.paths !== "object") {
    throw new Error("not an OpenAPI document (needs openapi and paths)");
  }
  return spec;
}

export function buildApiDocs({ yamlPath, outDir, uiDir }) {
  const spec = specFromYaml(readFileSync(yamlPath, "utf8"));
  mkdirSync(outDir, { recursive: true });
  writeFileSync(join(outDir, "openapi.json"), JSON.stringify(spec, null, 2) + "\n");
  for (const f of UI_FILES) copyFileSync(join(uiDir, f), join(outDir, f));
  return spec;
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const web = resolve(dirname(fileURLToPath(import.meta.url)), "..");
  const uiDir = dirname(createRequire(import.meta.url).resolve("swagger-ui-dist/package.json"));
  const spec = buildApiDocs({
    yamlPath: resolve(web, "../docs/openapi.yaml"),
    outDir: join(web, "dist/apidocs"),
    uiDir,
  });
  console.log(`apidocs: openapi.json (${Object.keys(spec.paths).length} paths) and Swagger UI in dist/apidocs/`);
}
