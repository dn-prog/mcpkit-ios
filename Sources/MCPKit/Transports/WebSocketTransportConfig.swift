// MCPKit — WebSocket Transport Configuration
// Copyright © 2026 NOCTA DEV LLC. MIT License.

import Foundation

/// Configuration for WebSocket transport.
public struct WebSocketTransportConfig: Sendable {
    /// The WebSocket server URL (ws:// or wss://)
    public let url: URL
    
    /// Request timeout for individual requests (seconds).
    /// Set to 0 to disable timeout.
    public let requestTimeout: TimeInterval
    
    /// Connection timeout (seconds).
    public let connectionTimeout: TimeInterval
    
    /// Heartbeat interval (seconds) for ping/pong to detect dead connections.
    /// Set to 0 to disable heartbeat.
    public let heartbeatInterval: TimeInterval
    
    /// Reconnection configuration.
    public let reconnection: ReconnectionConfig
    
    /// Maximum message size in bytes. Messages larger than this will be rejected.
    public let maxMessageSize: Int
    
    /// Custom HTTP headers to send during WebSocket handshake.
    public let headers: [String: String]
    
    /// TLS/SSL configuration for secure connections (wss://)
    public let tlsConfig: TLSConfig?
    
    public init(
        url: URL,
        requestTimeout: TimeInterval = 30.0,
        connectionTimeout: TimeInterval = 10.0,
        heartbeatInterval: TimeInterval = 30.0,
        reconnection: ReconnectionConfig = .default,
        maxMessageSize: Int = 10 * 1024 * 1024, // 10 MB
        headers: [String: String] = [:],
        tlsConfig: TLSConfig? = nil
    ) {
        self.url = url
        self.requestTimeout = requestTimeout
        self.connectionTimeout = connectionTimeout
        self.heartbeatInterval = heartbeatInterval
        self.reconnection = reconnection
        self.maxMessageSize = maxMessageSize
        self.headers = headers
        self.tlsConfig = tlsConfig
    }
    
    /// Reconnection strategy configuration.
    public struct ReconnectionConfig: Sendable {
        /// Whether to automatically reconnect on connection loss.
        public let enabled: Bool
        
        /// Initial delay before first reconnection attempt (seconds).
        public let initialDelay: TimeInterval
        
        /// Maximum delay between reconnection attempts (seconds).
        public let maxDelay: TimeInterval
        
        /// Multiplier for exponential backoff (e.g., 2.0 doubles the delay each time).
        public let backoffMultiplier: Double
        
        /// Maximum number of reconnection attempts. 0 = unlimited.
        public let maxAttempts: Int
        
        public init(
            enabled: Bool = true,
            initialDelay: TimeInterval = 1.0,
            maxDelay: TimeInterval = 30.0,
            backoffMultiplier: Double = 2.0,
            maxAttempts: Int = 0
        ) {
            self.enabled = enabled
            self.initialDelay = initialDelay
            self.maxDelay = maxDelay
            self.backoffMultiplier = backoffMultiplier
            self.maxAttempts = maxAttempts
        }
        
        public static let `default` = ReconnectionConfig()
        
        public static let disabled = ReconnectionConfig(enabled: false)
    }
    
    /// TLS/SSL configuration for secure WebSocket connections.
    public struct TLSConfig: Sendable {
        /// Allow connections with self-signed certificates (for development only).
        public let allowSelfSigned: Bool
        
        /// Validate the server hostname against the certificate.
        public let validateHostname: Bool
        
        /// Custom CA certificates to trust (DER-encoded).
        public let customCACertificates: [Data]
        
        /// Client certificate for mutual TLS (PKCS#12 format).
        public let clientCertificate: Data?
        
        /// Password for client certificate.
        public let clientCertificatePassword: String?
        
        public init(
            allowSelfSigned: Bool = false,
            validateHostname: Bool = true,
            customCACertificates: [Data] = [],
            clientCertificate: Data? = nil,
            clientCertificatePassword: String? = nil
        ) {
            self.allowSelfSigned = allowSelfSigned
            self.validateHostname = validateHostname
            self.customCACertificates = customCACertificates
            self.clientCertificate = clientCertificate
            self.clientCertificatePassword = clientCertificatePassword
        }
        
        /// Default secure TLS configuration (recommended for production).
        public static let secure = TLSConfig()
        
        /// Permissive TLS configuration for development/testing.
        public static let development = TLSConfig(
            allowSelfSigned: true,
            validateHostname: false
        )
    }
}

// MARK: - Convenience Initializers

extension WebSocketTransportConfig {
    /// Create a basic configuration with just a URL.
    public init(url: String) throws {
        guard let parsedURL = URL(string: url) else {
            throw URLError(.badURL)
        }
        self.init(url: parsedURL)
    }
    
    /// Create a secure configuration for production use.
    public static func secure(url: URL, authToken: String? = nil) -> WebSocketTransportConfig {
        var headers: [String: String] = [:]
        if let token = authToken {
            headers["Authorization"] = "Bearer \(token)"
        }
        
        return WebSocketTransportConfig(
            url: url,
            headers: headers,
            tlsConfig: .secure
        )
    }
    
    /// Create a development configuration with relaxed security.
    public static func development(url: URL) -> WebSocketTransportConfig {
        WebSocketTransportConfig(
            url: url,
            tlsConfig: .development
        )
    }
}
