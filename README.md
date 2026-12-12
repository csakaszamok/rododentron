# rododentron (pleda)

A file-based HTTP API server in TypeScript. Every route is a file: the server loads it, reloads it when it changes, and builds an OpenAPI spec from it. Every route is also an MCP tool (Streamable HTTP, `/mcp`).

**End users:** see [USAGE.md](USAGE.md). All you need is Docker and a `routes/` folder.

---

## Developer quick start

```bash
npm install
npm start          # HTTP API → http://localhost:3000, MCP → http://localhost:3000/mcp
npm run mcp        # standalone MCP server → http://localhost:3001/mcp (+ the old /sse)
```

With Docker:

```bash
docker compose up --build
# HTTP API → http://localhost:8081
# MCP      → http://localhost:8081/mcp and http://localhost:8082/mcp
# MCP Inspector → http://localhost:6274 (only with INSPECTOR=on)
```

## Adding an endpoint

Make a folder under `routes/` with one file per method (`GET.ts`, `POST.ts`, `PUT.ts`, `PATCH.ts`, `DELETE.ts`). A `[name]` folder is a path parameter:

```
routes/
  items/
    GET.ts           → GET /items
    POST.ts          → POST /items
    [id]/
      GET.ts         → GET /items/{id}
      DELETE.ts      → DELETE /items/{id}
```

**A minimal route:**

```ts
export const openapi = {
  summary: "Short description",
};

export default async (req: Request): Promise<Response> => {
  return Response.json({ ok: true });
};
```

**With query parameters:**

```ts
export const openapi = {
  summary: "Greeting",
  parameters: [
    {
      name: "name",
      in: "query",
      schema: { type: "string" },
      description: "Who to greet",
      required: false,
    },
  ],
};

export default async (req: Request) => {
  const name = new URL(req.url).searchParams.get("name") ?? "World";
  return new Response(`Hello, ${name}!`);
};
```

**With a JSON request body:**

```ts
export const openapi = {
  summary: "Create an item",
  requestBody: {
    required: true,
    content: {
      "application/json": {
        schema: {
          type: "object",
          required: ["name"],
          properties: {
            name: { type: "string" },
            count: { type: "number" },
          },
        },
      },
    },
  },
};

export default async (req: Request) => Response.json(await req.json(), { status: 201 });
```

**The old style (`handler.ts`)** still works; a `GET.ts` in the same folder takes precedence:

```ts
import type { IncomingMessage, ServerResponse } from "node:http";

export const openapi = { summary: "Short description" };

export function handle(_req: IncomingMessage, res: ServerResponse) {
  res.writeHead(200, { "Content-Type": "text/plain" }).end("OK");
}
```

Routes update without a restart: on every request the server checks the file's modification time (cached), and loads it again when it changed.

A URL path that matches no route gets 404; no module is ever loaded from outside `routes/`.

## OpenAPI / Swagger

Every route shows up here:

- **Swagger UI:** `http://localhost:3000/swagger`
- **JSON spec:** `http://localhost:3000/swagger.json`

It is built from each route's `openapi` export: `summary`, `description`, `parameters`, `requestBody`, `responses` and `tags` (as in OpenAPI 3.0). `openapi.method` overrides the method the file name gives.

## MCP

Every route is an MCP tool. `mcp-core.ts` makes them from the same `routes/` folder and `openapi` exports the Swagger spec comes from. Transport: **Streamable HTTP** (stateless), at `/mcp`:

- `http://localhost:3000/mcp`: on the HTTP API's port (`MCP=off` turns it off)
- `http://localhost:3001/mcp`: on the standalone `mcp.ts` server, which also keeps the old SSE (`/sse` + `/message`) for older clients

Both check `TOKEN` as the API does.

**Tool name:** `openapi.mcp.name` → `openapi.operationId` → `<method>_<segments>`, where `[x]` → `by_x`:

| Route                          | MCP tool name                 |
|--------------------------------|-------------------------------|
| `GET /items`                   | `get_items`                   |
| `POST /items`                  | `post_items`                  |
| `GET /items/[id]`              | `get_items_by_id`             |
| `GET /sandboxes/[name]/logs`   | `get_sandboxes_by_name_logs`  |

A name that clashes with another, or is longer than 64 characters, is shortened and gets a short hash at the end.

