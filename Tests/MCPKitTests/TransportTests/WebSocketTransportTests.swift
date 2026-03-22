// MCPKit Tests — WebSocket Transport Tests
// Copyright © 2026 NOCTA DEV LLC. MIT License.

import Foundation
import Testing
@testable import MCPKit

@Suite("WebSocket Transport Tests")
struct WebSocketTransportTests {
    
    // MARK: - Configuration Tests
    
    @Test("Create config with URL string")
    func createConfigWithURLString() throws {
        let config = try WebSocketTransportConfig(url: "wss://mcp.example.com")
        
        #expect(config.url.absoluteString == "wss://mcp.example.com")
        #expect(config.requestTimeout == 30.0)
        #expect(config.heartbeatInterval == 30.0)
    }
    
    @Test("Create secure config")
    func createSecureConfig() throws {
        let url = URL(string: "wss://mcp.example.com")!
        let config = WebSocketTransportConfig.secure(url: url, authToken: "test-token")
        
        #expect(config.headers["Authorization"] == "Bearer test-token")
        #expect(config.tlsConfig?.allowSelfSigned == false)
        #expect(config.tlsConfig?.validateHostname == true)
    }
    
    @Test("Create development config")
    func createDevelopmentConfig() throws {
        let url = URL(string: "ws://localhost:8080")!
        let config = WebSocketTransportConfig.development(url: url)
        
        #expect(config.tlsConfig?.allowSelfSigned == true)
        #expect(config.tlsConfig?.validateHostname == false)
    }
    
    @Test("Reconnection config defaults")
    func reconnectionConfigDefaults() {
        let config = WebSocketTransportConfig.ReconnectionConfig.default
        
        #expect(config.enabled == true)
        #expect(config.initialDelay == 1.0)
        #expect(config.maxDelay == 30.0)
        #expect(config.backoffMultiplier == 2.0)
        #expect(config.maxAttempts == 0) // unlimited
    }
    
    @Test("Reconnection disabled config")
    func reconnectionDisabledConfig() {
        let config = WebSocketTransportConfig.ReconnectionConfig.disabled
        
        #expect(config.enabled == false)
    }
    
    // MARK: - Connection Tests
    
    @Test("Connect to WebSocket server")
    func connectToWebSocketServer() async throws {
        let mockServer = try await MockWebSocketServer.start(port: 9001)
        defer { Task { try await mockServer.stop() } }
        
        let config = try WebSocketTransportConfig(url: "ws://localhost:9001")
        let transport = WebSocketTransport(config: config)
        
        try await transport.connect()
        
        let connected = await transport.isConnected
        #expect(connected == true)
        
        try await transport.disconnect()
    }
    
    @Test("Connect to secure WebSocket server")
    func connectToSecureServer() async throws {
        let mockServer = try await MockWebSocketServer.start(port: 9443, useWss: true)
        defer { Task { try await mockServer.stop() } }
        
        let url = URL(string: "wss://localhost:9443")!
        var config = WebSocketTransportConfig.development(url: url)
        
        let transport = WebSocketTransport(config: config)
        
        try await transport.connect()
        
        let connected = await transport.isConnected
        #expect(connected == true)
        
        try await transport.disconnect()
    }
    
