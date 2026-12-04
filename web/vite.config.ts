/// <reference types="vitest/config" />
import { defineConfig } from "vite";
import react from "@vitejs/plugin-react";

// Served by IRIS as the static web application /sam/; the API is on the same origin.
export default defineConfig({
  base: "/sam/",
  plugins: [react()],
  build: { outDir: "dist", sourcemap: false },
  test: { environment: "jsdom" },
});
