// MCPKit — WebSocket Transport Implementation
// Copyright © 2026 NOCTA DEV LLC. MIT License.

import Foundation

/// WebSocket-based transport for real-time, bidirectional MCP communication.
///
/// Features:
/// - Automatic reconnection with exponential backoff
/// - Heartbeat/ping-pong for connection health monitoring
/// - Message framing for JSON-RPC protocol
/// - TLS/SSL support for secure connections (wss://)
/// - Request/response correlation with timeout handling
///
/// Example:
/// ```swift
/// let config = WebSocketTransportConfig(url: URL(string: "wss://mcp.example.com")!)
/// let transport = WebSocketTransport(config: config)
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
public actor WebSocketTransport: MCPTransport {
    
    // MARK: - Properties
    
    private let config: WebSocketTransportConfig
    private var webSocketTask: URLSessionWebSocketTask?
    private var session: URLSession?
    private var isConnectedState: Bool = false
    private var notificationHandler: (@Sendable (JSONRPCRequest) async -> Void)?
    
    // Request/response tracking
    private var pendingRequests: [String: PendingRequest] = [:]
    private var nextRequestID: Int = 1
    
    // Reconnection state
    private var reconnectionTask: Task<Void, Never>?
    private var reconnectionAttempts: Int = 0
    private var isReconnecting: Bool = false
    
    // Heartbeat state
    private var heartbeatTask: Task<Void, Never>?
    private var lastPongReceived: Date = Date()
    
    // Background tasks
    private var receiveTask: Task<Void, Never>?
    
    // MARK: - Initialization
    
    public init(config: WebSocketTransportConfig) {
        self.config = config
    }
    
    deinit {
        // Clean up tasks on deallocation
        heartbeatTask?.cancel()
        receiveTask?.cancel()
        reconnectionTask?.cancel()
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
        
        // Cancel all background tasks
        heartbeatTask?.cancel()
        heartbeatTask = nil
        
        receiveTask?.cancel()
        receiveTask = nil
        
        reconnectionTask?.cancel()
        reconnectionTask = nil
        
        // Close WebSocket
        let closeCode = URLSessionWebSocketTask.CloseCode.goingAway
        webSocketTask?.cancel(with: closeCode, reason: "Client disconnect".data(using: .utf8))
        webSocketTask = nil
        
        session?.invalidateAndCancel()
        session = nil
        
        isConnectedState = false
        isReconnecting = false
        reconnectionAttempts = 0
        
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
        
        // Serialize request
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let data = try encoder.encode(requestWithID)
        
        guard data.count <= config.maxMessageSize else {
            throw TransportError.sendFailed(
                underlying: NSError(
                    domain: "MCPKit.WebSocketTransport",
                    code: -1,
                    userInfo: [NSLocalizedDescriptionKey: "Message size exceeds maximum (\(config.maxMessageSize) bytes)"]
                )
            )
        }
        
        // Store pending request
        let requestIDString = String(describing: requestID)
        
        return try await withTimeout(config.requestTimeout) {
            try await withCheckedThrowingContinuation { continuation in
                Task {
                    let pending = PendingRequest(continuation: continuation, sentAt: Date())
                    await self.storePendingRequest(id: requestIDString, request: pending)
                    
                    // Send message
                    let message = URLSessionWebSocketTask.Message.string(String(data: data, encoding: .utf8)!)
                    do {
                        try await self.sendWebSocketMessage(message, requestID: requestIDString)
                    } catch {
                        await self.handleSendError(requestID: requestIDString, error: error)
                    }
                }
            }
        }
    }
    
    private func storePendingRequest(id: String, request: PendingRequest) {
        pendingRequests[id] = request
    }
    
    private func sendWebSocketMessage(_ message: URLSessionWebSocketTask.Message, requestID: String) async throws {
        guard let wsTask = webSocketTask else {
            throw TransportError.notConnected
        }
        
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            wsTask.send(message) { error in
                if let error = error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            }
        }
    }
    
    public func setNotificationHandler(_ handler: @escaping @Sendable (JSONRPCRequest) async -> Void) {
        self.notificationHandler = handler
    }
    
    // MARK: - Connection Management
    
    private func performConnection() async throws {
        // Create URL request with custom headers
        var request = URLRequest(url: config.url, timeoutInterval: config.connectionTimeout)
        
        for (key, value) in config.headers {
            request.setValue(value, forHTTPHeaderField: key)
        }
        
        // Create URLSession with TLS configuration
        let sessionConfig = URLSessionConfiguration.default
        let session = URLSession(configuration: sessionConfig, delegate: TLSDelegate(config: config.tlsConfig), delegateQueue: nil)
        self.session = session
        
        // Create WebSocket task
        let wsTask = session.webSocketTask(with: request)
        self.webSocketTask = wsTask
        
        // Start connection with timeout
        wsTask.resume()
        
        // Wait for connection to establish
        try await withTimeout(config.connectionTimeout) {
            // Send a test ping to verify connection
            try await self.sendPing()
            await self.markAsConnected()
        }
    }
    
    private func markAsConnected() {
        isConnectedState = true
        reconnectionAttempts = 0
        lastPongReceived = Date()
        
        // Start receive loop
        startReceiveLoop()
        
        // Start heartbeat if configured
        if config.heartbeatInterval > 0 {
            startHeartbeat()
        }
    }
    
    private func startReceiveLoop() {
        receiveTask?.cancel()
        receiveTask = Task { [weak self] in
            while let self = self, await self.isConnected, !Task.isCancelled {
                do {
                    try await self.receiveMessage()
                } catch {
                    // Connection lost or error occurred
                    await self.handleConnectionLoss(error: error)
                    break
                }
            }
        }
    }
    
    private func receiveMessage() async throws {
        guard let wsTask = webSocketTask else {
            throw TransportError.notConnected
        }
        
        let message = try await wsTask.receive()
        
        switch message {
        case .data(let data):
            try await processMessage(data: data)
            
        case .string(let text):
            guard let data = text.data(using: .utf8) else {
                throw TransportError.invalidResponse
            }
            try await processMessage(data: data)
            
        @unknown default:
            break
        }
    }
    
    private func processMessage(data: Data) async throws {
        guard data.count <= config.maxMessageSize else {
            throw TransportError.receiveFailed(
                underlying: NSError(
                    domain: "MCPKit.WebSocketTransport",
                    code: -1,
                    userInfo: [NSLocalizedDescriptionKey: "Received message exceeds maximum size"]
                )
            )
        }
        
        let decoder = JSONDecoder()
        
        // Try to decode as response first
        if let response = try? decoder.decode(JSONRPCResponse.self, from: data) {
            handleResponse(response)
            return
        }
        
        // Try to decode as request (server-initiated notification or request)
        if let request = try? decoder.decode(JSONRPCRequest.self, from: data) {
            await handleNotification(request)
            return
        }
        
        throw TransportError.invalidResponse
    }
    
    private func handleResponse(_ response: JSONRPCResponse) {
        guard let id = response.id else { return }
        
        let idString = String(describing: id)
        
        guard let pending = pendingRequests.removeValue(forKey: idString) else {
            // Response for unknown request - ignore
            return
        }
        
        pending.continuation.resume(returning: response)
    }
    
    private func handleNotification(_ request: JSONRPCRequest) async {
        // Call notification handler if set
        if let handler = notificationHandler {
            await handler(request)
        }
    }
    
    private func handleSendError(requestID: String, error: Error) {
        if let pending = pendingRequests.removeValue(forKey: requestID) {
            pending.continuation.resume(throwing: TransportError.sendFailed(underlying: error))
        }
    }
    
    // MARK: - Heartbeat / Ping-Pong
    
    private func startHeartbeat() {
        heartbeatTask?.cancel()
        heartbeatTask = Task { [weak self] in
            while let self = self, await self.isConnected, !Task.isCancelled {
                do {
                    // Send ping
                    try await self.sendPing()
                    
                    // Wait for heartbeat interval
                    let heartbeatInterval = await self.config.heartbeatInterval
                    try await Task.sleep(nanoseconds: UInt64(heartbeatInterval * 1_000_000_000))
                    
                    // Check if we received pong recently
                    let lastPong = await self.lastPongReceived
                    let timeSinceLastPong = Date().timeIntervalSince(lastPong)
                    if timeSinceLastPong > (heartbeatInterval * 2) {
                        // No pong received - connection is dead
                        throw TransportError.timeout
                    }
                } catch {
                    if !Task.isCancelled {
                        await self.handleConnectionLoss(error: error)
                    }
                    break
                }
            }
        }
    }
    
    private func sendPing() async throws {
        guard let wsTask = webSocketTask else {
            throw TransportError.notConnected
        }
        
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            wsTask.sendPing { error in
                if let error = error {
                    continuation.resume(throwing: error)
                } else {
                    Task {
                        await self.updateLastPongReceived()
                        continuation.resume()
                    }
                }
            }
        }
    }
    
    private func updateLastPongReceived() {
        lastPongReceived = Date()
    }
    
    // MARK: - Reconnection
    
    private func handleConnectionLoss(error: Error) {
        isConnectedState = false
        
        // Cancel tasks
        receiveTask?.cancel()
        receiveTask = nil
        
        heartbeatTask?.cancel()
        heartbeatTask = nil
        
        // Fail pending requests
        for (_, pending) in pendingRequests {
            pending.continuation.resume(throwing: TransportError.disconnected)
        }
        pendingRequests.removeAll()
        
        // Attempt reconnection if enabled
        if config.reconnection.enabled && !isReconnecting {
            startReconnection()
        }
    }
    
    private func startReconnection() {
        guard !isReconnecting else { return }
        isReconnecting = true
        
        reconnectionTask?.cancel()
        reconnectionTask = Task { [weak self] in
            guard let self = self else { return }
            
            while await self.isReconnecting, !Task.isCancelled {
                let maxAttempts = self.config.reconnection.maxAttempts
                let currentAttempts = await self.reconnectionAttempts
                if maxAttempts > 0, currentAttempts >= maxAttempts {
                    // Max attempts reached
                    await self.stopReconnection()
                    break
                }
                
                // Calculate delay with exponential backoff
                let delay = await self.calculateReconnectionDelay()
                
                do {
                    try await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
                    
                    // Attempt to reconnect
                    try await self.performConnection()
                    
                    // Success - reset state
                    await self.stopReconnection()
                    break
                } catch {
                    await self.incrementReconnectionAttempts()
                }
            }
        }
    }
    
    private func incrementReconnectionAttempts() {
        reconnectionAttempts += 1
    }
    
    private func stopReconnection() {
        isReconnecting = false
        reconnectionAttempts = 0
        reconnectionTask?.cancel()
        reconnectionTask = nil
    }
    
    private func calculateReconnectionDelay() -> TimeInterval {
        let baseDelay = self.config.reconnection.initialDelay
        let multiplier = self.config.reconnection.backoffMultiplier
        let maxDelay = self.config.reconnection.maxDelay
        
        let delay = baseDelay * pow(multiplier, Double(self.reconnectionAttempts))
        return min(delay, maxDelay)
    }
    
    // MARK: - Helper Types
    
    private struct PendingRequest {
        let continuation: CheckedContinuation<JSONRPCResponse, Error>
        let sentAt: Date
    }
}

// MARK: - TLS Delegate

private final class TLSDelegate: NSObject, URLSessionDelegate, @unchecked Sendable {
    let tlsConfig: WebSocketTransportConfig.TLSConfig?
    
    init(config: WebSocketTransportConfig.TLSConfig?) {
        self.tlsConfig = config
        super.init()
    }
    
    func urlSession(
        _ session: URLSession,
        didReceive challenge: URLAuthenticationChallenge,
        completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
    ) {
        guard let tlsConfig = tlsConfig else {
            completionHandler(.performDefaultHandling, nil)
            return
        }
        
        if challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust {
            if tlsConfig.allowSelfSigned {
                if let serverTrust = challenge.protectionSpace.serverTrust {
                    let credential = URLCredential(trust: serverTrust)
                    completionHandler(.useCredential, credential)
                    return
                }
            }
        }
        
        completionHandler(.performDefaultHandling, nil)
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