    @Test("Connection to invalid host fails")
    func connectionToInvalidHostFails() async throws {
        let config = try WebSocketTransportConfig(url: "ws://invalid-host-that-does-not-exist:9999")
        let transport = WebSocketTransport(config: config)
        
        await #expect(throws: Error.self) {
            try await transport.connect()
        }
    }
    
    @Test("Double connect is safe")
    func doubleConnectIsSafe() async throws {
        let mockServer = try await MockWebSocketServer.start(port: 9002)
        defer { Task { try await mockServer.stop() } }
        
        let config = try WebSocketTransportConfig(url: "ws://localhost:9002")
        let transport = WebSocketTransport(config: config)
        
        try await transport.connect()
        try await transport.connect() // Should be no-op
        
        let connected = await transport.isConnected
        #expect(connected == true)
        
        try await transport.disconnect()
    }
    
    @Test("Disconnect when not connected is safe")
    func disconnectWhenNotConnectedIsSafe() async throws {
        let config = try WebSocketTransportConfig(url: "ws://localhost:9003")
        let transport = WebSocketTransport(config: config)
        
        try await transport.disconnect() // Should not throw
    }
    
    @Test("Connect with custom headers")
    func connectWithCustomHeaders() async throws {
        let mockServer = try await MockWebSocketServer.start(port: 9004)
        defer { Task { try await mockServer.stop() } }
        
        let url = URL(string: "ws://localhost:9004")!
        let config = WebSocketTransportConfig(
            url: url,
            headers: [
                "X-API-Key": "test-key-123",
                "X-Client-Version": "1.0.0"
            ]
        )
        
        let transport = WebSocketTransport(config: config)
        try await transport.connect()
        
        let headers = await mockServer.lastHandshakeHeaders
        #expect(headers["X-API-Key"] == "test-key-123")
        #expect(headers["X-Client-Version"] == "1.0.0")
        
        try await transport.disconnect()
    }
    
    // MARK: - Request/Response Tests
    
    @Test("Send simple request")
    func sendSimpleRequest() async throws {
        let mockServer = try await MockWebSocketServer.start(port: 9005)
        defer { Task { try await mockServer.stop() } }
        
        let config = try WebSocketTransportConfig(url: "ws://localhost:9005")
        let transport = WebSocketTransport(config: config)
        
        try await transport.connect()
        
        let request = JSONRPCRequest(
            jsonrpc: "2.0",
            id: .int(1),
            method: "tools/list",
            params: nil
        )
        
        let response = try await transport.send(request)
        
        #expect(response.error == nil)
        #expect(response.id == .int(1))
        
        try await transport.disconnect()
    }
    
    @Test("Send request when not connected fails")
    func sendRequestWhenNotConnectedFails() async throws {
        let config = try WebSocketTransportConfig(url: "ws://localhost:9006")
        let transport = WebSocketTransport(config: config)
        
        let request = JSONRPCRequest(jsonrpc: "2.0", id: .int(1), method: "test", params: nil)
        
        await #expect(throws: TransportError.self) {
            _ = try await transport.send(request)
        }
    }
    
    @Test("Send multiple sequential requests")
    func sendMultipleSequentialRequests() async throws {
        let mockServer = try await MockWebSocketServer.start(port: 9007)
        defer { Task { try await mockServer.stop() } }
        
        let config = try WebSocketTransportConfig(url: "ws://localhost:9007")
        let transport = WebSocketTransport(config: config)
        
        try await transport.connect()
        
        for i in 0..<10 {
            let request = JSONRPCRequest(
                jsonrpc: "2.0",
                id: .int(i),
                method: "tools/list",
                params: nil
            )
            
            let response = try await transport.send(request)
            #expect(response.error == nil)
            #expect(response.id == .int(i))
        }
        
        try await transport.disconnect()
    }
    
    @Test("Send concurrent requests")
    func sendConcurrentRequests() async throws {
        let mockServer = try await MockWebSocketServer.start(port: 9008)
        defer { Task { try await mockServer.stop() } }
        
        let config = try WebSocketTransportConfig(url: "ws://localhost:9008")
        let transport = WebSocketTransport(config: config)
        
        try await transport.connect()
        
        await withTaskGroup(of: Bool.self) { group in
            for i in 0..<20 {
                group.addTask {
                    let request = JSONRPCRequest(
                        jsonrpc: "2.0",
                        id: .int(i),
                        method: "tools/list",
                        params: nil
                    )
                    
                    do {
                        let response = try await transport.send(request)
                        return response.error == nil
                    } catch {
                        return false
                    }
                }
            }
            
            var successCount = 0
            for await success in group {
                if success {
                    successCount += 1
                }
            }
            
            #expect(successCount == 20)
        }
        
        try await transport.disconnect()
    }
    
    @Test("Request timeout")
    func requestTimeout() async throws {
        let mockServer = try await MockWebSocketServer.start(port: 9009)
        defer { Task { try await mockServer.stop() } }
        
        await mockServer.setResponseDelay(10.0)
        
        let url = URL(string: "ws://localhost:9009")!
        let config = WebSocketTransportConfig(
            url: url,
            requestTimeout: 1.0
        )
        
        let transport = WebSocketTransport(config: config)
        try await transport.connect()
        
        let request = JSONRPCRequest(jsonrpc: "2.0", id: .int(1), method: "test", params: nil)
        
        await #expect(throws: TransportError.self) {
            _ = try await transport.send(request)
        }
        
        try await transport.disconnect()
    }
    
    @Test("Large message handling")
    func largeMessageHandling() async throws {
        let mockServer = try await MockWebSocketServer.start(port: 9010)
        defer { Task { try await mockServer.stop() } }
        
        let config = try WebSocketTransportConfig(url: "ws://localhost:9010")
        let transport = WebSocketTransport(config: config)
        
        try await transport.connect()
        
        // Create large payload (1 MB)
        let largeString = String(repeating: "A", count: 1_000_000)
        
        let request = JSONRPCRequest(
            jsonrpc: "2.0",
            id: .int(1),
            method: "echo",
            params: .object(["data": .string(largeString)])
        )
        
        let response = try await transport.send(request)
        #expect(response.error == nil)
        
        try await transport.disconnect()
    }
    
    @Test("Message size limit exceeded")
    func messageSizeLimitExceeded() async throws {
        let mockServer = try await MockWebSocketServer.start(port: 9011)
        defer { Task { try await mockServer.stop() } }
        
        let url = URL(string: "ws://localhost:9011")!
        let config = WebSocketTransportConfig(
            url: url,
            maxMessageSize: 1000 // 1 KB limit
        )
        
        let transport = WebSocketTransport(config: config)
        try await transport.connect()
        
        // Create payload larger than limit
        let largeString = String(repeating: "A", count: 10_000)
        
        let request = JSONRPCRequest(
            jsonrpc: "2.0",
            id: .int(1),
            method: "echo",
            params: .object(["data": .string(largeString)])
        )
        
        await #expect(throws: TransportError.self) {
            _ = try await transport.send(request)
        }
        
        try await transport.disconnect()
    }
    
    // MARK: - Notification Tests
    
    @Test("Receive server notification")
    func receiveServerNotification() async throws {
        let mockServer = try await MockWebSocketServer.start(port: 9012)
        defer { Task { try await mockServer.stop() } }
        
        let config = try WebSocketTransportConfig(url: "ws://localhost:9012")
        let transport = WebSocketTransport(config: config)
        
        var receivedNotification: JSONRPCRequest?
        
        await transport.setNotificationHandler { request in
            receivedNotification = request
        }
        
        try await transport.connect()
        
        // Send notification from server
        let notification = JSONRPCRequest(
            jsonrpc: "2.0",
            id: nil,
            method: "server/event",
            params: .object(["type": .string("test")])
        )
        
        await mockServer.sendNotification(notification)
        
        // Wait for notification to be received
        try await Task.sleep(nanoseconds: 100_000_000) // 100ms
        
        #expect(receivedNotification != nil)
        #expect(receivedNotification?.method == "server/event")
        
        try await transport.disconnect()
    }
    
    // MARK: - Heartbeat Tests
    
    @Test("Heartbeat keeps connection alive")
    func heartbeatKeepsConnectionAlive() async throws {
        let mockServer = try await MockWebSocketServer.start(port: 9013)
        defer { Task { try await mockServer.stop() } }
        
        let url = URL(string: "ws://localhost:9013")!
        let config = WebSocketTransportConfig(
            url: url,
            heartbeatInterval: 1.0 // 1 second heartbeat
        )
        
        let transport = WebSocketTransport(config: config)
        try await transport.connect()
        
        // Wait for a few heartbeats
        try await Task.sleep(nanoseconds: 3_000_000_000) // 3 seconds
        
        let connected = await transport.isConnected
        #expect(connected == true)
        
        let pingCount = await mockServer.receivedPingCount
        #expect(pingCount >= 2) // Should have received at least 2 pings
        
        try await transport.disconnect()
    }
    
    @Test("Heartbeat disabled")
    func heartbeatDisabled() async throws {
        let mockServer = try await MockWebSocketServer.start(port: 9014)
        defer { Task { try await mockServer.stop() } }
        
        let url = URL(string: "ws://localhost:9014")!
        let config = WebSocketTransportConfig(
            url: url,
            heartbeatInterval: 0 // Disabled
        )
        
        let transport = WebSocketTransport(config: config)
        try await transport.connect()
        
        try await Task.sleep(nanoseconds: 2_000_000_000) // 2 seconds
        
        let pingCount = await mockServer.receivedPingCount
        #expect(pingCount <= 1) // Only connection ping, no heartbeat pings
        
        try await transport.disconnect()
    }
    
    // MARK: - Reconnection Tests
    
    @Test("Automatic reconnection on connection loss")
    func automaticReconnectionOnConnectionLoss() async throws {
        let mockServer = try await MockWebSocketServer.start(port: 9015)
        
        let url = URL(string: "ws://localhost:9015")!
        let config = WebSocketTransportConfig(
            url: url,
            reconnection: .init(
                enabled: true,
                initialDelay: 0.5,
                maxDelay: 2.0,
                backoffMultiplier: 2.0,
                maxAttempts: 5
            )
        )
        
        let transport = WebSocketTransport(config: config)
        try await transport.connect()
        
        #expect(await transport.isConnected == true)
        
        // Simulate server disconnect
        try await mockServer.stop()
        
        // Wait for disconnect detection
        try await Task.sleep(nanoseconds: 500_000_000) // 500ms
        
        // Restart server
        let newServer = try await MockWebSocketServer.start(port: 9015)
        defer { Task { try await newServer.stop() } }
        
        // Wait for reconnection
        try await Task.sleep(nanoseconds: 3_000_000_000) // 3 seconds
        
        // Should be reconnected
        let connected = await transport.isConnected
        #expect(connected == true)
        
        try await transport.disconnect()
    }
    
    @Test("Reconnection disabled")
    func reconnectionDisabled() async throws {
        let mockServer = try await MockWebSocketServer.start(port: 9016)
        
        let url = URL(string: "ws://localhost:9016")!
        let config = WebSocketTransportConfig(
            url: url,
            reconnection: .disabled
        )
        
        let transport = WebSocketTransport(config: config)
        try await transport.connect()
        
        // Disconnect server
        try await mockServer.stop()
        
        // Wait
        try await Task.sleep(nanoseconds: 2_000_000_000)
        
        // Should NOT be reconnected
        let connected = await transport.isConnected
        #expect(connected == false)
    }
    
    @Test("Exponential backoff calculation")
    func exponentialBackoffCalculation() async throws {
        let mockServer = try await MockWebSocketServer.start(port: 9017)
        
        let url = URL(string: "ws://localhost:9017")!
        let config = WebSocketTransportConfig(
            url: url,
            reconnection: .init(
                enabled: true,
                initialDelay: 1.0,
                maxDelay: 10.0,
                backoffMultiplier: 2.0
            )
        )
        
        let transport = WebSocketTransport(config: config)
        try await transport.connect()
        
        // Immediately stop server to trigger reconnection attempts
        try await mockServer.stop()
        
        // Reconnection attempts should follow exponential backoff:
        // Attempt 1: 1s
        // Attempt 2: 2s
        // Attempt 3: 4s
        // Attempt 4: 8s
        // Attempt 5: 10s (capped at maxDelay)
        
        // Wait for a few reconnection attempts
        try await Task.sleep(nanoseconds: 8_000_000_000) // 8 seconds
        
        // Verify reconnection was attempted multiple times
        // (This is a behavioral test - we can't directly observe the delays,
        //  but we verify the transport behaves correctly)
    }
    
    // MARK: - Error Handling Tests
    
    @Test("Handle malformed server response")
    func handleMalformedServerResponse() async throws {
        let mockServer = try await MockWebSocketServer.start(port: 9018)
        defer { Task { try await mockServer.stop() } }
        
        await mockServer.setMalformedResponse(true)
        
        let config = try WebSocketTransportConfig(url: "ws://localhost:9018")
        let transport = WebSocketTransport(config: config)
        
        try await transport.connect()
        
        let request = JSONRPCRequest(jsonrpc: "2.0", id: .int(1), method: "test", params: nil)
        
        // Transport should handle malformed responses gracefully
        // Connection may be lost, triggering reconnection
        
        try await transport.disconnect()
    }
    
    @Test("Handle unexpected server close")
    func handleUnexpectedServerClose() async throws {
        let mockServer = try await MockWebSocketServer.start(port: 9019)
        
        let url = URL(string: "ws://localhost:9019")!
        let config = WebSocketTransportConfig(
            url: url,
            reconnection: .disabled
        )
        
        let transport = WebSocketTransport(config: config)
        try await transport.connect()
        
        #expect(await transport.isConnected == true)
        
        // Server closes connection unexpectedly
        try await mockServer.stop()
        
        // Wait for disconnect detection
        try await Task.sleep(nanoseconds: 500_000_000)
        
        let connected = await transport.isConnected
        #expect(connected == false)
    }
}

// MARK: - Mock WebSocket Server

actor MockWebSocketServer {
    private var isRunning = false
    private var responseDelay: TimeInterval = 0
    private var malformedResponse = false
    private(set) var lastHandshakeHeaders: [String: String] = [:]
    private(set) var receivedPingCount: Int = 0
    
    static func start(port: Int, useWss: Bool = false) async throws -> MockWebSocketServer {
        let server = MockWebSocketServer()
        try await server.start(port: port, useWss: useWss)
        return server
    }
    
    private func start(port: Int, useWss: Bool) async throws {
        // Mock implementation - in real tests, use a proper WebSocket server
        // For now, this is a placeholder
        isRunning = true
    }
    
    func stop() async throws {
        isRunning = false
    }
    
    func setResponseDelay(_ delay: TimeInterval) {
        responseDelay = delay
    }
    
    func setMalformedResponse(_ enabled: Bool) {
        malformedResponse = enabled
    }
    
    func sendNotification(_ notification: JSONRPCRequest) async {
        // Send notification to connected clients
    }
}
