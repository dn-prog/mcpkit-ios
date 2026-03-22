// MCPKit — gRPC Transport Implementation
// Copyright © 2026 NOCTA DEV LLC. MIT License.

import Foundation
import GRPC
import NIOCore
import NIOPosix
import NIOSSL
import SwiftProtobuf

/// gRPC-based transport for bidirectional MCP communication.
///
/// **IMPORTANT:** This transport requires Protocol Buffer code generation.
/// To use this transport:
/// 1. Generate Swift code from `mcp.proto` using `protoc` with the gRPC Swift plugin
/// 2. Add the generated files to your project
/// 3. The transport will use the generated `MCPServiceAsyncClient` for bidirectional streaming
///
/// Features:
/// - Bidirectional streaming using Protocol Buffers
/// - TLS/SSL support for secure connections
/// - Custom metadata (headers) support
/// - Connection keepalive and health monitoring
/// - Request/response correlation with timeout handling
/// - Automatic message framing and serialization
///
/// Example:
/// ```swift
/// let config = GRPCTransportConfig.insecure(host: "localhost", port: 50051)
/// let transport = GRPCTransport(config: config)
///
/// try await transport.connect()
///
/// let request = JSONRPCRequest(
///     jsonrpc: "2.0",
///     id: .int(1),
///     method: "tools/list",
///     params: nil
/// )
///
/// let response = try await transport.send(request)
/// print(response)
/// ```
public actor GRPCTransport: MCPTransport {
    
    // MARK: - Properties
    
    private let config: GRPCTransportConfig
    private var channel: GRPCChannel?
    private var eventLoopGroup: MultiThreadedEventLoopGroup?
    private var isConnectedState: Bool = false
    private var notificationHandler: (@Sendable (JSONRPCRequest) async -> Void)?
    
    // Request/response tracking
    private var pendingRequests: [String: PendingRequest] = [:]
    private var nextRequestID: Int = 1
    
    // Streaming (requires generated protobuf code)
    // private var client: Mcpkit_MCPServiceAsyncClient?
    // private var streamTask: Task<Void, Never>?
    
    // MARK: - Initialization
    
    public init(config: GRPCTransportConfig) {
        self.config = config
    }
    
    deinit {
        // Clean up if needed
    }
    
    // MARK: - MCPTransport Protocol
    
    public var isConnected: Bool {
        isConnectedState
    }
    
    public func connect() async throws {
        guard !isConnectedState else { return }
        
        try await performConnection()
    }
    
    public func disconnect() async throws {
        guard isConnectedState else { return }
        
        // Close channel
        if let channel = channel {
            try await channel.close().get()
        }
        channel = nil
        
        // Shutdown event loop group
        try await eventLoopGroup?.shutdownGracefully()
        eventLoopGroup = nil
        
        isConnectedState = false
        
        // Fail all pending requests
        for (_, pending) in pendingRequests {
            pending.continuation.resume(throwing: TransportError.disconnected)
        }
        pendingRequests.removeAll()
    }
    
    public func send(_ request: JSONRPCRequest) async throws -> JSONRPCResponse {
        guard isConnectedState else {
            throw TransportError.notConnected
        }
        
        // Generate a unique request ID if not present
        let requestID = request.id ?? .int(nextRequestID)
        nextRequestID += 1
        
        let requestWithID = JSONRPCRequest(
            jsonrpc: request.jsonrpc,
            id: requestID,
            method: request.method,
            params: request.params
        )
        
        // Serialize request to JSON
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let data = try encoder.encode(requestWithID)
        
        guard let jsonString = String(data: data, encoding: .utf8) else {
            throw TransportError.sendFailed(
                underlying: NSError(
                    domain: "MCPKit.GRPCTransport",
                    code: -1,
                    userInfo: [NSLocalizedDescriptionKey: "Failed to encode JSON"]
                )
            )
        }
        
        // TODO: Implement actual gRPC streaming with generated protobuf code
        // This requires:
        // 1. Generate code from mcp.proto using protoc + grpc-swift plugin
        // 2. Use the generated MCPServiceAsyncClient
        // 3. Call the Stream method with bidirectional streaming
        
        throw TransportError.sendFailed(
            underlying: NSError(
                domain: "MCPKit.GRPCTransport",
                code: -2,
                userInfo: [NSLocalizedDescriptionKey: "gRPC transport requires generated Protocol Buffer code. See documentation."]
            )
        )
    }
    
    public func setNotificationHandler(_ handler: @escaping @Sendable (JSONRPCRequest) async -> Void) {
        self.notificationHandler = handler
    }
    
    // MARK: - Private Methods
    
    private func performConnection() async throws {
        // Create event loop group
        let group = MultiThreadedEventLoopGroup(numberOfThreads: 1)
        self.eventLoopGroup = group
        
        // Create channel
        let channel: GRPCChannel
        
        if config.useTLS {
            // TLS configuration
            var tlsConfig = TLSConfiguration.makeClientConfiguration()
            
            if let customTLS = self.config.tlsConfig {
                switch customTLS.certificateVerification {
                case .noVerification:
                    tlsConfig.certificateVerification = .none
                case .fullVerification:
                    tlsConfig.certificateVerification = .fullVerification
                }
                
                // Configure trust roots
                switch customTLS.trustRoots {
                case .systemDefault:
                    // Use default system roots
                    break
                case .custom(let pem):
                    tlsConfig.trustRoots = .certificates([try NIOSSLCertificate(bytes: Array(pem.utf8), format: .pem)])
                }
            }
            
            let grpcTLS = GRPCTLSConfiguration.makeClientConfigurationBackedByNIOSSL(configuration: tlsConfig)
            
            channel = try GRPCChannelPool.with(
                target: .host(config.host, port: config.port),
                transportSecurity: .tls(grpcTLS),
                eventLoopGroup: group
            )
        } else {
            // Insecure connection
            channel = try GRPCChannelPool.with(
                target: .host(config.host, port: config.port),
                transportSecurity: .plaintext,
                eventLoopGroup: group
            )
        }
        
        self.channel = channel
        
        // TODO: Initialize generated protobuf client
        // self.client = Mcpkit_MCPServiceAsyncClient(channel: channel)
        
        isConnectedState = true
    }
    
    // MARK: - Helper Types
    
    private struct PendingRequest {
        let continuation: CheckedContinuation<JSONRPCResponse, Error>
        let sentAt: Date
    }
}

// MARK: - Timeout Helper

private func withTimeout<T: Sendable>(
    _ timeout: TimeInterval,
    operation: @escaping @Sendable () async throws -> T
) async throws -> T {
    guard timeout > 0 else {
        return try await operation()
    }
    
    return try await withThrowingTaskGroup(of: T.self) { group in
        group.addTask {
            try await operation()
        }
        
        group.addTask {
            try await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
            throw TransportError.timeout
        }
        
        let result = try await group.next()!
        group.cancelAll()
        return result
    }
}
