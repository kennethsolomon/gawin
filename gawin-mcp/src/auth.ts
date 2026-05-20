import { Request, Response, NextFunction } from "express";
import { timingSafeEqual } from "node:crypto";

const SCHEME = "Bearer ";

function constantTimeEquals(a: string, b: string): boolean {
  // Pad both sides to the same length so timingSafeEqual can run on equal-length
  // buffers without leaking length info via an early return. The final equality
  // check on the original lengths is cheap and runs regardless of contents.
  const ab = Buffer.from(a, "utf8");
  const bb = Buffer.from(b, "utf8");
  const n = Math.max(ab.length, bb.length, 1);
  const ap = Buffer.alloc(n);
  const bp = Buffer.alloc(n);
  ab.copy(ap);
  bb.copy(bp);
  const contentMatch = timingSafeEqual(ap, bp);
  return contentMatch && ab.length === bb.length;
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
    const header = req.header("authorization");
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
