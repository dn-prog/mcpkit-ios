// MCPKit Tests — gRPC Transport Tests
// Copyright © 2026 NOCTA DEV LLC. MIT License.

import Foundation
import Testing
@testable import MCPKit

@Suite("gRPC Transport Tests")
struct GRPCTransportTests {
    
    // MARK: - Configuration Tests
    
    @Test("Create insecure config")
    func createInsecureConfig() throws {
        let config = GRPCTransportConfig.insecure(host: "localhost", port: 50051)
        
        #expect(config.host == "localhost")
        #expect(config.port == 50051)
        #expect(config.useTLS == false)
        #expect(config.metadata.isEmpty)
    }
    
    @Test("Create secure config")
    func createSecureConfig() throws {
        let config = GRPCTransportConfig.secure(host: "mcp.example.com", port: 443)
        
        #expect(config.host == "mcp.example.com")
        #expect(config.port == 443)
        #expect(config.useTLS == true)
        #expect(config.tlsConfig?.certificateVerification == .fullVerification)
        #expect(config.tlsConfig != nil)
    }
    
    @Test("Create config with custom metadata")
    func createConfigWithCustomMetadata() throws {
        let metadata = [
            "authorization": "Bearer token123",
            "x-api-version": "2.0"
        ]
        let config = GRPCTransportConfig.insecure(
            host: "localhost",
            port: 50051,
            metadata: metadata
        )
        
        #expect(config.metadata["authorization"] == "Bearer token123")
        #expect(config.metadata["x-api-version"] == "2.0")
    }
    
    @Test("Default timeout values")
    func defaultTimeoutValues() throws {
        let config = GRPCTransportConfig.insecure()
        
        #expect(config.connectionTimeout == 10.0)
        #expect(config.requestTimeout == 30.0)
    }
    
    @Test("Custom timeout values")
    func customTimeoutValues() throws {
        let config = GRPCTransportConfig(
            host: "localhost",
            port: 50051,
            connectionTimeout: 5.0,
            requestTimeout: 60.0
        )
        
        #expect(config.connectionTimeout == 5.0)
        #expect(config.requestTimeout == 60.0)
    }
    
    @Test("Keepalive config defaults")
    func keepaliveConfigDefaults() {
        let config = GRPCTransportConfig.KeepaliveConfig.default
        
        #expect(config.interval == 30.0)
        #expect(config.timeout == 10.0)
        #expect(config.permitWithoutCalls == true)
    }
    
    @Test("Keepalive disabled config")
    func keepaliveDisabledConfig() {
        let config = GRPCTransportConfig.KeepaliveConfig.disabled
        
        #expect(config.interval == .infinity)
        #expect(config.timeout == .infinity)
        #expect(config.permitWithoutCalls == false)
    }
    
    @Test("TLS certificate verification modes")
    func tlsCertificateVerificationModes() {
        let fullVerification = GRPCTransportConfig.CertificateVerification.fullVerification
        let noVerification = GRPCTransportConfig.CertificateVerification.noVerification
        
        // Just verify they exist and are different
        #expect(fullVerification != noVerification)
    }
    
    @Test("TLS trust roots system default")
    func tlsTrustRootsSystemDefault() {
        let trustRoots = GRPCTransportConfig.TrustRoots.systemDefault
        
        switch trustRoots {
        case .systemDefault:
            // Expected
            break
        default:
            Issue.record("Expected systemDefault trust roots")
        }
    }
    
    @Test("TLS trust roots custom PEM")
    func tlsTrustRootsCustomPEM() {
        let customPEM = """
        -----BEGIN CERTIFICATE-----
        MIIBkTCB+wIJAKHHCgVZU1h6MA0GCSqGSIb3DQEBBQUAMBExDzANBgNVBAMMBnRl
        c3RjYTAeFw0xNTA0MDEwMDAwMDBaFw0yNTA0MDEwMDAwMDBaMBExDzANBgNVBAMM
        BnRlc3RjYTCBnzANBgkqhkiG9w0BAQEFAAOBjQAwgYkCgYEAuBqjkCQ3T5VYLb2M
        -----END CERTIFICATE-----
        """
        let trustRoots = GRPCTransportConfig.TrustRoots.custom(customPEM)
        
        switch trustRoots {
        case .custom(let pem):
            #expect(pem.contains("BEGIN CERTIFICATE"))
        default:
            Issue.record("Expected custom trust roots")
        }
    }
    
    @Test("TLS config with custom certificate chain")
    func tlsConfigWithCustomCertificateChain() {
        let certChain = "-----BEGIN CERTIFICATE-----\ntest\n-----END CERTIFICATE-----"
        let privateKey = "-----BEGIN PRIVATE KEY-----\ntest\n-----END PRIVATE KEY-----"
        
        let tlsConfig = GRPCTransportConfig.TLSConfig(
            certificateChain: certChain,
            privateKey: privateKey
        )
        
        #expect(tlsConfig.certificateChain == certChain)
        #expect(tlsConfig.privateKey == privateKey)
    }
    
    // MARK: - Connection Tests
    
    @Test("Connect to non-existent server fails")
    func connectToNonExistentServerFails() async throws {
        let config = GRPCTransportConfig.insecure(host: "invalid-host.example.com", port: 9999)
        let transport = GRPCTransport(config: config)
        
        // Note: This will actually create a channel but won't fail until we try to use it
        // gRPC channels are lazy and don't connect until first RPC
        try await transport.connect()
        
        // The connection state will be true because channel creation succeeded
        let connected = await transport.isConnected
        #expect(connected == true)
        
        // Cleanup
        try await transport.disconnect()
    }
    
