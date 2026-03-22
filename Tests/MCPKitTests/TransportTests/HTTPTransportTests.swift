// MCPKit Tests — HTTP Transport Integration Tests
// Copyright © 2026 NOCTA DEV LLC. MIT License.

import Foundation
import Testing
@testable import MCPKit

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

@Suite("HTTP Transport Tests")
struct HTTPTransportTests {
    
    // MARK: - Connection Tests
    
    @Test("Connect to HTTP server")
    func connectToHTTPServer() async throws {
        let mockServer = try await MockHTTPServer.start(port: 8080)
        defer { Task { try await mockServer.stop() } }
        
        let transport = HTTPTransport(baseURL: "http://localhost:8080")
        
        let request = JSONRPCRequest(
            jsonrpc: "2.0",
            id: .int(1),
            method: "initialize",
            params: nil
        )
        
        let response = try await transport.send(request)
        
        #expect(response.error == nil)
        #expect(response.result != nil)
    }
    
    @Test("Connection to invalid host")
    func connectionToInvalidHost() async throws {
        let transport = HTTPTransport(baseURL: "http://localhost:9999")
        
        let request = JSONRPCRequest(jsonrpc: "2.0", id: .int(1), method: "initialize", params: nil)
        
        await #expect(throws: Error.self) {
            _ = try await transport.send(request)
        }
    }
    
    @Test("HTTPS connection")
    func httpsConnection() async throws {
        // Mock HTTPS server with self-signed cert
        let mockServer = try await MockHTTPServer.start(port: 8443, useHTTPS: true)
        defer { Task { try await mockServer.stop() } }
        
        let transport = HTTPTransport(
            baseURL: "https://localhost:8443",
            allowInsecureCertificates: true
        )
        
        let request = JSONRPCRequest(jsonrpc: "2.0", id: .int(1), method: "initialize", params: nil)
        let response = try await transport.send(request)
        
        #expect(response.error == nil)
    }
    
    // MARK: - Request/Response Cycle Tests
    
    @Test("Simple request/response")
    func simpleRequestResponse() async throws {
        let mockServer = try await MockHTTPServer.start(port: 8081)
        defer { Task { try await mockServer.stop() } }
        
        let transport = HTTPTransport(baseURL: "http://localhost:8081")
        
        let request = JSONRPCRequest(
            jsonrpc: "2.0",
            id: .int(42),
            method: "tools/list",
            params: nil
        )
        
        let response = try await transport.send(request)
        
        #expect(response.id == .int(42))
        #expect(response.error == nil)
    }
    
    @Test("Multiple sequential requests")
    func multipleSequentialRequests() async throws {
        let mockServer = try await MockHTTPServer.start(port: 8082)
        defer { Task { try await mockServer.stop() } }
        
        let transport = HTTPTransport(baseURL: "http://localhost:8082")
        
        for i in 0..<10 {
            let request = JSONRPCRequest(
                jsonrpc: "2.0",
                id: .int(i),
                method: "tools/list",
                params: nil
            )
            
            let response = try await transport.send(request)
            #expect(response.error == nil)
        }
    }
    
    @Test("POST request headers")
    func postRequestHeaders() async throws {
        let mockServer = try await MockHTTPServer.start(port: 8083)
        defer { Task { try await mockServer.stop() } }
        
        let transport = HTTPTransport(baseURL: "http://localhost:8083")
        
        let request = JSONRPCRequest(jsonrpc: "2.0", id: .int(1), method: "initialize", params: nil)
        _ = try await transport.send(request)
        
        // Verify headers were sent correctly
        let lastHeaders = await mockServer.lastRequestHeaders
        #expect(lastHeaders["Content-Type"]?.contains("application/json") == true)
        #expect(lastHeaders["Accept"]?.contains("application/json") == true)
    }
    
    // MARK: - Chunked Encoding Tests
    
    @Test("Send large payload")
    func sendLargePayload() async throws {
        let mockServer = try await MockHTTPServer.start(port: 8084)
        defer { Task { try await mockServer.stop() } }
        
        let transport = HTTPTransport(baseURL: "http://localhost:8084")
        
        // Create 5MB payload
        let largeString = String(repeating: "A", count: 5_000_000)
        
        let request = JSONRPCRequest(
            jsonrpc: "2.0",
            id: .int(1),
            method: "tools/call",
            params: .object([
                "name": .string("echo"),
                "arguments": .object(["data": .string(largeString)])
            ])
        )
        
        let response = try await transport.send(request)
        
        #expect(response.error == nil)
    }
    
    @Test("Receive chunked response")
    func receiveChunkedResponse() async throws {
        let mockServer = try await MockHTTPServer.start(port: 8085)
        defer { Task { try await mockServer.stop() } }
        
        await mockServer.setChunkedEncoding(true)
        
        let transport = HTTPTransport(baseURL: "http://localhost:8085")
        
        let request = JSONRPCRequest(jsonrpc: "2.0", id: .int(1), method: "initialize", params: nil)
        let response = try await transport.send(request)
        
        #expect(response.error == nil)
    }
    
    @Test("Streaming large response")
    func streamingLargeResponse() async throws {
        let mockServer = try await MockHTTPServer.start(port: 8086)
        defer { Task { try await mockServer.stop() } }
        
        // Configure mock to send 10MB response
        await mockServer.setResponseSize(10_000_000)
        
        let transport = HTTPTransport(baseURL: "http://localhost:8086")
        
        let request = JSONRPCRequest(jsonrpc: "2.0", id: .int(1), method: "tools/list", params: nil)
        let response = try await transport.send(request)
        
        #expect(response.error == nil)
    }
    
    // MARK: - Timeout Tests
    
    @Test("Request timeout")
    func requestTimeout() async throws {
        let mockServer = try await MockHTTPServer.start(port: 8087)
        defer { Task { try await mockServer.stop() } }
        
        // Configure server to delay response
        await mockServer.setResponseDelay(10.0)
        
        let transport = HTTPTransport(baseURL: "http://localhost:8087", timeout: 1.0)
        
        let request = JSONRPCRequest(jsonrpc: "2.0", id: .int(1), method: "initialize", params: nil)
        
        await #expect(throws: Error.self) {
            _ = try await transport.send(request)
        }
    }
    
    @Test("Custom timeout per request")
    func customTimeoutPerRequest() async throws {
        let mockServer = try await MockHTTPServer.start(port: 8088)
        defer { Task { try await mockServer.stop() } }
        
        let transport = HTTPTransport(baseURL: "http://localhost:8088", timeout: 30.0)
        
        // Fast request
        let fastRequest = JSONRPCRequest(jsonrpc: "2.0", id: .int(1), method: "initialize", params: nil)
        let fastResponse = try await transport.send(fastRequest, timeout: 5.0)
        #expect(fastResponse.error == nil)
        
        // Slow request with longer timeout
        await mockServer.setResponseDelay(3.0)
        let slowRequest = JSONRPCRequest(jsonrpc: "2.0", id: .int(2), method: "tools/list", params: nil)
        let slowResponse = try await transport.send(slowRequest, timeout: 10.0)
        #expect(slowResponse.error == nil)
    }
    
    @Test("No timeout when disabled")
    func noTimeoutWhenDisabled() async throws {
        let mockServer = try await MockHTTPServer.start(port: 8089)
        defer { Task { try await mockServer.stop() } }
        
        await mockServer.setResponseDelay(2.0)
        
        let transport = HTTPTransport(baseURL: "http://localhost:8089", timeout: 0) // 0 = no timeout
        
        let request = JSONRPCRequest(jsonrpc: "2.0", id: .int(1), method: "initialize", params: nil)
        let response = try await transport.send(request)
        
        #expect(response.error == nil)
    }
    
    // MARK: - Error Handling Tests
    
    @Test("HTTP 500 error")
    func http500Error() async throws {
        let mockServer = try await MockHTTPServer.start(port: 8090)
        defer { Task { try await mockServer.stop() } }
        
        await mockServer.setStatusCode(500)
        
        let transport = HTTPTransport(baseURL: "http://localhost:8090")
        let request = JSONRPCRequest(jsonrpc: "2.0", id: .int(1), method: "initialize", params: nil)
        
        await #expect(throws: Error.self) {
            _ = try await transport.send(request)
        }
    }
    
    @Test("HTTP 404 error")
    func http404Error() async throws {
        let mockServer = try await MockHTTPServer.start(port: 8091)
        defer { Task { try await mockServer.stop() } }
        
        let transport = HTTPTransport(baseURL: "http://localhost:8091/nonexistent")
        let request = JSONRPCRequest(jsonrpc: "2.0", id: .int(1), method: "initialize", params: nil)
        
        await #expect(throws: Error.self) {
            _ = try await transport.send(request)
        }
    }
    
    @Test("Network error recovery")
    func networkErrorRecovery() async throws {
        let mockServer = try await MockHTTPServer.start(port: 8092)
        
        let transport = HTTPTransport(baseURL: "http://localhost:8092")
        
        // First request succeeds
        let request1 = JSONRPCRequest(jsonrpc: "2.0", id: .int(1), method: "initialize", params: nil)
        let response1 = try await transport.send(request1)
        #expect(response1.error == nil)
        
        // Stop server (simulate network failure)
        try await mockServer.stop()
        
        // Second request fails
        await #expect(throws: Error.self) {
            _ = try await transport.send(request1)
        }
        
        // Restart server
        let newServer = try await MockHTTPServer.start(port: 8092)
        defer { Task { try await newServer.stop() } }
        
        // Third request succeeds (recovery)
        let response3 = try await transport.send(request1)
        #expect(response3.error == nil)
    }
    
    @Test("Malformed JSON response")
    func malformedJSONResponse() async throws {
        let mockServer = try await MockHTTPServer.start(port: 8093)
        defer { Task { try await mockServer.stop() } }
        
        await mockServer.setRawResponse("{invalid json")
        
        let transport = HTTPTransport(baseURL: "http://localhost:8093")
        let request = JSONRPCRequest(jsonrpc: "2.0", id: .int(1), method: "initialize", params: nil)
        
        await #expect(throws: Error.self) {
            _ = try await transport.send(request)
        }
    }
    
    // MARK: - Concurrent Request Tests
    
    @Test("Concurrent HTTP requests")
    func concurrentHTTPRequests() async throws {
        let mockServer = try await MockHTTPServer.start(port: 8094)
        defer { Task { try await mockServer.stop() } }
        
        let transport = HTTPTransport(baseURL: "http://localhost:8094")
        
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
            
            #expect(successCount == 20, "All concurrent requests should succeed")
        }
    }
    
    @Test("Connection pooling")
    func connectionPooling() async throws {
        let mockServer = try await MockHTTPServer.start(port: 8095)
        defer { Task { try await mockServer.stop() } }
        
        let transport = HTTPTransport(baseURL: "http://localhost:8095", maxConnections: 5)
        
        // Send 50 requests - should reuse connections
        var responses: [JSONRPCResponse] = []
        
        for i in 0..<50 {
            let request = JSONRPCRequest(jsonrpc: "2.0", id: .int(i), method: "tools/list", params: nil)
            let response = try await transport.send(request)
            responses.append(response)
        }
        
        #expect(responses.count == 50)
        #expect(responses.allSatisfy { $0.error == nil })
        
        // Verify connection reuse
        let connectionCount = await mockServer.uniqueConnectionCount
        #expect(connectionCount <= 5, "Should reuse connections (pool size: 5)")
    }
    
    // MARK: - Authentication Tests
    
    @Test("Bearer token authentication")
    func bearerTokenAuth() async throws {
        let mockServer = try await MockHTTPServer.start(port: 8096)
        defer { Task { try await mockServer.stop() } }
        
        await mockServer.requireAuth(token: "test-token-123")
        
        let transport = HTTPTransport(
            baseURL: "http://localhost:8096",
            authToken: "test-token-123"
        )
        
        let request = JSONRPCRequest(jsonrpc: "2.0", id: .int(1), method: "initialize", params: nil)
        let response = try await transport.send(request)
        
        #expect(response.error == nil)
    }
    
    @Test("Missing authentication")
    func missingAuth() async throws {
        let mockServer = try await MockHTTPServer.start(port: 8097)
        defer { Task { try await mockServer.stop() } }
        
        await mockServer.requireAuth(token: "required-token")
        
        let transport = HTTPTransport(baseURL: "http://localhost:8097")
        
        let request = JSONRPCRequest(jsonrpc: "2.0", id: .int(1), method: "initialize", params: nil)
        
        await #expect(throws: Error.self) {
            _ = try await transport.send(request)
        }
    }
    
    @Test("Custom headers")
    func customHeaders() async throws {
        let mockServer = try await MockHTTPServer.start(port: 8098)
        defer { Task { try await mockServer.stop() } }
        
        let transport = HTTPTransport(
            baseURL: "http://localhost:8098",
            customHeaders: [
                "X-Custom-Header": "custom-value",
                "X-Client-ID": "test-client"
            ]
        )
        
        let request = JSONRPCRequest(jsonrpc: "2.0", id: .int(1), method: "initialize", params: nil)
        _ = try await transport.send(request)
        
        let headers = await mockServer.lastRequestHeaders
        #expect(headers["X-Custom-Header"] == "custom-value")
        #expect(headers["X-Client-ID"] == "test-client")
    }
}

