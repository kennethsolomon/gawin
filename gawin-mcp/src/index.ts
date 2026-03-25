#!/usr/bin/env node

import { McpServer } from "@modelcontextprotocol/sdk/server/mcp.js";
import { StdioServerTransport } from "@modelcontextprotocol/sdk/server/stdio.js";
import { StreamableHTTPServerTransport } from "@modelcontextprotocol/sdk/server/streamableHttp.js";
import { z } from "zod";
import { createClient, SupabaseClient } from "@supabase/supabase-js";
import express from "express";

const SUPABASE_URL = process.env.SUPABASE_URL;
const SUPABASE_KEY = process.env.SUPABASE_SERVICE_ROLE_KEY || process.env.SUPABASE_KEY;

if (!SUPABASE_URL || !SUPABASE_KEY) {
  console.error("Missing SUPABASE_URL or SUPABASE_SERVICE_ROLE_KEY environment variables");
  process.exit(1);
}

const supabase: SupabaseClient = createClient(SUPABASE_URL, SUPABASE_KEY);

const priorityLabels: Record<number, string> = {
  0: "none", 1: "low", 2: "medium", 3: "high", 4: "urgent",
};
const priorityMap: Record<string, number> = {
  none: 0, low: 1, medium: 2, high: 3, urgent: 4,
};

// MARK: - Tool Registration

