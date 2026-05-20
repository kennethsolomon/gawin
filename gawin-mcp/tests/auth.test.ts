import { describe, it, expect, vi } from "vitest";
import type { Request, Response, NextFunction } from "express";
import { requireBearerAuth } from "../src/auth.js";

function makeReq(authHeader?: string): Request {
  return {
    header(name: string) {
      if (name.toLowerCase() === "authorization") return authHeader;
      return undefined;
    },
  } as unknown as Request;
}

function makeRes() {
  const res: Partial<Response> & { _status?: number; _body?: unknown } = {};
  res.status = vi.fn((code: number) => {
    res._status = code;
    return res as Response;
  }) as Response["status"];
  res.json = vi.fn((body: unknown) => {
    res._body = body;
    return res as Response;
  }) as Response["json"];
  return res as Response & { _status?: number; _body?: unknown };
}

describe("requireBearerAuth", () => {
  const secret = "test-secret-value-1234567890";

  it("throws at construction when secret is empty (fail-closed)", () => {
    expect(() => requireBearerAuth("")).toThrow(/secret is empty/);
  });

  it("rejects requests without an Authorization header (401)", () => {
    const mw = requireBearerAuth(secret);
    const req = makeReq(undefined);
    const res = makeRes();
    const next = vi.fn() as unknown as NextFunction;
    mw(req, res, next);
    expect(res._status).toBe(401);
    expect(next).not.toHaveBeenCalled();
  });

  it("rejects requests with the wrong scheme (Basic) (401)", () => {
    const mw = requireBearerAuth(secret);
    const req = makeReq("Basic abc123");
    const res = makeRes();
    const next = vi.fn() as unknown as NextFunction;
    mw(req, res, next);
    expect(res._status).toBe(401);
    expect(next).not.toHaveBeenCalled();
  });

  it("rejects requests with the wrong secret (401)", () => {
    const mw = requireBearerAuth(secret);
    const req = makeReq("Bearer wrong-secret");
    const res = makeRes();
    const next = vi.fn() as unknown as NextFunction;
    mw(req, res, next);
    expect(res._status).toBe(401);
    expect(next).not.toHaveBeenCalled();
  });

  it("rejects empty bearer token (401)", () => {
    const mw = requireBearerAuth(secret);
    const req = makeReq("Bearer ");
    const res = makeRes();
    const next = vi.fn() as unknown as NextFunction;
    mw(req, res, next);
    expect(res._status).toBe(401);
    expect(next).not.toHaveBeenCalled();
  });

  it("calls next() with a valid bearer token (200 path)", () => {
    const mw = requireBearerAuth(secret);
    const req = makeReq(`Bearer ${secret}`);
    const res = makeRes();
    const next = vi.fn() as unknown as NextFunction;
    mw(req, res, next);
    expect(next).toHaveBeenCalledTimes(1);
    expect(res._status).toBeUndefined();
  });

  it("accepts lowercase 'authorization' header", () => {
    const mw = requireBearerAuth(secret);
    const req = {
      header(name: string) {
        if (name === "authorization") return `Bearer ${secret}`;
        return undefined;
      },
    } as unknown as Request;
    const res = makeRes();
    const next = vi.fn() as unknown as NextFunction;
    mw(req, res, next);
    expect(next).toHaveBeenCalledTimes(1);
  });
});