// MARK: - HTTP Transport Implementation

actor HTTPTransport {
    private let baseURL: String
    private let timeout: TimeInterval
    private let session: URLSession
    private let authToken: String?
    private let customHeaders: [String: String]
    
    init(
        baseURL: String,
        timeout: TimeInterval = 30.0,
        maxConnections: Int = 10,
        allowInsecureCertificates: Bool = false,
        authToken: String? = nil,
        customHeaders: [String: String] = [:]
    ) {
        self.baseURL = baseURL
        self.timeout = timeout
        self.authToken = authToken
        self.customHeaders = customHeaders
        
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = timeout
        config.httpMaximumConnectionsPerHost = maxConnections
        
        if allowInsecureCertificates {
            // Note: In production, use proper certificate validation
            // This is for testing only
        }
        
        self.session = URLSession(configuration: config)
    }
    
    func send(_ request: JSONRPCRequest, timeout: TimeInterval? = nil) async throws -> JSONRPCResponse {
        guard let url = URL(string: baseURL) else {
            throw HTTPTransportError.invalidURL
        }
        
        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        urlRequest.setValue("application/json", forHTTPHeaderField: "Accept")
        
        if let authToken = authToken {
            urlRequest.setValue("Bearer \(authToken)", forHTTPHeaderField: "Authorization")
        }
        
        for (key, value) in customHeaders {
            urlRequest.setValue(value, forHTTPHeaderField: key)
        }
        
        if let customTimeout = timeout {
            urlRequest.timeoutInterval = customTimeout
        }
        
        let encoder = JSONEncoder()
        urlRequest.httpBody = try encoder.encode(request)
        
        let (data, response) = try await session.data(for: urlRequest)
        
        guard let httpResponse = response as? HTTPURLResponse else {
            throw HTTPTransportError.invalidResponse
        }
        
        guard (200...299).contains(httpResponse.statusCode) else {
            throw HTTPTransportError.httpError(statusCode: httpResponse.statusCode)
        }
        
        let decoder = JSONDecoder()
        return try decoder.decode(JSONRPCResponse.self, from: data)
    }
}

