# MCPKit — MCP Server Framework for iOS

## The Gap

MCP (Model Context Protocol) is exploding in 2026. Every AI tool speaks MCP. But building an MCP server inside an iOS app is manual, tedious, and undocumented. Existing Swift MCP work is scattered:
- SwiftLens = MCP for code understanding (IDE use case)
- mobile-mcp = device automation from outside
- Various blog posts = bare-bones JSON-RPC clients

**Nobody has built a drop-in Swift Package that lets iOS apps expose native capabilities as MCP tools with zero boilerplate.**

## The Idea

**MCPKit**: A Swift Package using Swift macros to auto-generate MCP server + tool registrations from annotated Swift protocols.

```swift
@MCPServer
protocol HealthTools {
    @MCPTool(description: "Get user's step count for a date range")
    func getSteps(from: Date, to: Date) async throws -> StepData
    
    @MCPTool(description: "Get user's heart rate readings")
    func getHeartRate(from: Date, to: Date) async throws -> [HeartReading]
}
```

The `@MCPServer` macro generates:
- JSON-RPC 2.0 transport (stdio + HTTP/SSE)
- Tool discovery (`tools/list` response)
- Input schema from Swift types (automatic JSON Schema generation)
- Error handling + timeout management

## Pre-Built Tool Packs

Ship with optional modules for common iOS APIs:
- `MCPKit.Health` — HealthKit (steps, heart rate, sleep, workouts)
- `MCPKit.Location` — CoreLocation (current location, geofencing)
- `MCPKit.Photos` — PhotoKit (search, metadata, albums)
- `MCPKit.Calendar` — EventKit (events, reminders)
- `MCPKit.Contacts` — Contacts framework
- `MCPKit.Device` — Battery, connectivity, screen state

## Why This Wins

1. **First-mover**: No Swift Package does this today
2. **Zero-boilerplate**: Macros eliminate manual JSON-RPC wiring
3. **Apple-aligned**: Uses native frameworks, on-device processing, privacy-first
4. **WWDC timing**: If Apple pushes MCP support in Xcode/Foundation Models at WWDC 2026, we're the existing ecosystem
5. **Monetization**: Core open-source → Pro tool packs (enterprise APIs, analytics, custom transports) → consulting

## Strategic Fit

- **Complements AgentKit**: AgentKit = on-device agent runtime, MCPKit = how agents connect to iOS capabilities
- **Complements CoreAI Migration Kit**: Both target iOS devs adopting AI, same audience
- **Content angle**: "Your iOS app should be an MCP server" — provocative, educational, buildable into a thread series

## Competition Risk

- Apple could ship native MCP support at WWDC 2026 → mitigated by being the established community package
- Someone could beat us to market → speed matters, prototype NOW

## MVP Scope

1. `@MCPTool` macro for function-level tool registration
2. `MCPServer` class with stdio transport
3. One pre-built tool pack (Health or Location)
4. README + example app
5. Ship on GitHub as open source under NOCTA DEV