function registerTools(server: McpServer) {

  server.tool(
    "list_tasks",
    "List tasks from Gawin. Filter by project, completion status, or due date.",
    {
      project: z.string().optional().describe("Filter by project name"),
      completed: z.boolean().optional().describe("Filter by completion status (default: false)"),
      overdue: z.boolean().optional().describe("Show only overdue tasks"),
      today: z.boolean().optional().describe("Show only today's tasks"),
      limit: z.number().optional().describe("Max number of tasks to return (default: 50)"),
    },
    async ({ project, completed, overdue, today, limit }) => {
      let query = supabase
        .from("tasks")
        .select("*, projects(name, color_hex, icon)")
        .order("due_date", { ascending: true, nullsFirst: false })
        .limit(limit ?? 50);

      if (completed !== undefined) {
        query = query.eq("is_completed", completed);
      } else {
        query = query.eq("is_completed", false);
      }

      if (project) {
        const { data: proj } = await supabase.from("projects").select("id").eq("name", project).single();
        if (proj) query = query.eq("project_id", proj.id);
      }

      if (overdue) {
        const startOfDay = new Date();
        startOfDay.setHours(0, 0, 0, 0);
        query = query.not("due_date", "is", null).lt("due_date", startOfDay.toISOString());
      }

      if (today) {
        const startOfDay = new Date();
        startOfDay.setHours(0, 0, 0, 0);
        const endOfDay = new Date(startOfDay);
        endOfDay.setDate(endOfDay.getDate() + 1);
        query = query
          .gte("due_date", startOfDay.toISOString())
          .lt("due_date", endOfDay.toISOString());
      }

      const { data, error } = await query;
      if (error) return { content: [{ type: "text" as const, text: `Error: ${error.message}` }] };

      const result = (data ?? []).map((t: any) => ({
        id: t.id,
        title: t.title,
        description: t.description || "",
        dueDate: t.due_date,
        priority: priorityLabels[t.priority] || "none",
        isCompleted: t.is_completed,
        isInbox: t.is_inbox,
        project: t.projects?.name || null,
        createdAt: t.created_at,
        completedAt: t.completed_at,
      }));

      return { content: [{ type: "text" as const, text: JSON.stringify(result, null, 2) }] };
    }
  );

  server.tool(
    "add_task",
    "Add a new task to Gawin",
    {
      title: z.string().describe("Task title"),
      description: z.string().optional().describe("Task description"),
      dueDate: z.string().optional().describe("Due date in ISO 8601 format (e.g. 2026-03-25)"),
      priority: z.enum(["none", "low", "medium", "high", "urgent"]).optional(),
      project: z.string().optional().describe("Project name to assign to"),
    },
    async ({ title, description, dueDate, priority, project }) => {
      let projectId: string | null = null;
      let isInbox = true;

      if (project) {
        const { data: proj } = await supabase.from("projects").select("id").eq("name", project).single();
        if (proj) { projectId = proj.id; isInbox = false; }
      }

      const { data, error } = await supabase.from("tasks").insert({
        title,
        description: description ?? "",
        due_date: dueDate ? new Date(dueDate.includes("T") ? dueDate : dueDate + "T00:00:00Z").toISOString() : null,
        priority: priorityMap[priority ?? "none"] ?? 0,
        project_id: projectId,
        is_inbox: isInbox,
      }).select("id").single();

      if (error) return { content: [{ type: "text" as const, text: `Error: ${error.message}` }] };
      return { content: [{ type: "text" as const, text: `Task "${title}" added (id: ${data.id})` }] };
    }
  );

  server.tool(
    "complete_task",
    "Mark a task as complete",
    { id: z.string().describe("Task UUID") },
    async ({ id }) => {
      const { error } = await supabase.from("tasks").update({
        is_completed: true,
        completed_at: new Date().toISOString(),
      }).eq("id", id);

      if (error) return { content: [{ type: "text" as const, text: `Error: ${error.message}` }] };
      return { content: [{ type: "text" as const, text: `Task ${id} marked complete` }] };
    }
  );

  server.tool(
    "uncomplete_task",
    "Mark a completed task as incomplete",
    { id: z.string().describe("Task UUID") },
    async ({ id }) => {
      const { error } = await supabase.from("tasks").update({
        is_completed: false,
        completed_at: null,
      }).eq("id", id);

      if (error) return { content: [{ type: "text" as const, text: `Error: ${error.message}` }] };
      return { content: [{ type: "text" as const, text: `Task ${id} marked incomplete` }] };
    }
  );

  server.tool(
    "delete_task",
    "Delete a task permanently",
    { id: z.string().describe("Task UUID") },
    async ({ id }) => {
      const { error } = await supabase.from("tasks").delete().eq("id", id);
      if (error) return { content: [{ type: "text" as const, text: `Error: ${error.message}` }] };
      return { content: [{ type: "text" as const, text: `Task ${id} deleted` }] };
    }
  );

  server.tool(
    "update_task",
    "Update a task's properties",
    {
      id: z.string().describe("Task UUID"),
      title: z.string().optional(),
      description: z.string().optional(),
      dueDate: z.string().nullable().optional().describe("ISO 8601 date or null to clear"),
      priority: z.enum(["none", "low", "medium", "high", "urgent"]).optional(),
      project: z.string().nullable().optional().describe("Project name or null for inbox"),
    },
    async ({ id, title, description, dueDate, priority, project }) => {
      const updates: Record<string, any> = {};

      if (title !== undefined) updates.title = title;
      if (description !== undefined) updates.description = description;
      if (dueDate !== undefined) {
        updates.due_date = dueDate ? new Date(dueDate.includes("T") ? dueDate : dueDate + "T00:00:00Z").toISOString() : null;
      }
      if (priority !== undefined) updates.priority = priorityMap[priority] ?? 0;
      if (project !== undefined) {
        if (project === null) {
          updates.project_id = null;
          updates.is_inbox = true;
        } else {
          const { data: proj } = await supabase.from("projects").select("id").eq("name", project).single();
          if (proj) { updates.project_id = proj.id; updates.is_inbox = false; }
        }
      }

      if (Object.keys(updates).length === 0) {
        return { content: [{ type: "text" as const, text: "No updates provided" }] };
      }

      const { error } = await supabase.from("tasks").update(updates).eq("id", id);
      if (error) return { content: [{ type: "text" as const, text: `Error: ${error.message}` }] };
      return { content: [{ type: "text" as const, text: `Task ${id} updated` }] };
    }
  );

  server.tool(
    "list_projects",
    "List all projects in Gawin",
    {},
    async () => {
      const { data: projects, error } = await supabase
        .from("projects")
        .select("*")
        .order("sort_order");

      if (error) return { content: [{ type: "text" as const, text: `Error: ${error.message}` }] };

      const result = [];
      for (const p of projects ?? []) {
        const { count } = await supabase
          .from("tasks")
          .select("*", { count: "exact", head: true })
          .eq("project_id", p.id)
          .eq("is_completed", false);

        result.push({
          id: p.id,
          name: p.name,
          colorHex: p.color_hex,
          icon: p.icon,
          isFavorite: p.is_favorite,
          activeTaskCount: count ?? 0,
        });
      }

      return { content: [{ type: "text" as const, text: JSON.stringify(result, null, 2) }] };
    }
  );

  server.tool(
    "list_labels",
    "List all labels in Gawin",
    {},
    async () => {
      const { data, error } = await supabase.from("labels").select("*").order("name");
      if (error) return { content: [{ type: "text" as const, text: `Error: ${error.message}` }] };

      const result = (data ?? []).map((l: any) => ({
        id: l.id,
        name: l.name,
        colorHex: l.color_hex,
        isFavorite: l.is_favorite,
      }));

      return { content: [{ type: "text" as const, text: JSON.stringify(result, null, 2) }] };
    }
  );

  server.tool(
    "get_summary",
    "Get a summary of tasks — counts for inbox, today, overdue, and by project",
    {},
    async () => {
      const startOfDay = new Date();
      startOfDay.setHours(0, 0, 0, 0);
      const endOfDay = new Date(startOfDay);
      endOfDay.setDate(endOfDay.getDate() + 1);

      const [inbox, todayRes, overdueRes, totalActive, totalCompleted] = await Promise.all([
        supabase.from("tasks").select("*", { count: "exact", head: true }).eq("is_inbox", true).eq("is_completed", false),
        supabase.from("tasks").select("*", { count: "exact", head: true }).eq("is_completed", false).gte("due_date", startOfDay.toISOString()).lt("due_date", endOfDay.toISOString()),
        supabase.from("tasks").select("*", { count: "exact", head: true }).eq("is_completed", false).not("due_date", "is", null).lt("due_date", startOfDay.toISOString()),
        supabase.from("tasks").select("*", { count: "exact", head: true }).eq("is_completed", false),
        supabase.from("tasks").select("*", { count: "exact", head: true }).eq("is_completed", true),
      ]);

      const { data: projects } = await supabase.from("projects").select("id, name");
      const byProject = [];
      for (const p of projects ?? []) {
        const { count } = await supabase.from("tasks").select("*", { count: "exact", head: true }).eq("project_id", p.id).eq("is_completed", false);
        if ((count ?? 0) > 0) byProject.push({ project: p.name, count: count ?? 0 });
      }
      const { count: inboxOrphan } = await supabase.from("tasks").select("*", { count: "exact", head: true }).is("project_id", null).eq("is_completed", false);
      if ((inboxOrphan ?? 0) > 0) byProject.unshift({ project: "Inbox", count: inboxOrphan ?? 0 });

      byProject.sort((a, b) => b.count - a.count);

      const summary = {
        inbox: inbox.count ?? 0,
        today: todayRes.count ?? 0,
        overdue: overdueRes.count ?? 0,
        totalActive: totalActive.count ?? 0,
        totalCompleted: totalCompleted.count ?? 0,
        byProject,
      };

      return { content: [{ type: "text" as const, text: JSON.stringify(summary, null, 2) }] };
    }
  );
}