enum HTTPTransportError: Error {
    case invalidURL
    case invalidResponse
    case httpError(statusCode: Int)
    case timeout
}

// MARK: - Mock HTTP Server

actor MockHTTPServer {
    private var server: HTTPServer?
    private var statusCode: Int = 200
    private var responseDelay: TimeInterval = 0
    private var rawResponse: String?
    private var chunkedEncoding: Bool = false
    private var responseSize: Int = 0
    private var requiredAuthToken: String?
    private(set) var lastRequestHeaders: [String: String] = [:]
    private(set) var uniqueConnectionCount: Int = 0
    
    static func start(port: Int, useHTTPS: Bool = false) async throws -> MockHTTPServer {
        let mock = MockHTTPServer()
        try await mock.start(port: port, useHTTPS: useHTTPS)
        return mock
    }
    
    private func start(port: Int, useHTTPS: Bool) async throws {
        let server = HTTPServer(port: port, useHTTPS: useHTTPS)
        server.requestHandler = { [weak self] request in
            await self?.handleRequest(request) ?? HTTPResponse(statusCode: 500, body: Data())
        }
        try await server.start()
        self.server = server
    }
    
    func stop() async throws {
        try await server?.stop()
        server = nil
    }
    
    func setStatusCode(_ code: Int) {
        statusCode = code
    }
    
    func setResponseDelay(_ delay: TimeInterval) {
        responseDelay = delay
    }
    
    func setRawResponse(_ response: String) {
        rawResponse = response
    }
    
    func setChunkedEncoding(_ enabled: Bool) {
        chunkedEncoding = enabled
    }
    
    func setResponseSize(_ size: Int) {
        responseSize = size
    }
    
    func requireAuth(token: String) {
        requiredAuthToken = token
    }
    
    private func handleRequest(_ request: HTTPRequest) async -> HTTPResponse {
        uniqueConnectionCount += 1
        lastRequestHeaders = request.headers
        
        // Check auth if required
        if let requiredToken = requiredAuthToken {
            guard let authHeader = request.headers["Authorization"],
                  authHeader == "Bearer \(requiredToken)" else {
                return HTTPResponse(statusCode: 401, body: Data())
            }
        }
        
        // Apply delay
        if responseDelay > 0 {
            try? await Task.sleep(nanoseconds: UInt64(responseDelay * 1_000_000_000))
        }
        
        // Return raw response if set
        if let raw = rawResponse {
            let data = raw.data(using: .utf8) ?? Data()
            return HTTPResponse(statusCode: statusCode, body: data, chunked: chunkedEncoding)
        }
        
        // Return large response if size is set
        if responseSize > 0 {
            let largeData = Data(repeating: 65, count: responseSize) // 'A' repeated
            return HTTPResponse(statusCode: statusCode, body: largeData, chunked: chunkedEncoding)
        }
        
        // Default JSON-RPC response
        let response = JSONRPCResponse(
            id: .int(1),
            result: .object([
                "protocolVersion": .string("2024-11-05"),
                "capabilities": .object([:]),
                "serverInfo": .object([
                    "name": .string("MockServer"),
                    "version": .string("1.0.0")
                ])
            ])
        )
        
        let encoder = JSONEncoder()
        let data = (try? encoder.encode(response)) ?? Data()
        
        return HTTPResponse(statusCode: statusCode, body: data, chunked: chunkedEncoding)
    }
}

// MARK: - Simple HTTP Server

struct HTTPRequest {
    let method: String
    let path: String
    let headers: [String: String]
    let body: Data
}

struct HTTPResponse {
    let statusCode: Int
    let body: Data
    let chunked: Bool
    
    init(statusCode: Int, body: Data, chunked: Bool = false) {
        self.statusCode = statusCode
        self.body = body
        self.chunked = chunked
    }
}

actor HTTPServer {
    private let port: Int
    private let useHTTPS: Bool
    var requestHandler: ((HTTPRequest) async -> HTTPResponse)?
    
    init(port: Int, useHTTPS: Bool = false) {
        self.port = port
        self.useHTTPS = useHTTPS
    }
    
    func start() async throws {
        // Simplified mock - in real implementation, use NIO or Foundation networking
        // This is a placeholder for the actual server implementation
    }
    
    func stop() async throws {
        // Stop server
    }
}
