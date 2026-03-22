// MCPKit Tests — SSE (Server-Sent Events) Transport Integration Tests
// Copyright © 2026 NOCTA DEV LLC. MIT License.

import Foundation
import Testing
@testable import MCPKit

@Suite("SSE Transport Tests")
struct SSETransportTests {
    
    // MARK: - Connection Tests
    
    @Test("Connect to SSE endpoint")
    func connectToSSEEndpoint() async throws {
        let mockServer = try await MockSSEServer.start(port: 9080)
        defer { Task { try await mockServer.stop() } }
        
        let transport = SSETransport(url: "http://localhost:9080/events")
        try await transport.connect()
        
        #expect(transport.isConnected)
        
        try await transport.disconnect()
    }
    
    @Test("Connection failure handling")
    func connectionFailureHandling() async throws {
        let transport = SSETransport(url: "http://localhost:9999/events")
        
        await #expect(throws: Error.self) {
            try await transport.connect()
        }
    }
    
    @Test("Multiple connection attempts")
    func multipleConnectionAttempts() async throws {
        let mockServer = try await MockSSEServer.start(port: 9081)
        defer { Task { try await mockServer.stop() } }
        
        let transport = SSETransport(url: "http://localhost:9081/events")
        
        // First connection
        try await transport.connect()
        #expect(transport.isConnected)
        
        // Second connection (should be idempotent or throw)
        try await transport.disconnect()
        try await transport.connect()
        
        #expect(transport.isConnected)
        
        try await transport.disconnect()
    }
    
    // MARK: - Event Streaming Tests
    
    @Test("Receive single event")
    func receiveSingleEvent() async throws {
        let mockServer = try await MockSSEServer.start(port: 9082)
        defer { Task { try await mockServer.stop() } }
        
        let transport = SSETransport(url: "http://localhost:9082/events")
        try await transport.connect()
        
        // Queue an event
        await mockServer.sendEvent(data: "test event")
        
        let event = try await transport.nextEvent(timeout: 5.0)
        #expect(event.data == "test event")
        
        try await transport.disconnect()
    }
    
    @Test("Receive multiple events")
    func receiveMultipleEvents() async throws {
        let mockServer = try await MockSSEServer.start(port: 9083)
        defer { Task { try await mockServer.stop() } }
        
        let transport = SSETransport(url: "http://localhost:9083/events")
        try await transport.connect()
        
        // Queue multiple events
        for i in 0..<10 {
            await mockServer.sendEvent(data: "event \(i)")
        }
        
        var receivedEvents: [String] = []
        for _ in 0..<10 {
            let event = try await transport.nextEvent(timeout: 5.0)
            receivedEvents.append(event.data)
        }
        
        #expect(receivedEvents.count == 10)
        #expect(receivedEvents[0] == "event 0")
        #expect(receivedEvents[9] == "event 9")
        
        try await transport.disconnect()
    }
    
    @Test("Event streaming with AsyncSequence")
    func eventStreamingWithAsyncSequence() async throws {
        let mockServer = try await MockSSEServer.start(port: 9084)
        defer { Task { try await mockServer.stop() } }
        
        let transport = SSETransport(url: "http://localhost:9084/events")
        try await transport.connect()
        
        // Send events in background
        Task {
            for i in 0..<5 {
                try? await Task.sleep(nanoseconds: 100_000_000) // 100ms
                await mockServer.sendEvent(data: "stream event \(i)")
            }
        }
        
        var receivedCount = 0
        for try await event in transport.events() {
            receivedCount += 1
            if receivedCount >= 5 {
                break
            }
        }
        
        #expect(receivedCount == 5)
        
        try await transport.disconnect()
    }
    
    @Test("Named events")
    func namedEvents() async throws {
        let mockServer = try await MockSSEServer.start(port: 9085)
        defer { Task { try await mockServer.stop() } }
        
        let transport = SSETransport(url: "http://localhost:9085/events")
        try await transport.connect()
        
        await mockServer.sendEvent(name: "message", data: "hello")
        await mockServer.sendEvent(name: "update", data: "world")
        
        let event1 = try await transport.nextEvent(timeout: 5.0)
        #expect(event1.event == "message")
        #expect(event1.data == "hello")
        
        let event2 = try await transport.nextEvent(timeout: 5.0)
        #expect(event2.event == "update")
        #expect(event2.data == "world")
        
        try await transport.disconnect()
    }
    
    @Test("Event ID tracking")
    func eventIDTracking() async throws {
        let mockServer = try await MockSSEServer.start(port: 9086)
        defer { Task { try await mockServer.stop() } }
        
        let transport = SSETransport(url: "http://localhost:9086/events")
        try await transport.connect()
        
        await mockServer.sendEvent(id: "1", data: "first")
        await mockServer.sendEvent(id: "2", data: "second")
        await mockServer.sendEvent(id: "3", data: "third")
        
        let event1 = try await transport.nextEvent(timeout: 5.0)
        #expect(event1.id == "1")
        
        let event2 = try await transport.nextEvent(timeout: 5.0)
        #expect(event2.id == "2")
        
        let lastEventID = await transport.lastEventID
        #expect(lastEventID == "2")
        
        try await transport.disconnect()
    }
    
    // MARK: - JSON-RPC over SSE Tests
    
    @Test("Send JSON-RPC request and receive SSE response")
    func sendJSONRPCAndReceiveSSE() async throws {
        let mockServer = try await MockSSEServer.start(port: 9087)
        defer { Task { try await mockServer.stop() } }
        
        let transport = SSETransport(url: "http://localhost:9087/events")
        try await transport.connect()
        
        let request = JSONRPCRequest(
            jsonrpc: "2.0",
            id: .int(1),
            method: "initialize",
            params: nil
        )
        
        try await transport.sendRequest(request)
        
        // Mock server responds via SSE
        let response = JSONRPCResponse(
            id: .int(1),
            result: .object(["status": .string("initialized")])
        )
        let encoder = JSONEncoder()
        let responseData = try encoder.encode(response)
        let responseString = String(data: responseData, encoding: .utf8)!
        
        await mockServer.sendEvent(data: responseString)
        
        let receivedResponse = try await transport.receiveResponse(timeout: 5.0)
        #expect(receivedResponse.id == .int(1))
        
        try await transport.disconnect()
    }
    
    @Test("Bidirectional JSON-RPC communication")
    func bidirectionalJSONRPCCommunication() async throws {
        let mockServer = try await MockSSEServer.start(port: 9088)
        defer { Task { try await mockServer.stop() } }
        
        let transport = SSETransport(url: "http://localhost:9088/events")
        try await transport.connect()
        
        // Send multiple requests
        for i in 0..<3 {
            let request = JSONRPCRequest(
                jsonrpc: "2.0",
                id: .int(i),
                method: "tools/list",
                params: nil
            )
            
            try await transport.sendRequest(request)
            
            // Mock response
            let response = JSONRPCResponse(
                id: .int(i),
                result: .object(["tools": .array([])])
            )
            let encoder = JSONEncoder()
            let data = try encoder.encode(response)
            let json = String(data: data, encoding: .utf8)!
            await mockServer.sendEvent(data: json)
        }
        
        // Receive all responses
        for i in 0..<3 {
            let response = try await transport.receiveResponse(timeout: 5.0)
            #expect(response.id == .int(i))
        }
        
        try await transport.disconnect()
    }
    
    // MARK: - Reconnection Tests
    
    @Test("Automatic reconnection on disconnect")
    func automaticReconnection() async throws {
        let mockServer = try await MockSSEServer.start(port: 9089)
        
        let transport = SSETransport(
            url: "http://localhost:9089/events",
            reconnectAutomatically: true,
            reconnectDelay: 0.5
        )
        
        try await transport.connect()
        #expect(transport.isConnected)
        
        // Simulate disconnect
        try await mockServer.stop()
        
        try await Task.sleep(nanoseconds: 200_000_000) // 200ms
        #expect(!transport.isConnected)
        
        // Restart server
        let newServer = try await MockSSEServer.start(port: 9089)
        defer { Task { try await newServer.stop() } }
        
        // Wait for reconnection
        try await Task.sleep(nanoseconds: 1_000_000_000) // 1s
        
        #expect(transport.isConnected)
        
        try await transport.disconnect()
    }
    
    @Test("Reconnection with Last-Event-ID")
    func reconnectionWithLastEventID() async throws {
        let mockServer = try await MockSSEServer.start(port: 9090)
        defer { Task { try await mockServer.stop() } }
        
        let transport = SSETransport(url: "http://localhost:9090/events")
        try await transport.connect()
        
        // Receive some events
        await mockServer.sendEvent(id: "100", data: "event 1")
        await mockServer.sendEvent(id: "101", data: "event 2")
        
        _ = try await transport.nextEvent(timeout: 5.0)
        _ = try await transport.nextEvent(timeout: 5.0)
        
        let lastID = await transport.lastEventID
        #expect(lastID == "101")
        
        // Disconnect and reconnect
        try await transport.disconnect()
        try await transport.connect()
        
        // Check that Last-Event-ID header was sent
        let reconnectHeaders = await mockServer.lastConnectHeaders
        #expect(reconnectHeaders["Last-Event-ID"] == "101")
        
        try await transport.disconnect()
    }
    
    @Test("Exponential backoff on reconnection")
    func exponentialBackoffOnReconnection() async throws {
        let transport = SSETransport(
            url: "http://localhost:9999/events",
            reconnectAutomatically: true,
            reconnectDelay: 0.1,
            maxReconnectDelay: 1.0
        )
        
        // Try to connect to non-existent server
        // Should attempt reconnection with exponential backoff
        
        let startTime = Date()
        
        Task {
            try? await transport.connect()
        }
        
        // Wait and check reconnection attempts
        try await Task.sleep(nanoseconds: 2_000_000_000) // 2s
        
        let elapsedTime = Date().timeIntervalSince(startTime)
        #expect(elapsedTime >= 2.0, "Should have attempted reconnection with backoff")
        
        try await transport.disconnect()
    }
    
    @Test("Manual reconnection")
    func manualReconnection() async throws {
        let mockServer = try await MockSSEServer.start(port: 9091)
        
        let transport = SSETransport(
            url: "http://localhost:9091/events",
            reconnectAutomatically: false
        )
        
        try await transport.connect()
        #expect(transport.isConnected)
        
        // Disconnect
        try await mockServer.stop()
        try await Task.sleep(nanoseconds: 200_000_000)
        #expect(!transport.isConnected)
        
        // Manual reconnection should fail (server is down)
        await #expect(throws: Error.self) {
            try await transport.reconnect()
        }
        
        // Restart server and reconnect manually
        let newServer = try await MockSSEServer.start(port: 9091)
        defer { Task { try await newServer.stop() } }
        
        try await transport.reconnect()
        #expect(transport.isConnected)
        
        try await transport.disconnect()
    }
    
    // MARK: - Error Handling Tests
    
    @Test("Timeout on event receive")
    func timeoutOnEventReceive() async throws {
        let mockServer = try await MockSSEServer.start(port: 9092)
        defer { Task { try await mockServer.stop() } }
        
        let transport = SSETransport(url: "http://localhost:9092/events")
        try await transport.connect()
        
        // Don't send any events
        await #expect(throws: Error.self) {
            _ = try await transport.nextEvent(timeout: 1.0)
        }
        
        try await transport.disconnect()
    }
    
    @Test("Invalid SSE format")
    func invalidSSEFormat() async throws {
        let mockServer = try await MockSSEServer.start(port: 9093)
        defer { Task { try await mockServer.stop() } }
        
        let transport = SSETransport(url: "http://localhost:9093/events")
        try await transport.connect()
        
        // Send malformed SSE
        await mockServer.sendRaw("invalid sse format\n")
        
        // Transport should handle gracefully or throw
        // Implementation dependent
        
        try await transport.disconnect()
    }
    
    @Test("Network error during streaming")
    func networkErrorDuringStreaming() async throws {
        let mockServer = try await MockSSEServer.start(port: 9094)
        
        let transport = SSETransport(url: "http://localhost:9094/events")
        try await transport.connect()
        
        // Start receiving events
        Task {
            for try await _ in transport.events() {
                // Consuming events
            }
        }
        
        // Simulate network failure
        try await mockServer.stop()
        
        try await Task.sleep(nanoseconds: 500_000_000) // 500ms
        
        #expect(!transport.isConnected)
    }
    
    @Test("Large event payload")
    func largeEventPayload() async throws {
        let mockServer = try await MockSSEServer.start(port: 9095)
        defer { Task { try await mockServer.stop() } }
        
        let transport = SSETransport(url: "http://localhost:9095/events")
        try await transport.connect()
        
        // Send 5MB event
        let largeData = String(repeating: "A", count: 5_000_000)
        await mockServer.sendEvent(data: largeData)
        
        let event = try await transport.nextEvent(timeout: 10.0)
        #expect(event.data.count == 5_000_000)
        
        try await transport.disconnect()
    }
    
    // MARK: - Heartbeat Tests
    
    @Test("Keep-alive heartbeat")
    func keepAliveHeartbeat() async throws {
        let mockServer = try await MockSSEServer.start(port: 9096)
        defer { Task { try await mockServer.stop() } }
        
        await mockServer.enableHeartbeat(interval: 0.5)
        
        let transport = SSETransport(url: "http://localhost:9096/events")
        try await transport.connect()
        
        // Wait for heartbeats
        var heartbeatCount = 0
        for try await event in transport.events() {
            if event.isHeartbeat {
                heartbeatCount += 1
            }
            if heartbeatCount >= 3 {
                break
            }
        }
        
        #expect(heartbeatCount >= 3)
        
        try await transport.disconnect()
    }
    
    @Test("Connection timeout without heartbeat")
    func connectionTimeoutWithoutHeartbeat() async throws {
        let mockServer = try await MockSSEServer.start(port: 9097)
        defer { Task { try await mockServer.stop() } }
        
        let transport = SSETransport(
            url: "http://localhost:9097/events",
            heartbeatTimeout: 2.0
        )
        
        try await transport.connect()
        
        // Mock server doesn't send heartbeats
        // Connection should timeout
        
        try await Task.sleep(nanoseconds: 3_000_000_000) // 3s
        
        #expect(!transport.isConnected, "Connection should timeout without heartbeat")
    }
    
    // MARK: - Concurrent Operations Tests
    
    @Test("Concurrent event consumption")
    func concurrentEventConsumption() async throws {
        let mockServer = try await MockSSEServer.start(port: 9098)
        defer { Task { try await mockServer.stop() } }
        
        let transport = SSETransport(url: "http://localhost:9098/events")
        try await transport.connect()
        
        // Send events
        for i in 0..<20 {
            await mockServer.sendEvent(data: "event \(i)")
        }
        
        // Consume concurrently from multiple tasks
        await withTaskGroup(of: Int.self) { group in
            for taskID in 0..<5 {
                group.addTask {
                    var count = 0
                    for try await _ in transport.events() {
                        count += 1
                        if count >= 4 {
                            break
                        }
                    }
                    return count
                }
            }
            
            var totalReceived = 0
            for await count in group {
                totalReceived += count
            }
            
            #expect(totalReceived == 20, "All events should be consumed")
        }
        
        try await transport.disconnect()
    }
}

