# WebSocket Transport - Usage Guide

## Overview

The WebSocket transport enables real-time, bidirectional communication with MCP servers over WebSocket connections (`ws://` or `wss://`). This is ideal for:

- Browser-based MCP clients
- Real-time collaborative tools
- Mobile apps requiring persistent connections
- Long-running server processes

## Features

✅ **Automatic Reconnection** - Exponential backoff when connection is lost  
✅ **Heartbeat/Ping-Pong** - Detects dead connections automatically  
✅ **TLS/SSL Support** - Secure `wss://` connections with certificate validation  
✅ **Message Framing** - Handles JSON-RPC 2.0 protocol seamlessly  
✅ **Concurrent Requests** - Multiple in-flight requests with proper correlation  
✅ **Server Notifications** - Handle server-initiated events

## Basic Usage

### 1. Simple Connection

```swift
import MCPKit

// Create configuration
let config = try WebSocketTransportConfig(url: "wss://mcp.example.com")

// Create transport
let transport = WebSocketTransport(config: config)

// Connect
try await transport.connect()

// Send a request
let request = JSONRPCRequest(
    jsonrpc: "2.0",
    id: .int(1),
    method: "tools/list",
    params: nil
)

let response = try await transport.send(request)
print("Tools:", response.result)

// Disconnect when done
try await transport.disconnect()
```

### 2. Secure Connection with Authentication

```swift
let url = URL(string: "wss://mcp.example.com")!
let config = WebSocketTransportConfig.secure(
    url: url,
    authToken: "your-api-token-here"
)

let transport = WebSocketTransport(config: config)
try await transport.connect()

// Now all requests include: Authorization: Bearer your-api-token-here
```

### 3. Development/Testing with Self-Signed Certificates

```swift
let url = URL(string: "wss://localhost:8443")!
let config = WebSocketTransportConfig.development(url: url)

let transport = WebSocketTransport(config: config)
try await transport.connect()
```

⚠️ **Warning**: Never use development TLS config in production!

## Advanced Configuration

### Custom Timeouts

```swift
let config = WebSocketTransportConfig(
    url: URL(string: "wss://mcp.example.com")!,
    requestTimeout: 60.0,        // 60 second request timeout
    connectionTimeout: 15.0,     // 15 second connection timeout
    heartbeatInterval: 45.0      // Ping every 45 seconds
)
```

### Disable Heartbeat

For servers that don't support ping/pong or when not needed:

```swift
let config = WebSocketTransportConfig(
    url: URL(string: "wss://mcp.example.com")!,
    heartbeatInterval: 0  // Disabled
)
```

### Custom Reconnection Strategy

```swift
let config = WebSocketTransportConfig(
    url: URL(string: "wss://mcp.example.com")!,
    reconnection: .init(
        enabled: true,
        initialDelay: 2.0,           // Wait 2s before first retry
        maxDelay: 60.0,              // Cap retry delay at 60s
        backoffMultiplier: 1.5,      // Slower exponential growth
        maxAttempts: 10              // Give up after 10 attempts
    )
)
```

Retry schedule with above config:
- Attempt 1: 2s
- Attempt 2: 3s (2 × 1.5)
- Attempt 3: 4.5s (3 × 1.5)
- Attempt 4: 6.75s
- ...
- Attempt 9+: 60s (capped)

### Disable Automatic Reconnection

```swift
let config = WebSocketTransportConfig(
    url: URL(string: "wss://mcp.example.com")!,
    reconnection: .disabled
)
```

### Custom Headers

```swift
let config = WebSocketTransportConfig(
    url: URL(string: "wss://mcp.example.com")!,
    headers: [
        "X-API-Key": "your-api-key",
        "X-Client-Version": "1.2.3",
        "X-Device-ID": UIDevice.current.identifierForVendor?.uuidString ?? ""
    ]
)
```

### Message Size Limits

```swift
let config = WebSocketTransportConfig(
    url: URL(string: "wss://mcp.example.com")!,
    maxMessageSize: 50 * 1024 * 1024  // 50 MB limit
)
```

## Receiving Server Notifications

MCP servers can send notifications (events) at any time. Set a handler to receive them:

```swift
await transport.setNotificationHandler { notification in
    print("Server notification:", notification.method)
    
    switch notification.method {
    case "server/statusUpdate":
        if let status = notification.params?["status"]?.stringValue {
            print("Server status:", status)
        }
        
    case "tools/listChanged":
        print("Tools list was updated on server")
        // Refresh tools list...
        
    default:
        print("Unknown notification:", notification)
    }
}
```

## Integration with MCPServer

### Server-Side (Expose MCP Server via WebSocket)

