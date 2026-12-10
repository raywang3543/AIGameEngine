import { defineConfig } from "@playwright/test";
export default defineConfig({
  testDir: "e2e",
  use: { baseURL: "http://localhost:7003/", launchOptions: { args: ["--autoplay-policy=no-user-gesture-required"] } },
  webServer: { command: "node scripts/serve.ts site 7003", url: "http://localhost:7003/", reuseExistingServer: !process.env.CI },
});
