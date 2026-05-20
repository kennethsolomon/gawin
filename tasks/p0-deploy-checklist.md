# P0 Deploy Checklist — MCP Bearer Auth Rotation

> **2026-05-20 update — MCP server currently undeployed.** Railway has been
> retired. The iOS app runs in degraded mode (no `GAWIN_MCP_SECRET` set) and
> works correctly: periodic polling becomes a no-op, foreground/event-driven
> sync still hits Supabase REST directly. Skip the steps below unless you spin
> the MCP server back up on a different host. See CLAUDE.md → "Cloud
> Infrastructure" for the current architecture.

This checklist applies only when redeploying the MCP server. It makes the
server reject any request to `/mcp`, `/sync/check`, or `/sync/time` without an
`Authorization: Bearer $GAWIN_MCP_SECRET` header, and refuse to start if
`GAWIN_MCP_SECRET` is unset (fail-closed).

**Deploying the server before the iOS app has the secret will lock the app out
of sync.** Follow this checklist in order.

## 0. Generate the secret (once, locally)

```bash
openssl rand -hex 32
```

Save the output somewhere safe — you'll need it in two places.

## 1. Update local iOS Secrets.xcconfig

Edit `Gawin/Secrets.xcconfig` (gitignored — file already exists with the
Supabase keys). Append:

```
GAWIN_MCP_SECRET = <paste the secret from step 0>
```

Build the app once locally:

```bash
xcodebuild -project Gawin.xcodeproj -scheme Gawin \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro Max' build
```

Sanity-check: open the simulator app. Sync should still work because
the server isn't enforcing auth yet.

## 2. Set the secret on Railway

In the Railway dashboard for the `gawin-mcp` service:

- Variables → New variable
- Key: `GAWIN_MCP_SECRET`
- Value: the same string from step 0
- Save → Railway auto-redeploys

Wait for the redeploy to finish. If the variable is missing, the server
will refuse to start and the deploy will fail loudly — that's the safety
net working.

## 3. Verify the server is enforcing auth

From your machine (not the app):

```bash
# Should return 401
curl -i https://gawin-production.up.railway.app/sync/time

# Should return 200 with serverTime JSON
curl -i -H "Authorization: Bearer <secret>" \
  https://gawin-production.up.railway.app/sync/time

# Health endpoint stays open (Railway uses it for liveness)
curl -i https://gawin-production.up.railway.app/health
```

## 4. Verify the iOS app still syncs

- Open the app in the simulator (built in step 1).
- Pull to refresh on Inbox, or wait for the automatic sync trigger.
- Check Profile → Sync errors should be empty.

If you see "Sync failed: 401" in Profile, the iOS Secrets.xcconfig value
doesn't match the Railway value — re-check both.

## 5. Update Claude integrations

If you have the MCP server registered for Claude Co-work in Claude desktop
or claude.ai, update the configuration to include the bearer header.
Otherwise the `list_tasks`/`add_task`/etc. tools will 401.

For Claude desktop, the MCP config usually lives at:
`~/Library/Application Support/Claude/claude_desktop_config.json` — add the
header to the headers map for the gawin entry, then restart Claude.

For claude.ai web with HTTP/SSE MCP, the bearer header is set in the
integration UI when you (re)connect the MCP server.

## Rollback

If anything goes wrong:

- Unset `GAWIN_MCP_SECRET` on Railway → server will refuse to restart on the
  next deploy, but the currently-running instance keeps serving with the old
  secret. Set it back immediately if you need traffic flowing again.
- To temporarily disable auth: revert the merge of this branch and redeploy.
  The old server accepted all requests.

## Why server + iOS land in the same commit

The branch lands the iOS auth header and the server middleware together so a
git revert covers both sides. The two sides don't physically deploy together
(iOS build is local, server build is Railway), but the secret-rotation order
above keeps them in sync.

If you ever rotate the secret, do step 1 first (new iOS build with new
secret), then step 2 (Railway env var), then step 3 (verify).