**Parameters** (the tool's `inputSchema` is a flat object):
- path parameters (`[x]`): required strings;
- the `in: "query"` entries of `openapi.parameters`;
- the `properties` of the JSON `requestBody` schema, with its `required` list (the schema's other keys, such as `pattern`, `enum` or `default`, are kept as they are). When a body field's name clashes with a path or query parameter, the whole body goes under one `body` object parameter;
- a body that is not JSON (`text/plain`, say) → a `body` string parameter.

**Annotations:** GET → `readOnlyHint`, DELETE → `destructiveHint`.

**Leaving a route out, naming a tool:**

```ts
export const openapi = { summary: "Internal endpoint", mcp: false };        // not a tool (still on HTTP and in Swagger)
export const openapi = { summary: "List things", mcp: { name: "list_things" } };
```

**Calls:** a tool calls its route directly (no HTTP), with the right method, path, query and JSON body. The MCP request's `Authorization` header is passed on to the route, so the route's own auth works too. A JSON or text response comes back as text (cut at 100,000 bytes); for other content only its type and size. HTTP ≥ 400 → `isError: true`.

**In another server** (for example the `server.ts` of an image built on this one):

```ts
import { createMcpHandler, listMcpTools } from "./mcp-core.ts";

const mcp = createMcpHandler({
  name: "p9m",
  forwardHeaders: ["authorization", "x-user"],   // default: ["authorization"]
  include: (r) => r.openapi.mcp !== false && !r.path.startsWith("/internal"),
  maxResponseBytes: 50_000,
});

// after your own auth; (req: Request) => Promise<Response>
if (url.pathname === "/mcp") return mcp(request);
```

Options: `routesDir` (default `./routes`), `name`, `version`, `forwardHeaders`, `include(route)` (with `route.method`, `route.path` in OpenAPI form such as `/items/{id}`, and `route.openapi`), `maxResponseBytes`. `listMcpTools(opts)` returns the same tool list.

**MCP Inspector** (to try the tools in a browser): starts only with `INSPECTOR=on`, at `http://localhost:6274`. It runs with auth; the sign-in link (with its session token) is in the container's log (`docker logs`). Since 0.5.0 it is not in the image: `npx` downloads it at start, so it needs internet access and the first start is slower.

Example routes and an acceptance test: [examples/mcp-demo/](examples/mcp-demo/).

## Authentication

When the `TOKEN` environment variable is set, every request needs it (`/mcp` too):

```bash
# Bearer header
curl -H "Authorization: Bearer abc123" http://localhost:3000/hello

# or as a query parameter
curl http://localhost:3000/hello?token=abc123
```

Swagger UI's "Authorize" button takes it too. Without `TOKEN` there is no auth.

## Environment variables

| Variable       | Effect |
|----------------|--------|
| `TOKEN`        | Bearer token for the API and MCP; without it, no auth |
| `MCP=off`      | turns off `/mcp` on port 3000 |
| `INSPECTOR=on` | starts the MCP Inspector (with auth) |
| `API_TITLE`    | the Swagger spec's title |

## Docker socket

`routes/docker/handler.ts` and `routes/whoami/create/handler.ts` use the Docker socket (`/var/run/docker.sock`). Docker Compose mounts it; when running locally, make the socket reachable yourself.

## Ports

| Port (host) | Port (container) | Service                               |
|-------------|------------------|---------------------------------------|
| 8081        | 3000             | HTTP API + MCP (`/mcp`)               |
| 8082        | 3001             | MCP (`/mcp`, the old `/sse`)          |
| 6274        | 6274             | MCP Inspector UI (`INSPECTOR=on`)     |
| 6277        | 6277             | MCP Inspector proxy (`INSPECTOR=on`)  |

## Releases

The image is `ghcr.io/csakaszamok/rododentron:<version>`, published by GitHub Actions ([.github/workflows/release.yml](.github/workflows/release.yml)):

```bash
echo 0.5.1 > VERSION           # bump the version, commit, push
git tag v0.5.1                 # the tag must match VERSION
git push origin v0.5.1
```

A released version cannot be overwritten. The earlier `csakaszamok/rododentron` images on Docker Hub are still there, unchanged; `upload-docker.sh` is deprecated.

Every pull request and push to `main` builds the image, starts it, and runs Trivy on it ([.github/workflows/build.yml](.github/workflows/build.yml)).

## Layout

```
routes/
  <path>/
    GET.ts, POST.ts…   ← default(req) + openapi export
    handler.ts         ← old style: handle(req, res) + openapi export
server.ts            ← HTTP API server + /mcp (3000)
mcp-core.ts          ← routes → MCP tools (createMcpHandler, listMcpTools)
mcp.ts               ← standalone MCP server: /mcp + the old /sse (3001)
ecosystem.config.cjs ← pm2 config (in Docker)
examples/mcp-demo/   ← example routes + MCP acceptance test
.github/workflows/release.yml ← on a v* tag: ghcr.io/csakaszamok/rododentron:<version>
.github/workflows/build.yml   ← on every PR: build, start, Trivy
Dockerfile
docker-compose.yml
```
