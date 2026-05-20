import express from "express";
import { StreamableHTTPServerTransport } from "@modelcontextprotocol/sdk/server/streamableHttp.js";
import { createClient } from "@supabase/supabase-js";
import { createServer } from "./server.js";
import { requireBearerAuth } from "./auth.js";

const SUPABASE_URL = process.env.SUPABASE_URL!;
const SUPABASE_KEY = process.env.SUPABASE_SERVICE_ROLE_KEY || process.env.SUPABASE_KEY!;
const GAWIN_USER_ID = process.env.GAWIN_USER_ID!;
const GAWIN_MCP_SECRET = process.env.GAWIN_MCP_SECRET ?? "";

if (!GAWIN_MCP_SECRET) {
  process.stderr.write(
    "FATAL: GAWIN_MCP_SECRET is not set. Refusing to start — endpoints would be publicly accessible.\n"
  );
  process.exit(1);
}

const supabase = createClient(SUPABASE_URL, SUPABASE_KEY);
const bearerAuth = requireBearerAuth(GAWIN_MCP_SECRET);

const app = express();
app.use(express.json());

app.get("/health", (_req, res) => {
  res.json({ ok: true, service: "gawin-mcp" });
});

// Lightweight sync check — returns whether any records changed since `since` timestamp
// Also returns server time for clock-skew-safe sync cursor
app.get("/sync/check", bearerAuth, async (req, res) => {
  try {
    const since = req.query.since as string | undefined;
    const serverTime = new Date().toISOString();

    if (!since) {
      // No cursor — assume changes exist (first sync)
      return res.json({ hasChanges: true, serverTime });
    }

    // Check each table for records updated after `since` for this user
    const tables = ["tasks", "projects", "labels", "subtasks"];
    let hasChanges = false;

    for (const table of tables) {
      const { count } = await supabase
        .from(table)
        .select("*", { count: "exact", head: true })
        .eq("user_id", GAWIN_USER_ID)
        .gt("updated_at", since);

      if ((count ?? 0) > 0) {
        hasChanges = true;
        break;
      }
    }

    res.json({ hasChanges, serverTime });
  } catch (error) {
    const msg = error instanceof Error ? error.message : String(error);
    process.stderr.write(`sync/check failed: ${msg}\n`);
    const serverTime = new Date().toISOString();
    res.status(500).json({ error: "sync check failed", hasChanges: true, serverTime });
  }
});

// Server time endpoint — for initial sync cursor
app.get("/sync/time", bearerAuth, (_req, res) => {
  res.json({ serverTime: new Date().toISOString() });
});

app.all("/mcp", bearerAuth, async (req, res) => {
  try {
    const server = createServer();
    const transport = new StreamableHTTPServerTransport({
      sessionIdGenerator: undefined,
    });
    await server.connect(transport);
    await transport.handleRequest(req, res, req.body);
    res.on("finish", () => server.close());
  } catch (error) {
    const msg = error instanceof Error ? error.message : String(error);
    process.stderr.write(`mcp handler failed: ${msg}\n`);
    if (!res.headersSent) {
      res.status(500).json({ error: "internal error" });
    }
  }
});

const PORT = Number(process.env.PORT ?? 3000);
app.listen(PORT, () => {
  process.stdout.write(`Gawin MCP server running on port ${PORT}\n`);
});