```swift
import MCPKit

// Create MCP server
let mcpServer = MCPServer(name: "MyApp", version: "1.0.0")

// Register tools
mcpServer.register(myTools)

// Create WebSocket listener (using your WebSocket server library)
let wsServer = WebSocketServer(port: 8080)

wsServer.onConnection { clientSocket in
    // For each incoming message from client
    clientSocket.onMessage { data in
        let decoder = JSONDecoder()
        let request = try decoder.decode(JSONRPCRequest.self, from: data)
        
        // Handle with MCP server
        let response = await mcpServer.handle(request)
        
        // Send response back
        let encoder = JSONEncoder()
        let responseData = try encoder.encode(response)
        clientSocket.send(responseData)
    }
}

try await wsServer.start()
```

### Client-Side (Connect to MCP Server via WebSocket)

```swift
import MCPKit

let config = try WebSocketTransportConfig(url: "ws://localhost:8080")
let transport = WebSocketTransport(config: config)

try await transport.connect()

// Initialize handshake
let initRequest = JSONRPCRequest(
    jsonrpc: "2.0",
    id: .int(1),
    method: "initialize",
    params: .object([
        "protocolVersion": .string("2024-11-05"),
        "capabilities": .object([:]),
        "clientInfo": .object([
            "name": .string("MyClient"),
            "version": .string("1.0.0")
        ])
    ])
)

let initResponse = try await transport.send(initRequest)
print("Server:", initResponse.result?["serverInfo"])

// List available tools
let toolsRequest = JSONRPCRequest(
    jsonrpc: "2.0",
    id: .int(2),
    method: "tools/list",
    params: nil
)

let toolsResponse = try await transport.send(toolsRequest)
if let tools = toolsResponse.result?["tools"]?.arrayValue {
    for tool in tools {
        if let name = tool["name"]?.stringValue {
            print("Available tool:", name)
        }
    }
}

// Call a tool
let callRequest = JSONRPCRequest(
    jsonrpc: "2.0",
    id: .int(3),
    method: "tools/call",
    params: .object([
        "name": .string("getSteps"),
        "arguments": .object([
            "from": .string("2026-03-01T00:00:00Z"),
            "to": .string("2026-03-22T00:00:00Z")
        ])
    ])
)

let callResponse = try await transport.send(callRequest)
print("Result:", callResponse.result)
```

## Error Handling

```swift
do {
    try await transport.connect()
    
    let response = try await transport.send(request)
    
    if let error = response.error {
        print("JSON-RPC error:", error.message)
    } else {
        print("Success:", response.result)
    }
    
} catch TransportError.notConnected {
    print("Not connected to server")
    
} catch TransportError.timeout {
    print("Request timed out")
    
} catch TransportError.connectionFailed(let underlying) {
    print("Connection failed:", underlying)
    
} catch TransportError.sendFailed(let underlying) {
    print("Failed to send:", underlying)
    
} catch TransportError.disconnected {
    print("Connection was closed")
    
} catch {
    print("Unexpected error:", error)
}
```

## Connection Lifecycle

```swift
class MyMCPClient {
    let transport: WebSocketTransport
    
    init() {
        let config = try! WebSocketTransportConfig(url: "wss://mcp.example.com")
        self.transport = WebSocketTransport(config: config)
    }
    
    func start() async throws {
        // Set notification handler before connecting
        await transport.setNotificationHandler { [weak self] notification in
            await self?.handleNotification(notification)
        }
        
        // Connect
        try await transport.connect()
        
        // Perform initialization handshake
        try await initialize()
    }
    
    func stop() async throws {
        try await transport.disconnect()
    }
    
    private func initialize() async throws {
        let request = JSONRPCRequest(
            jsonrpc: "2.0",
            id: .int(1),
            method: "initialize",
            params: .object([
                "protocolVersion": .string("2024-11-05"),
                "capabilities": .object([:])
            ])
        )
        
        _ = try await transport.send(request)
    }
    
    private func handleNotification(_ notification: JSONRPCRequest) async {
        // Handle server notifications
        print("Notification:", notification.method)
    }
}
```

## Testing

### Mock Server for Unit Tests

```swift
import Testing
@testable import MCPKit

@Test("My MCP client test")
func testMCPClient() async throws {
    // Start mock WebSocket server
    let mockServer = try await MockWebSocketServer.start(port: 9999)
    defer { Task { try await mockServer.stop() } }
    
    // Configure client to connect to mock
    let config = try WebSocketTransportConfig(url: "ws://localhost:9999")
    let transport = WebSocketTransport(config: config)
    
    try await transport.connect()
    
    // Test your client logic...
    
    try await transport.disconnect()
}
```

## Performance Tips

