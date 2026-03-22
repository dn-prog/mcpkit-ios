# MCPKit Transport Tests

Comprehensive integration tests for MCPKit's transport layer implementations: stdio, HTTP, and SSE.

## Overview

These tests validate the reliability and correctness of MCPKit's transport mechanisms:

- **Stdio Transport**: Process spawning, bidirectional communication, process lifecycle
- **HTTP Transport**: Request/response cycles, chunked encoding, timeouts, connection pooling
- **SSE Transport**: Event streaming, reconnection, heartbeats, JSON-RPC over SSE

## Test Structure

```
Tests/MCPKitTests/TransportTests/
├── StdioTransportTests.swift    # Stdio transport integration tests
├── HTTPTransportTests.swift     # HTTP transport integration tests
├── SSETransportTests.swift      # SSE transport integration tests
└── README.md                    # This file
```

## Running Tests

### Run All Tests

```bash
swift test
```

### Run Specific Transport Tests

```bash
# Stdio tests only
swift test --filter StdioTransportTests

# HTTP tests only
swift test --filter HTTPTransportTests

# SSE tests only
swift test --filter SSETransportTests
```

### Run Individual Test Cases

```bash
# Run specific test
swift test --filter StdioTransportTests/spawnProcess

# Run tests matching pattern
swift test --filter ".*reconnection.*"
```

### Verbose Output

```bash
swift test --verbose
```

### Parallel Execution

```bash
# Run tests in parallel (faster)
swift test --parallel

# Run serially (more stable for debugging)
swift test --num-workers 1
```

## Test Categories

### Stdio Transport Tests

- **Process Spawn**: Process lifecycle, spawn failures, multiple spawns
- **Bidirectional Communication**: Request/response, streaming, large payloads
- **Shutdown**: Graceful shutdown, pending writes, double shutdown safety
- **Error Handling**: Broken pipes, malformed JSON, timeouts
- **Concurrent Operations**: Concurrent sends/receives, interleaved requests
- **Process Lifecycle**: Restart, crash recovery

**Key Tests:**
- `spawnProcess` - Basic process spawning
- `sendInitializeRequest` - JSON-RPC over stdio
- `gracefulShutdown` - Clean shutdown
- `brokenPipeHandling` - Error recovery
- `concurrentSendsAndReceives` - Concurrent safety

### HTTP Transport Tests

- **Connection**: Basic HTTP/HTTPS connections, invalid hosts
- **Request/Response**: Simple and sequential requests, headers
- **Chunked Encoding**: Large payloads, chunked responses, streaming
- **Timeouts**: Request timeouts, custom timeouts per request
- **Error Handling**: HTTP errors (500, 404), network failures, malformed JSON
- **Concurrent Requests**: Connection pooling, concurrent operations
- **Authentication**: Bearer tokens, custom headers

**Key Tests:**
- `connectToHTTPServer` - Basic connection
- `sendLargePayload` - Chunked encoding
- `requestTimeout` - Timeout handling
- `concurrentHTTPRequests` - Concurrent safety
- `bearerTokenAuth` - Authentication

### SSE Transport Tests

- **Connection**: Basic SSE connections, connection failures
- **Event Streaming**: Single/multiple events, AsyncSequence, named events, event IDs
- **JSON-RPC over SSE**: Bidirectional JSON-RPC communication
- **Reconnection**: Automatic/manual reconnection, exponential backoff, Last-Event-ID
- **Error Handling**: Timeouts, invalid SSE format, network errors, large payloads
- **Heartbeat**: Keep-alive heartbeats, connection timeout detection
- **Concurrent Operations**: Multi-consumer event streaming

**Key Tests:**
- `receiveSingleEvent` - Basic event streaming
- `automaticReconnection` - Reconnection logic
- `sendJSONRPCAndReceiveSSE` - JSON-RPC integration
- `keepAliveHeartbeat` - Heartbeat mechanism
- `concurrentEventConsumption` - Multi-consumer safety

## Mock Servers

Each test suite includes mock server implementations:

### MockStdioServer
Simulates stdio-based MCP servers with configurable delays and failure modes.

### MockHTTPServer
HTTP server with configurable:
- Status codes
- Response delays
- Chunked encoding
- Authentication requirements
- Custom response bodies

### MockSSEServer
SSE server with:
- Event queuing
- Heartbeat simulation
- Connection tracking
- Custom event formats

## Coverage Goals

Target: **>80% code coverage** for transport layer

### Check Coverage

```bash
# Generate coverage report
swift test --enable-code-coverage

# View coverage (requires xcov or similar tool)
xcov --scheme MCPKit
```

### Coverage Breakdown

- **Stdio Transport**: >85% target
  - Process management: >90%
  - Communication: >85%
  - Error handling: >80%

- **HTTP Transport**: >80% target
  - Request/response: >85%
  - Connection management: >80%
  - Error handling: >75%

- **SSE Transport**: >80% target
  - Event streaming: >85%
  - Reconnection logic: >80%
  - Error handling: >75%

## CI Integration

Tests run automatically on:
- Pull requests
- Commits to `main` branch
- Release tags

### GitHub Actions Workflow

See `.github/workflows/test-transports.yml` for CI configuration.

CI runs:
- All transport tests
- Coverage analysis
- Performance benchmarks
- Parallel execution on macOS and Linux

## Debugging Tests

### Enable Verbose Logging

```bash
export MCPKIT_LOG_LEVEL=debug
swift test --verbose
```

### Debug Specific Test

```bash
# Run test with debugger
lldb -- swift test --filter StdioTransportTests/spawnProcess

# In lldb:
(lldb) breakpoint set --name StdioTransport.send
(lldb) run
```

### Test Timeouts

Most tests use reasonable timeouts (1-10s). If tests are timing out:

1. Check network connectivity
2. Verify port availability (8080-8098, 9080-9098)
3. Check system resources (CPU, memory)
4. Run serially: `swift test --num-workers 1`

### Common Issues

**Port already in use:**
```bash
# Find process using port
lsof -i :8080

# Kill process
kill -9 <PID>
```

**Process spawn failures:**
```bash
# Check Swift toolchain
which swift
swift --version

# Verify permissions
ls -la /usr/bin/swift
```

## Performance Benchmarks

Key performance metrics:

- Stdio spawn time: <100ms
- HTTP request latency: <50ms (local)
- SSE event latency: <10ms
- Reconnection time: <2s
- Concurrent request throughput: >100 req/s

Run benchmarks:
```bash
swift test --filter ".*performance.*"
```

## Test Data

Tests use:
- Small payloads: <1KB
- Medium payloads: 1KB-100KB
- Large payloads: 1MB-10MB

No external dependencies or network calls (all mocked).

## Contributing

When adding new transport tests:

1. Follow existing test naming conventions
2. Add test to appropriate suite (Stdio/HTTP/SSE)
3. Include both happy path and error cases
4. Document expected behavior in test description
5. Ensure tests are deterministic and isolated
6. Verify coverage impact: `swift test --enable-code-coverage`

## License

Copyright © 2026 NOCTA DEV LLC. MIT License.