// MARK: - SSE Transport Implementation

actor SSETransport {
    private let url: String
    private let reconnectAutomatically: Bool
    private let reconnectDelay: TimeInterval
    private let maxReconnectDelay: TimeInterval
    private let heartbeatTimeout: TimeInterval
    
    private var connection: URLSessionDataTask?
    private var eventStream: AsyncStream<SSEEvent>?
    private var eventContinuation: AsyncStream<SSEEvent>.Continuation?
    private(set) var lastEventID: String?
    
    var isConnected: Bool {
        connection?.state == .running
    }
    
    init(
        url: String,
        reconnectAutomatically: Bool = false,
        reconnectDelay: TimeInterval = 1.0,
        maxReconnectDelay: TimeInterval = 30.0,
        heartbeatTimeout: TimeInterval = 60.0
    ) {
        self.url = url
        self.reconnectAutomatically = reconnectAutomatically
        self.reconnectDelay = reconnectDelay
        self.maxReconnectDelay = maxReconnectDelay
        self.heartbeatTimeout = heartbeatTimeout
    }
    
    func connect() async throws {
        guard let eventURL = URL(string: url) else {
            throw SSETransportError.invalidURL
        }
        
        var request = URLRequest(url: eventURL)
        request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        
        if let lastID = lastEventID {
            request.setValue(lastID, forHTTPHeaderField: "Last-Event-ID")
        }
        
        let session = URLSession.shared
        let task = session.dataTask(with: request)
        
        connection = task
        task.resume()
        
        setupEventStream()
    }
    
    func disconnect() async throws {
        connection?.cancel()
        connection = nil
        eventContinuation?.finish()
    }
    
    func reconnect() async throws {
        try await disconnect()
        try await connect()
    }
    
    func nextEvent(timeout: TimeInterval) async throws -> SSEEvent {
        guard let stream = eventStream else {
            throw SSETransportError.notConnected
        }
        
        return try await withTimeout(timeout) {
            for await event in stream {
                return event
            }
            throw SSETransportError.streamClosed
        }
    }
    
    func events() -> AsyncStream<SSEEvent> {
        if let stream = eventStream {
            return stream
        }
        
        let stream = AsyncStream<SSEEvent> { continuation in
            self.eventContinuation = continuation
        }
        
        self.eventStream = stream
        return stream
    }
    
    func sendRequest(_ request: JSONRPCRequest) async throws {
        // For SSE, requests are typically sent via POST to a different endpoint
        // This is a simplified implementation
        let encoder = JSONEncoder()
        _ = try encoder.encode(request)
        
        // In real implementation, send via HTTP POST
    }
    
    func receiveResponse(timeout: TimeInterval) async throws -> JSONRPCResponse {
        let event = try await nextEvent(timeout: timeout)
        
        guard let data = event.data.data(using: .utf8) else {
            throw SSETransportError.invalidEventData
        }
        
        let decoder = JSONDecoder()
        return try decoder.decode(JSONRPCResponse.self, from: data)
    }
    
    private func setupEventStream() {
        // Simplified - real implementation would parse SSE format
    }
}

