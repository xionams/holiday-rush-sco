// @vitest-environment node
import { describe, expect, it } from "vitest";
import { existsSync, mkdtempSync, readFileSync, rmSync } from "node:fs";
import { createRequire } from "node:module";
import { tmpdir } from "node:os";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { UI_FILES, buildApiDocs, specFromYaml } from "./apidocs.mjs";

const here = dirname(fileURLToPath(import.meta.url));
const yamlPath = resolve(here, "../../docs/openapi.yaml");
const uiDir = dirname(createRequire(import.meta.url).resolve("swagger-ui-dist/package.json"));

describe("apidocs", () => {
  it("converts docs/openapi.yaml to openapi.json and copies Swagger UI next to it", () => {
    const out = mkdtempSync(join(tmpdir(), "apidocs-"));
    try {
      buildApiDocs({ yamlPath, outDir: out, uiDir });
      const spec = JSON.parse(readFileSync(join(out, "openapi.json"), "utf8"));
      expect(Object.keys(spec.paths).sort()).toEqual(
        ["/docs", "/health", "/issues/{issueId}", "/items/{itemId}/next-lot", "/morning", "/openapi.json"],
      );
      for (const [path, item] of Object.entries(spec.paths)) {
        expect(item.get?.operationId, path).toBeTruthy();
      }
      for (const f of UI_FILES) expect(existsSync(join(out, f)), f).toBe(true);
    } finally {
      rmSync(out, { recursive: true, force: true });
    }
  });

  it("refuses YAML that is not an OpenAPI document", () => {
    expect(() => specFromYaml("title: x\n")).toThrow(/OpenAPI/);
    expect(() => specFromYaml("openapi: [unclosed\n")).toThrow();
  });
});
