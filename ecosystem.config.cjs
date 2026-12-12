const apps = [
  {
    name: "api",
    script: "node_modules/.bin/tsx",
    args: "server.ts",
  },
  {
    name: "mcp",
    script: "node_modules/.bin/tsx",
    args: "mcp.ts",
  },
];

// MCP Inspector csak INSPECTOR=on esetén, auth-tal (a session token a konténer logjában).
// Induláskor tölti le az npx: nincs az image-ben (a függőségei, pl. a TypeScript, nagyok és sebezhetők).
if (process.env.INSPECTOR === "on") {
  apps.push({
    name: "inspector",
    script: "npx",
    args: "-y @modelcontextprotocol/inspector",
    env: {
      HOST: "0.0.0.0",
      PORT: "6274",
    },
  });
}

module.exports = { apps };