### 1. Connection Pooling

Reuse the same `WebSocketTransport` instance across your app instead of creating new ones:

```swift
class MCPManager {
    static let shared = MCPManager()
    
    private let transport: WebSocketTransport
    
    private init() {
        let config = try! WebSocketTransportConfig(url: "wss://mcp.example.com")
        self.transport = WebSocketTransport(config: config)
    }
    
    func connect() async throws {
        try await transport.connect()
    }
}
```

### 2. Concurrent Requests

The transport handles multiple concurrent requests efficiently:

```swift
async let stepsResponse = transport.send(stepsRequest)
async let heartRateResponse = transport.send(heartRateRequest)
async let sleepResponse = transport.send(sleepRequest)

let (steps, heartRate, sleep) = try await (stepsResponse, heartRateResponse, sleepResponse)
```

### 3. Batching

For many small requests, consider batching them if your server supports it:

```swift
// Instead of 100 individual requests:
for item in items {
    let response = try await transport.send(makeRequest(item))
}

// Batch into one request if possible:
let batchRequest = JSONRPCRequest(
    jsonrpc: "2.0",
    id: .int(1),
    method: "tools/batchCall",
    params: .object([
        "calls": .array(items.map { makeCallObject($0) })
    ])
)
```

## Security Best Practices

### 1. Always Use TLS in Production

```swift
// ✅ Good - secure connection
let config = WebSocketTransportConfig.secure(
    url: URL(string: "wss://mcp.example.com")!,
    authToken: apiToken
)

// ❌ Bad - unencrypted connection
let config = try WebSocketTransportConfig(url: "ws://mcp.example.com")
```

### 2. Validate Server Certificates

```swift
// ✅ Good - validates certificates
let config = WebSocketTransportConfig.secure(url: url)

// ❌ Bad - allows self-signed certs (only for development!)
let config = WebSocketTransportConfig.development(url: url)
```

### 3. Store Tokens Securely

```swift
import Security

// Store API token in Keychain, not UserDefaults
let token = try Keychain.get("mcp-api-token")

let config = WebSocketTransportConfig.secure(
    url: serverURL,
    authToken: token
)
```

### 4. Handle Token Refresh

If your tokens expire, refresh them before making requests:

```swift
class MCPClient {
    var transport: WebSocketTransport?
    var tokenExpiry: Date?
    
    func ensureConnected() async throws {
        if let expiry = tokenExpiry, Date() > expiry {
            // Token expired - refresh
            try await disconnect()
            let newToken = try await refreshAuthToken()
            try await connect(with: newToken)
        } else if transport == nil || !(await transport!.isConnected) {
            // Not connected - connect
            let token = try Keychain.get("mcp-api-token")
            try await connect(with: token)
        }
    }
}
```

## Troubleshooting

### Connection Fails Immediately

**Problem**: `Transport.connectionFailed` error

**Solutions**:
- Verify the URL is correct (`ws://` or `wss://`)
- Check network connectivity
- Ensure the server is running and accessible
- For `wss://`, verify TLS certificate is valid

### Requests Time Out

**Problem**: `Transport.timeout` error

**Solutions**:
- Increase `requestTimeout` in config
- Check server is responding to requests
- Verify heartbeat is working (check `receivedPingCount` in tests)
- Check network latency

### Connection Drops Frequently

**Problem**: `isConnected` becomes `false` unexpectedly

**Solutions**:
- Enable heartbeat if disabled
- Adjust `heartbeatInterval` to detect drops faster
- Enable reconnection with appropriate delays
- Check server-side connection limits/timeouts

### Reconnection Not Working

**Problem**: Transport doesn't reconnect after disconnect

**Solutions**:
- Verify `reconnection.enabled = true`
- Check `maxAttempts` isn't too low
- Ensure server comes back online within retry window
- Check logs for reconnection attempt errors

### Memory Leaks

**Problem**: Memory usage grows over time

**Solutions**:
- Always call `disconnect()` when done
- Don't capture `self` strongly in notification handler
- Use `[weak self]` in closures
- Verify pending requests are being cleaned up

```swift
// ✅ Good - weak self
await transport.setNotificationHandler { [weak self] notification in
    await self?.handleNotification(notification)
}

// ❌ Bad - strong reference cycle
await transport.setNotificationHandler { notification in
    await self.handleNotification(notification)
}
```

## Next Steps

- **[MCPKit Documentation](../../README.md)** - Core framework guide
- **[HealthKit Tools](../../Sources/MCPKitHealth/)** - Pre-built tool pack example
- **[MCP Specification](https://modelcontextprotocol.io/)** - Official protocol docs

## License

MIT License - Copyright © 2026 NOCTA DEV LLC
