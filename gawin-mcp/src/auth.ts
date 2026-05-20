import { Request, Response, NextFunction } from "express";
import { timingSafeEqual } from "node:crypto";

const SCHEME = "Bearer ";

function constantTimeEquals(a: string, b: string): boolean {
  const ab = Buffer.from(a, "utf8");
  const bb = Buffer.from(b, "utf8");
  if (ab.length !== bb.length) return false;
  return timingSafeEqual(ab, bb);
}

export function requireBearerAuth(secret: string) {
  if (!secret) {
    throw new Error(
      "requireBearerAuth: secret is empty. Set GAWIN_MCP_SECRET before starting."
    );
  }
  return function bearerAuthMiddleware(
    req: Request,
    res: Response,
    next: NextFunction
  ) {
    const header = req.header("authorization") ?? req.header("Authorization");
    if (!header || !header.startsWith(SCHEME)) {
      res.status(401).json({ error: "unauthorized" });
      return;
    }
    const token = header.slice(SCHEME.length);
    if (!constantTimeEquals(token, secret)) {
      res.status(401).json({ error: "unauthorized" });
      return;
    }
    next();
  };
}
