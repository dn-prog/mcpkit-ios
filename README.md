# MCPKit 🔌

**Turn your iOS app into an MCP server in 3 lines of code.**

MCPKit is a Swift Package that lets iOS, macOS, and visionOS apps expose native capabilities as [MCP (Model Context Protocol)](https://modelcontextprotocol.io) tools — so any AI assistant can use your app's data and features.

## Why?

Every AI tool in 2026 speaks MCP. Claude, GPT, Codex, Gemini — they all discover and call tools via MCP. But wiring up an MCP server in Swift is manual JSON-RPC plumbing.

MCPKit eliminates the boilerplate. Annotate your functions, get an MCP server.

## Quick Start

```swift
import MCPKit
import MCPKitHealth
import HealthKit

let server = MCPServer(name: "MyHealthApp", version: "1.0.0")
let store = HKHealthStore()

// Register pre-built HealthKit tools
await server.register(HealthTools.allTools(store: store))

// Or register custom tools
await server.register(MCPToolDefinition(
    name: "get_mood",
    description: "Get the user's current mood from their journal",
    inputSchema: .object(properties: [:], required: []),
    handler: { _ in
        let mood = await MoodStore.shared.currentMood()
        return .object(["mood": .string(mood.rawValue)])
    }
))

// Run on stdio transport
await server.runStdio()
```

Now any MCP client (Claude Desktop, Cursor, your own agent) can:
```
> What were my steps this week?
[Calling health_get_steps with from: 2026-03-12, to: 2026-03-19]
You walked 47,832 steps this week — averaging 6,833/day.
```

## Pre-Built Tool Packs

| Pack | Tools | Framework |
|------|-------|-----------|
| `MCPKitHealth` | Steps, heart rate, sleep, workouts | HealthKit |
| `MCPKitLocation` *(coming)* | Current location, geofencing | CoreLocation |
| `MCPKitPhotos` *(coming)* | Search, metadata, albums | PhotoKit |
| `MCPKitCalendar` *(coming)* | Events, reminders | EventKit |

## Custom Tools with Macros *(coming)*

```swift
@MCPServer
protocol WeatherTools {
    @MCPTool(description: "Get weather for a city")
    func getWeather(city: String) async throws -> WeatherData
}
```

The `@MCPServer` macro auto-generates:
- JSON Schema from Swift types
- Tool registration code
- Handler wiring

## Requirements

- iOS 17+ / macOS 14+ / visionOS 1+
- Swift 6.0+
- Xcode 16+

## Installation

```swift
.package(url: "https://github.com/CRCT-Ltd/MCPKit.git", from: "0.1.0")
```

## License

MIT — NOCTA DEV LLC
