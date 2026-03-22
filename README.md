# MCPKit

[![Swift 6.0](https://img.shields.io/badge/Swift-6.0-orange.svg)](https://swift.org)
[![Platforms](https://img.shields.io/badge/platforms-iOS%2017%20%7C%20macOS%2014%20%7C%20visionOS%201-blue.svg)](https://developer.apple.com)
[![SPM Compatible](https://img.shields.io/badge/SPM-compatible-brightgreen.svg)](https://swift.org/package-manager)
[![CI](https://github.com/dn-prog/mcpkit-ios/actions/workflows/ci.yml/badge.svg)](https://github.com/dn-prog/mcpkit-ios/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)](https://opensource.org/licenses/MIT)
[![GitHub stars](https://img.shields.io/github/stars/dn-prog/mcpkit-ios?style=social)](https://github.com/dn-prog/mcpkit-ios/stargazers)

**Turn any iOS, macOS, or visionOS app into a Model Context Protocol server.**

---

## What is MCPKit?

MCPKit is a Swift package that implements the [Model Context Protocol (MCP)](https://modelcontextprotocol.io) server side directly inside your Apple-platform app. Instead of writing a separate backend service, you register Swift functions as MCP tools and your app exposes them over a JSON-RPC 2.0 transport that AI assistants — Claude, Cursor, or any MCP-compatible client — can call at runtime.

The library ships as two independent products: `MCPKit`, the zero-dependency core that handles protocol negotiation, tool registration, and stdio transport; and `MCPKitHealth`, a ready-made tool pack that wires HealthKit data (steps, heart rate, sleep, workouts) directly into your MCP surface. Macro-based tool declaration (`@MCPTool` / `@MCPServer`) is included as a preview — full expansion is planned for v0.2.

---

## Quick Start

### 1. Add the package

In Xcode: **File › Add Package Dependencies** and enter the repository URL.

Or add it directly to your `Package.swift`:

```swift
dependencies: [
    .package(url: "https://github.com/dn-prog/mcpkit-ios.git", from: "0.1.0"),
],
targets: [
    .target(name: "YourTarget", dependencies: [
        "MCPKit",
        "MCPKitHealth",   // optional — only if you need HealthKit tools
    ]),
]
```

### 2. Register tools and start the server

```swift
import MCPKit
import MCPKitHealth
import HealthKit

// Create the actor-isolated server
let server = MCPServer()

// Register the built-in HealthKit tool pack
let store = HKHealthStore()
for tool in HealthTools.allTools(store: store) {
    await server.register(tool)
}

// Register a custom tool manually
let greetTool = MCPToolDefinition(
    name: "say_hello",
    description: "Returns a greeting for the given name.",
    inputSchema: .object(
        properties: ["name": .string],
        required: ["name"]
    ),
    handler: { params in
        let name = params["name"]?.stringValue ?? "world"
        return .string("Hello, \(name)!")
    }
)
await server.register(greetTool)

// Run over stdio — compatible with Claude Desktop, Cursor, and similar clients
await server.runStdio()
```

### 3. Declare tools with macros (preview)

`@MCPTool` marks a function as an MCP tool. `@MCPServer` on a protocol will auto-generate full registration boilerplate in v0.2. Manual `MCPToolDefinition` registration (shown above) is the stable path today.

```swift
import MCPKit

// @MCPServer()           // full auto-registration coming in v0.2
protocol WeatherService {
    @MCPTool(description: "Fetch the current temperature for a city.")
    func currentTemperature(city: String) async throws -> Double
}
```

---

## Tool Packs

### MCPKitHealth

Pre-built tools backed by HealthKit. All parameters are ISO 8601 date strings.

| Tool name | Description | Required params |
|---|---|---|
| `health_get_steps` | Step count over a date range | `from`, `to` |
| `health_get_heart_rate` | Average, min, and max BPM over a date range | `from`, `to` |
| `health_get_sleep` | Sleep analysis sessions | `from`, `to` |
| `health_get_workouts` | Recent workout summaries | `from`, `to` |

Use `HealthTools.allTools(store:)` to get all four, or call individual factory methods (`stepsTool()`, `heartRateTool()`, `sleepTool()`, `workoutsTool()`) to register selectively.

> HealthKit authorization must be granted by the user before any tool is called. On macOS and visionOS the HealthKit targets compile to stubs that return an `unauthorized` error.

---

## Transports

MCPKit supports multiple transport layers for different deployment scenarios:

### stdio Transport (Default)

Standard input/output transport for CLI-based MCP clients like Claude Desktop and Cursor.

```swift
let server = MCPServer()
// ... register tools ...
await server.runStdio()
```

### WebSocket Transport

Real-time bidirectional communication over WebSocket. Supports TLS, automatic reconnection, and heartbeat monitoring.

```swift
import MCPKit

let config = WebSocketTransportConfig.secure(
    url: URL(string: "wss://mcp.example.com")!,
    authToken: "your-token-here"
)
let transport = WebSocketTransport(config: config)

try await transport.connect()

let request = JSONRPCRequest(
    jsonrpc: "2.0",
    id: .int(1),
    method: "tools/list",
    params: nil
)

let response = try await transport.send(request)
print(response)

try await transport.disconnect()
```

**Features:**
- TLS/SSL encryption with certificate validation
- Automatic reconnection with exponential backoff
- Heartbeat/ping-pong for connection health
- Custom headers for authentication
- Request timeout handling

### gRPC Transport

High-performance bidirectional streaming using Protocol Buffers. Ideal for production deployments requiring efficiency and type safety.

```swift
import MCPKit

let config = GRPCTransportConfig.secure(
    host: "mcp.example.com",
    port: 443,
    metadata: ["authorization": "Bearer token123"]
)
let transport = GRPCTransport(config: config)

try await transport.connect()

let request = JSONRPCRequest(
    jsonrpc: "2.0",
    id: .int(1),
    method: "tools/list",
    params: nil
)

let response = try await transport.send(request)
print(response)

try await transport.disconnect()
```

**Features:**
- Protocol Buffers for efficient serialization
- Bidirectional streaming
- TLS with mutual authentication support
- Connection keepalive
- Custom metadata (headers)
- HTTP/2 multiplexing

**Important:** The gRPC transport requires generated Protocol Buffer code. To use it:

1. Install the Protocol Buffer compiler and gRPC Swift plugin:
```bash
brew install protobuf
brew install swift-protobuf grpc-swift
```

2. Generate Swift code from the proto definition:
```bash
protoc --swift_out=. --grpc-swift_out=. Sources/MCPKit/Protos/mcp.proto
```

3. Add the generated files to your project.

4. The transport will use the generated `Mcpkit_MCPServiceAsyncClient` for communication.

---

## Architecture

```
┌─────────────────────────────────────────────────────┐
│                    MCP Client                       │
│         (Claude Desktop / Cursor / custom)          │
└────────────────────┬────────────────────────────────┘
                     │  JSON-RPC 2.0 over stdio
┌────────────────────▼────────────────────────────────┐
│                  MCPKit (core)                      │
│                                                     │
│  ┌─────────────────────┐  ┌───────────────────────┐ │
│  │   MCPServer (actor) │  │  JSON-RPC 2.0 layer   │ │
│  │                     │  │  initialize           │ │
│  │  register(tool)     │─▶│  tools/list           │ │
│  │  handle(request)    │  │  tools/call           │ │
│  │  runStdio()         │  └───────────────────────┘ │
│  └──────────┬──────────┘                            │
│             │           ┌───────────────────────┐   │
│             │           │  Type system          │   │
│             │           │  MCPToolDefinition    │   │
│             │           │  JSONSchema           │   │
│             │           │  JSONValue            │   │
│             │           └───────────────────────┘   │
└─────────────┼───────────────────────────────────────┘
              │  tool registration
┌─────────────▼───────────────────────────────────────┐
│               Tool Packs (optional)                 │
│                                                     │
│  ┌──────────────────────────────────────────────┐   │
│  │  MCPKitHealth                                │   │
│  │  health_get_steps    health_get_heart_rate   │   │
│  │  health_get_sleep    health_get_workouts     │   │
│  └──────────────────────────────────────────────┘   │
│                                                     │
│  [ more packs planned — see Roadmap ]               │
└─────────────────────────────────────────────────────┘
              │
┌─────────────▼───────────────────────────────────────┐
│               Apple Frameworks                      │
│              HealthKit · (more coming)              │
└─────────────────────────────────────────────────────┘
```

---

## Roadmap

### v0.2

- **Full macro expansion** — `@MCPServer` discovers all `@MCPTool`-annotated methods, maps Swift types to `JSONSchema`, and emits `MCPToolDefinition` registrations automatically. No manual boilerplate.
- **More tool packs** — planned additions include `MCPKitMotion` (CoreMotion / pedometer), `MCPKitLocation` (CoreLocation geocoding), and `MCPKitContacts`.
- **WebSocket transport** — an alternative to stdio that lets MCP clients connect to a running app over a local WebSocket, enabling multi-client scenarios and long-lived GUI apps.

---

## Testing

MCPKit includes a comprehensive test suite built with Swift Testing:

```bash
# Run all tests
swift test

# Run specific test suite
swift test --filter MCPServerTests

# Run with code coverage
swift test --enable-code-coverage
```

**Requirements:**
- Xcode 16.0+ (Swift Testing framework)
- macOS 14.0+

**Coverage:** 80%+ of core classes (MCPServer, tool registration, JSON-RPC dispatch, error handling, concurrency)

Test files:
- `Tests/MCPKitTests/MCPServerTests.swift` — Core server functionality (14 tests)
- `Tests/MCPKitTests/HealthToolsTests.swift` — HealthKit tool pack validation (16 tests)

---

## Requirements

| | Minimum |
|---|---|
| Swift | 6.0 |
| iOS | 17.0 |
| macOS | 14.0 |
| visionOS | 1.0 |
| Xcode | 16.0 |

---

## License

MIT — NOCTA DEV LLC
