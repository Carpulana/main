---
name: agents-sdk
description: Build, debug, or review Cloudflare Agents SDK apps (Agent class, state, scheduling, MCP server/client, workflows). Prefer retrieval from developers.cloudflare.com/agents over pre-training.
---

# Cloudflare Agents SDK

Your knowledge of the Agents SDK may be outdated. **Prefer retrieval over pre-training** for any Agents SDK task.

## Retrieval Sources
Cloudflare docs: https://developers.cloudflare.com/agents/index.md
- Quick start: https://developers.cloudflare.com/agents/getting-started/quick-start/index.md
- Add to existing project: https://developers.cloudflare.com/agents/getting-started/add-to-existing-project/index.md
- Configuration: https://developers.cloudflare.com/agents/runtime/operations/configuration/index.md
- Agents API: https://developers.cloudflare.com/agents/runtime/agents-api/index.md
- State: https://developers.cloudflare.com/agents/runtime/lifecycle/state/index.md
- Routing: https://developers.cloudflare.com/agents/runtime/communication/routing/index.md
- Callable methods: https://developers.cloudflare.com/agents/runtime/lifecycle/callable-methods/index.md
- Schedule tasks: https://developers.cloudflare.com/agents/runtime/execution/schedule-tasks/index.md
- Workflows: https://developers.cloudflare.com/agents/runtime/execution/run-workflows/index.md
- WebSockets: https://developers.cloudflare.com/agents/runtime/communication/websockets/index.md
- MCP client: https://developers.cloudflare.com/agents/model-context-protocol/apis/client-api/index.md
- MCP server (createMcpHandler): https://developers.cloudflare.com/agents/model-context-protocol/apis/handler-api/index.md
- MCP transports: https://developers.cloudflare.com/agents/model-context-protocol/protocol/transport/index.md
- Securing MCP (OAuth): https://developers.cloudflare.com/agents/model-context-protocol/guides/securing-mcp-server/index.md
- Human-in-the-loop: https://developers.cloudflare.com/agents/concepts/agentic-patterns/human-in-the-loop/index.md
- Durable execution: https://developers.cloudflare.com/agents/runtime/execution/durable-execution/index.md
- Queue: https://developers.cloudflare.com/agents/runtime/execution/queue-tasks/index.md
- Retries: https://developers.cloudflare.com/agents/runtime/execution/retries/index.md
- Observability: https://developers.cloudflare.com/agents/runtime/operations/observability/index.md
- Webhooks: https://developers.cloudflare.com/agents/communication-channels/webhooks/index.md
- Cross-domain auth: https://developers.cloudflare.com/agents/runtime/operations/cross-domain-authentication/index.md

## Capabilities
Persistent state (SQLite, setState), @callable RPC, scheduling (schedule, scheduleEvery, cron), AgentWorkflow, runFiber/stash, queue(), this.retry(), MCP (createMcpHandler, client), email, AIChatAgent streaming, saveMessages/waitUntilStable, useAgent/useAgentChat, diagnostics_channel observability, push notifications, webhooks.

## FIRST: Verify Installation
`npm ls agents` – if missing: `npm install agents` (chat: `npm install agents @cloudflare/ai-chat ai @ai-sdk/react`).

## Wrangler Configuration
```jsonc
{
  "compatibility_flags": ["nodejs_compat"],
  "durable_objects": { "bindings": [{ "name": "MyAgent", "class_name": "MyAgent" }] },
  "migrations": [{ "tag": "v1", "new_sqlite_classes": ["MyAgent"] }]
}
```
Gotchas: Do NOT enable `experimentalDecorators` (breaks @callable). Never edit old migrations, always add new tags. Each agent class needs its own DO binding + migration. Add `"ai": { "binding": "AI" }` for Workers AI.

## Agent Class
```typescript
import { Agent, routeAgentRequest, callable } from "agents";
type State = { count: number };
export class Counter extends Agent<Env, State> {
  initialState = { count: 0 };
  validateStateChange(nextState: State) { if (nextState.count < 0) throw new Error("Count cannot be negative"); }
  @callable() increment() { this.setState({ count: this.state.count + 1 }); return this.state.count; }
}
export default { fetch: (req, env) => routeAgentRequest(req, env) ?? new Response("Not found", { status: 404 }) };
```

## Routing
`/agents/{agent-name}/{instance-name}`; custom: `getAgentByName(env.MyAgent, "id")` then `agent.fetch(request)`.

## Core APIs
state: this.state / this.setState; SQL: this.sql`...`; schedule: this.schedule(60,"task",p) / this.schedule("0 * * * *","task",p) / this.scheduleEvery(30,"poll"); RPC: @callable(), streaming @callable({streaming:true}); workflow: this.runWorkflow(name, params); fiber: this.runFiber(name, fn); queue: this.queue(handler, payload); retry: this.retry(fn,{maxAttempts:5}); broadcast: this.broadcast(msg); connections: this.getConnections(tag?).