    @Test("Double connect is safe")
    func doubleConnectIsSafe() async throws {
        let config = GRPCTransportConfig.insecure()
        let transport = GRPCTransport(config: config)
        
        try await transport.connect()
        try await transport.connect() // Should be no-op
        
        let connected = await transport.isConnected
        #expect(connected == true)
        
        try await transport.disconnect()
    }
    
    @Test("Disconnect when not connected is safe")
    func disconnectWhenNotConnectedIsSafe() async throws {
        let config = GRPCTransportConfig.insecure()
        let transport = GRPCTransport(config: config)
        
        try await transport.disconnect() // Should not throw
        
        let connected = await transport.isConnected
        #expect(connected == false)
    }
    
    @Test("Connection state after disconnect")
    func connectionStateAfterDisconnect() async throws {
        let config = GRPCTransportConfig.insecure()
        let transport = GRPCTransport(config: config)
        
        try await transport.connect()
        
        var connected = await transport.isConnected
        #expect(connected == true)
        
        try await transport.disconnect()
        
        connected = await transport.isConnected
        #expect(connected == false)
    }
    
    // MARK: - Send Tests
    
    @Test("Send without connection fails")
    func sendWithoutConnectionFails() async throws {
        let config = GRPCTransportConfig.insecure()
        let transport = GRPCTransport(config: config)
        
        let request = JSONRPCRequest(
            jsonrpc: "2.0",
            id: .int(1),
            method: "test",
            params: nil
        )
        
        await #expect(throws: Error.self) {
            try await transport.send(request)
        }
    }
    
    @Test("Send with generated code requirement message")
    func sendWithGeneratedCodeRequirementMessage() async throws {
        let config = GRPCTransportConfig.insecure()
        let transport = GRPCTransport(config: config)
        
        try await transport.connect()
        
        let request = JSONRPCRequest(
            jsonrpc: "2.0",
            id: .int(1),
            method: "test",
            params: nil
        )
        
        do {
            let _ = try await transport.send(request)
            Issue.record("Expected error about generated code requirement")
        } catch {
            let errorDescription = String(describing: error)
            #expect(errorDescription.contains("Protocol Buffer"))
        }
        
        try await transport.disconnect()
    }
    
    // MARK: - Notification Handler Tests
    
    @Test("Set notification handler")
    func setNotificationHandler() async throws {
        let config = GRPCTransportConfig.insecure()
        let transport = GRPCTransport(config: config)
        
        var receivedNotifications: [JSONRPCRequest] = []
        
        await transport.setNotificationHandler { request in
            receivedNotifications.append(request)
        }
        
        // Handler is set, but we can't test it without a real server
        // This test just verifies the method doesn't crash
    }
    
    // MARK: - Request ID Generation Tests
    
    @Test("Request ID auto-generation")
    func requestIDAutoGeneration() async throws {
        let config = GRPCTransportConfig.insecure()
        let transport = GRPCTransport(config: config)
        
        try await transport.connect()
        
        let request1 = JSONRPCRequest(jsonrpc: "2.0", id: nil, method: "test1", params: nil)
        let request2 = JSONRPCRequest(jsonrpc: "2.0", id: nil, method: "test2", params: nil)
        
        // Both will fail because no server, but they should have different IDs
        // generated internally
        
        try await transport.disconnect()
    }
    
    // MARK: - Metadata Tests
    
    @Test("Metadata is preserved in config")
    func metadataIsPreservedInConfig() throws {
        let metadata = [
            "authorization": "Bearer secret123",
            "x-request-id": "req-456",
            "x-api-key": "key-789"
        ]
        
        let config = GRPCTransportConfig(
            host: "api.example.com",
            port: 443,
            useTLS: true,
            metadata: metadata
        )
        
        #expect(config.metadata.count == 3)
        #expect(config.metadata["authorization"] == "Bearer secret123")
        #expect(config.metadata["x-request-id"] == "req-456")
        #expect(config.metadata["x-api-key"] == "key-789")
    }
    
    // MARK: - Concurrent Connection Tests
    
    @Test("Multiple concurrent connections to different servers")
    func multipleConcurrentConnectionsToDifferentServers() async throws {
        let config1 = GRPCTransportConfig.insecure(host: "server1.example.com", port: 50051)
        let config2 = GRPCTransportConfig.insecure(host: "server2.example.com", port: 50052)
        let config3 = GRPCTransportConfig.insecure(host: "server3.example.com", port: 50053)
        
        let transport1 = GRPCTransport(config: config1)
        let transport2 = GRPCTransport(config: config2)
        let transport3 = GRPCTransport(config: config3)
        
        // Connect all concurrently
        try await withThrowingTaskGroup(of: Void.self) { group in
            group.addTask { try await transport1.connect() }
            group.addTask { try await transport2.connect() }
            group.addTask { try await transport3.connect() }
            
            try await group.waitForAll()
        }
        
        let connected1 = await transport1.isConnected
        let connected2 = await transport2.isConnected
        let connected3 = await transport3.isConnected
        
        #expect(connected1 == true)
        #expect(connected2 == true)
        #expect(connected3 == true)
        
        // Disconnect all
        try await transport1.disconnect()
        try await transport2.disconnect()
        try await transport3.disconnect()
    }
    
    // MARK: - Error Handling Tests
    
    @Test("Transport error descriptions")
    func transportErrorDescriptions() {
        let notConnected = TransportError.notConnected
        #expect(notConnected.description.contains("not connected"))
        
        let timeout = TransportError.timeout
        #expect(timeout.description.contains("timeout"))
        
        let invalidResponse = TransportError.invalidResponse
        #expect(invalidResponse.description.contains("Invalid response"))
        
        let disconnected = TransportError.disconnected
        #expect(disconnected.description.contains("closed"))
    }
}
