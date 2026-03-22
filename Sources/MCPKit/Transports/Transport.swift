// MCPKit — Transport Protocol
// Copyright © 2026 NOCTA DEV LLC. MIT License.

import Foundation

/// Protocol that all MCP transport layers must conform to.
/// Provides bidirectional JSON-RPC 2.0 message passing.
public protocol MCPTransport: Actor {
    /// Connect to the remote MCP server.
    func connect() async throws
    
    /// Disconnect from the remote MCP server.
    func disconnect() async throws
    
    /// Send a JSON-RPC request and await the response.
    func send(_ request: JSONRPCRequest) async throws -> JSONRPCResponse
    
    /// Set the handler for server-initiated notifications.
    /// MCP servers can send notifications (requests without an ID) at any time.
    func setNotificationHandler(_ handler: @escaping @Sendable (JSONRPCRequest) async -> Void)
    
    /// Current connection state.
    var isConnected: Bool { get async }
}

/// Errors that can occur during transport operations.
public enum TransportError: Error, CustomStringConvertible {
    case notConnected
    case connectionFailed(underlying: Error)
    case sendFailed(underlying: Error)
    case receiveFailed(underlying: Error)
    case timeout
    case invalidResponse
    case disconnected
    
    public var description: String {
        switch self {
        case .notConnected:
            return "Transport is not connected"
        case .connectionFailed(let error):
            return "Connection failed: \(error.localizedDescription)"
        case .sendFailed(let error):
            return "Send failed: \(error.localizedDescription)"
        case .receiveFailed(let error):
            return "Receive failed: \(error.localizedDescription)"
        case .timeout:
            return "Request timed out"
        case .invalidResponse:
            return "Invalid response format"
        case .disconnected:
            return "Connection was closed"
        }
    }
}