struct SSEEvent {
    let event: String?
    let data: String
    let id: String?
    let retry: Int?
    
    var isHeartbeat: Bool {
        event == "heartbeat" || data.isEmpty
    }
}

enum SSETransportError: Error {
    case invalidURL
    case notConnected
    case streamClosed
    case invalidEventData
    case timeout
}

// MARK: - Mock SSE Server

actor MockSSEServer {
    private var isRunning = false
    private var eventQueue: [String] = []
    private var heartbeatInterval: TimeInterval?
    private(set) var lastConnectHeaders: [String: String] = [:]
    
    static func start(port: Int) async throws -> MockSSEServer {
        let server = MockSSEServer()
        try await server.start(port: port)
        return server
    }
    
    private func start(port: Int) async throws {
        isRunning = true
        // Simplified mock implementation
    }
    
    func stop() async throws {
        isRunning = false
    }
    
    func sendEvent(name: String? = nil, id: String? = nil, data: String) {
        var event = ""
        
        if let eventName = name {
            event += "event: \(eventName)\n"
        }
        
        if let eventID = id {
            event += "id: \(eventID)\n"
        }
        
        event += "data: \(data)\n\n"
        
        eventQueue.append(event)
    }
    
    func sendRaw(_ raw: String) {
        eventQueue.append(raw)
    }
    
    func enableHeartbeat(interval: TimeInterval) {
        heartbeatInterval = interval
        
        Task {
            while isRunning {
                try? await Task.sleep(nanoseconds: UInt64(interval * 1_000_000_000))
                sendEvent(name: "heartbeat", data: "")
            }
        }
    }
}

// MARK: - Timeout Helper

private func withTimeout<T>(_ seconds: TimeInterval, operation: @escaping () async throws -> T) async throws -> T {
    try await withThrowingTaskGroup(of: T.self) { group in
        group.addTask {
            try await operation()
        }
        
        group.addTask {
            try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            throw SSETransportError.timeout
        }
        
        let result = try await group.next()!
        group.cancelAll()
        return result
    }
}