// MARK: - Start

async function main() {
  const mode = process.env.MCP_TRANSPORT || "stdio";

  if (mode === "http") {
    const app = express();
    const port = parseInt(process.env.PORT || "3000", 10);

    const API_TOKEN = process.env.MCP_API_TOKEN;

    app.get("/health", (_req, res) => {
      res.json({ status: "ok", server: "gawin-mcp" });
    });

    const transports = new Map<string, StreamableHTTPServerTransport>();

    app.all("/mcp", express.json(), async (req, res) => {
      if (API_TOKEN) {
        const auth = req.headers["authorization"];
        if (auth !== `Bearer ${API_TOKEN}`) {
          res.status(401).json({ error: "Unauthorized" });
          return;
        }
      }
      const sessionId = req.headers["mcp-session-id"] as string | undefined;

      if (req.method === "GET") {
        const transport = sessionId ? transports.get(sessionId) : undefined;
        if (!transport) {
          res.status(400).json({ error: "No session. Send POST first." });
          return;
        }
        await transport.handleRequest(req, res, req.body);
        return;
      }

      if (req.method === "POST") {
        if (sessionId && transports.has(sessionId)) {
          await transports.get(sessionId)!.handleRequest(req, res);
          return;
        }

        const transport = new StreamableHTTPServerTransport({
          sessionIdGenerator: () => crypto.randomUUID(),
          onsessioninitialized: (id) => {
            transports.set(id, transport);
          },
        });

        transport.onclose = () => {
          const id = [...transports.entries()].find(([, t]) => t === transport)?.[0];
          if (id) transports.delete(id);
        };

        const mcpInstance = new McpServer({ name: "gawin", version: "1.0.0" });
        registerTools(mcpInstance);
        await mcpInstance.connect(transport);
        await transport.handleRequest(req, res, req.body);
        return;
      }

      if (req.method === "DELETE") {
        if (sessionId && transports.has(sessionId)) {
          await transports.get(sessionId)!.handleRequest(req, res);
          transports.delete(sessionId);
          return;
        }
        res.status(400).json({ error: "No session to close." });
        return;
      }

      res.status(405).json({ error: "Method not allowed" });
    });

    app.listen(port, () => {
      console.log(`Gawin MCP server running on http://0.0.0.0:${port}/mcp`);
    });
  } else {
    const server = new McpServer({ name: "gawin", version: "1.0.0" });
    registerTools(server);
    const transport = new StdioServerTransport();
    await server.connect(transport);
  }
}

main().catch(console.error);
