// MCPKit — gRPC Transport Configuration
// Copyright © 2026 NOCTA DEV LLC. MIT License.

import Foundation
import GRPC

/// Configuration for gRPC-based MCP transport.
///
/// Features:
/// - Bidirectional streaming with Protocol Buffers
/// - TLS/SSL support
/// - Custom metadata (headers)
/// - Connection keepalive
/// - Request timeout handling
public struct GRPCTransportConfig: Sendable {
    
    // MARK: - Connection Settings
    
    /// Target host (e.g., "localhost" or "mcp.example.com")
    public let host: String
    
    /// Target port (e.g., 50051)
    public let port: Int
    
    /// Use TLS/SSL for secure connections
    public let useTLS: Bool
    
    /// Custom metadata (headers) to send with requests
    public let metadata: [String: String]
    
    // MARK: - Timeout Settings
    
    /// Connection timeout in seconds (default: 10s)
    public let connectionTimeout: TimeInterval
    
    /// Request timeout in seconds (default: 30s)
    public let requestTimeout: TimeInterval
    
    // MARK: - Keepalive Settings
    
    /// Keepalive configuration
    public let keepalive: KeepaliveConfig
    
    // MARK: - TLS Settings
    
    /// TLS configuration (only used when useTLS is true)
    public let tlsConfig: TLSConfig?
    
    // MARK: - Initialization
    
    public init(
        host: String,
        port: Int,
        useTLS: Bool = false,
        metadata: [String: String] = [:],
        connectionTimeout: TimeInterval = 10.0,
        requestTimeout: TimeInterval = 30.0,
        keepalive: KeepaliveConfig = .default,
        tlsConfig: TLSConfig? = nil
    ) {
        self.host = host
        self.port = port
        self.useTLS = useTLS
        self.metadata = metadata
        self.connectionTimeout = connectionTimeout
        self.requestTimeout = requestTimeout
        self.keepalive = keepalive
        self.tlsConfig = tlsConfig
    }
    
    // MARK: - Convenience Initializers
    
    /// Create a secure gRPC transport config with TLS
    public static func secure(
        host: String,
        port: Int = 443,
        metadata: [String: String] = [:]
    ) -> GRPCTransportConfig {
        GRPCTransportConfig(
            host: host,
            port: port,
            useTLS: true,
            metadata: metadata,
            tlsConfig: TLSConfig(
                certificateVerification: .fullVerification,
                trustRoots: .systemDefault
            )
        )
    }
    
    /// Create an insecure gRPC transport config for local development
    public static func insecure(
        host: String = "localhost",
        port: Int = 50051,
        metadata: [String: String] = [:]
    ) -> GRPCTransportConfig {
        GRPCTransportConfig(
            host: host,
            port: port,
            useTLS: false,
            metadata: metadata
        )
    }
    
    // MARK: - Nested Types
    
    /// Keepalive configuration for connection health monitoring
    public struct KeepaliveConfig: Sendable {
        /// Interval between keepalive pings (default: 30s)
        public let interval: TimeInterval
        
        /// Timeout for keepalive pings (default: 10s)
        public let timeout: TimeInterval
        
        /// Allow keepalive without active calls
        public let permitWithoutCalls: Bool
        
        public init(
            interval: TimeInterval = 30.0,
            timeout: TimeInterval = 10.0,
            permitWithoutCalls: Bool = true
        ) {
            self.interval = interval
            self.timeout = timeout
            self.permitWithoutCalls = permitWithoutCalls
        }
        
        public static let `default` = KeepaliveConfig()
        
        public static let disabled = KeepaliveConfig(
            interval: .infinity,
            timeout: .infinity,
            permitWithoutCalls: false
        )
    }
    
    /// TLS configuration for secure connections
    public struct TLSConfig: Sendable {
        /// Certificate verification mode
        public let certificateVerification: CertificateVerification
        
        /// Trust roots for certificate validation
        public let trustRoots: TrustRoots
        
        /// Custom certificate chain (optional)
        public let certificateChain: String?
        
        /// Private key (optional)
        public let privateKey: String?
        
        public init(
            certificateVerification: CertificateVerification = .fullVerification,
            trustRoots: TrustRoots = .systemDefault,
            certificateChain: String? = nil,
            privateKey: String? = nil
        ) {
            self.certificateVerification = certificateVerification
            self.trustRoots = trustRoots
            self.certificateChain = certificateChain
            self.privateKey = privateKey
        }
    }
    
    /// Certificate verification mode
    public enum CertificateVerification: Sendable {
        /// Full certificate verification (production)
        case fullVerification
        
        /// No certificate verification (development only - insecure!)
        case noVerification
    }
    
    /// Trust roots for certificate validation
    public enum TrustRoots: Sendable {
        /// Use system default trust roots
        case systemDefault
        
        /// Use custom PEM-encoded certificates
        case custom(String)
    }
}
