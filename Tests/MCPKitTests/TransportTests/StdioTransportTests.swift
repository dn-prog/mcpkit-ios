// MCPKit Tests — Stdio Transport Integration Tests
// Copyright © 2026 NOCTA DEV LLC. MIT License.

import Foundation
import Testing
@testable import MCPKit

@Suite("Stdio Transport Tests")
struct StdioTransportTests {
    
    // MARK: - Process Spawn Tests
    
    @Test("Spawn process with stdio transport")
    func spawnProcess() async throws {
        let mockServer = MockStdioServer()
        let process = try await mockServer.spawn()
        
        #expect(process.isRunning)
        
        try await mockServer.shutdown()
        
        #expect(!process.isRunning)
    }
    
    @Test("Process spawn failure handling")
    func processSpawnFailure() async throws {
        let mockServer = MockStdioServer(executablePath: "/nonexistent/path")
        
        await #expect(throws: Error.self) {
            try await mockServer.spawn()
        }
    }
    
    @Test("Multiple process spawns")
    func multipleProcessSpawns() async throws {
        let servers = (0..<3).map { _ in MockStdioServer() }
        
        let processes = try await withThrowingTaskGroup(of: Process.self) { group in
            for server in servers {
                group.addTask {
                    try await server.spawn()
                }
            }
            
            var results: [Process] = []
            for try await process in group {
                results.append(process)
            }
            return results
        }
        
        #expect(processes.count == 3)
        #expect(processes.allSatisfy { $0.isRunning })
        
        // Cleanup
        for server in servers {
            try await server.shutdown()
        }
    }
    
    // MARK: - Bidirectional Communication Tests
    
    @Test("Send initialize request via stdio")
    func sendInitializeRequest() async throws {
        let transport = StdioTransport()
        
        let request = JSONRPCRequest(
            jsonrpc: "2.0",
            id: .int(1),
            method: "initialize",
            params: .object(["protocolVersion": .string("2024-11-05")])
        )
        
        try await transport.send(request)
        let response = try await transport.receive()
        
        #expect(response.error == nil)
        #expect(response.result != nil)
        
        guard let result = response.result,
              case .object(let obj) = result,
              case .string(let version) = obj["protocolVersion"] else {
            Issue.record("Expected protocolVersion in response")
            return
        }
        
        #expect(version == "2024-11-05")
        
        try await transport.close()
    }
    
    @Test("Send tools/list request via stdio")
    func sendToolsListRequest() async throws {
        let transport = StdioTransport()
        
        // Initialize first
        let initRequest = JSONRPCRequest(
            jsonrpc: "2.0",
            id: .int(1),
            method: "initialize",
            params: nil
        )
        try await transport.send(initRequest)
        _ = try await transport.receive()
        
        // Request tools list
        let listRequest = JSONRPCRequest(
            jsonrpc: "2.0",
            id: .int(2),
            method: "tools/list",
            params: nil
        )
        
        try await transport.send(listRequest)
        let response = try await transport.receive()
        
        #expect(response.error == nil)
        #expect(response.result != nil)
        
        guard let result = response.result,
              case .object(let obj) = result,
              case .array(_) = obj["tools"] else {
            Issue.record("Expected tools array in response")
            return
        }
        
        try await transport.close()
    }
    
    @Test("Bidirectional streaming")
    func bidirectionalStreaming() async throws {
        let transport = StdioTransport()
        
        // Send multiple requests and verify responses
        let requests = [
            JSONRPCRequest(jsonrpc: "2.0", id: .int(1), method: "initialize", params: nil),
            JSONRPCRequest(jsonrpc: "2.0", id: .int(2), method: "tools/list", params: nil),
            JSONRPCRequest(jsonrpc: "2.0", id: .int(3), method: "tools/list", params: nil)
        ]
        
        var responses: [JSONRPCResponse] = []
        
        for request in requests {
            try await transport.send(request)
            let response = try await transport.receive()
            responses.append(response)
        }
        
        #expect(responses.count == 3)
        #expect(responses.allSatisfy { $0.error == nil })
        
        try await transport.close()
    }
    
    @Test("Large payload transmission")
    func largePayloadTransmission() async throws {
        let transport = StdioTransport()
        
        // Create a large message (simulate big tool response)
        let largeString = String(repeating: "A", count: 1_000_000) // 1MB
        
        let request = JSONRPCRequest(
            jsonrpc: "2.0",
            id: .int(1),
            method: "tools/call",
            params: .object([
                "name": .string("echo"),
                "arguments": .object(["message": .string(largeString)])
            ])
        )
        
        try await transport.send(request)
        let response = try await transport.receive()
        
        #expect(response.error == nil)
        
        try await transport.close()
    }
    
    // MARK: - Shutdown Tests
    
    @Test("Graceful shutdown")
    func gracefulShutdown() async throws {
        let transport = StdioTransport()
        
        let request = JSONRPCRequest(jsonrpc: "2.0", id: .int(1), method: "initialize", params: nil)
        try await transport.send(request)
        _ = try await transport.receive()
        
        try await transport.close()
        
        #expect(!transport.isConnected)
    }
    
    @Test("Shutdown with pending writes")
    func shutdownWithPendingWrites() async throws {
        let transport = StdioTransport()
        
        // Send request but close before reading response
        let request = JSONRPCRequest(jsonrpc: "2.0", id: .int(1), method: "initialize", params: nil)
        try await transport.send(request)
        
        try await transport.close()
        
        #expect(!transport.isConnected)
    }
    
    @Test("Double shutdown safety")
    func doubleShutdownSafety() async throws {
        let transport = StdioTransport()
        
        try await transport.close()
        
        // Should not throw on second close
        try await transport.close()
        
        #expect(!transport.isConnected)
    }
    
    @Test("Send after shutdown throws")
    func sendAfterShutdownThrows() async throws {
        let transport = StdioTransport()
        try await transport.close()
        
        let request = JSONRPCRequest(jsonrpc: "2.0", id: .int(1), method: "initialize", params: nil)
        
        await #expect(throws: Error.self) {
            try await transport.send(request)
        }
    }
    
    // MARK: - Error Handling Tests
    
    @Test("Broken pipe handling")
    func brokenPipeHandling() async throws {
        let transport = StdioTransport()
        
        // Initialize normally
        let request = JSONRPCRequest(jsonrpc: "2.0", id: .int(1), method: "initialize", params: nil)
        try await transport.send(request)
        _ = try await transport.receive()
        
        // Force kill the underlying process
        try await transport.killProcess()
        
        // Next send should detect broken pipe
        await #expect(throws: Error.self) {
            try await transport.send(request)
        }
    }
    
    @Test("Malformed JSON handling")
    func malformedJSONHandling() async throws {
        let transport = StdioTransport()
        
        // Send malformed JSON
        try await transport.sendRaw("{invalid json}")
        
        // Server should either ignore or send error response
        // We should be able to recover
        let validRequest = JSONRPCRequest(jsonrpc: "2.0", id: .int(1), method: "initialize", params: nil)
        try await transport.send(validRequest)
        let response = try await transport.receive()
        
        #expect(response.error == nil)
        
        try await transport.close()
    }
    
    @Test("Timeout on receive")
    func timeoutOnReceive() async throws {
        let transport = StdioTransport(timeout: 1.0) // 1 second timeout
        
        // Mock server that never responds
        let mockServer = MockStdioServer(responseDelay: 10.0)
        _ = try await mockServer.spawn()
        
        let request = JSONRPCRequest(jsonrpc: "2.0", id: .int(1), method: "initialize", params: nil)
        try await transport.send(request)
        
        await #expect(throws: Error.self) {
            _ = try await transport.receive()
        }
        
        try await mockServer.shutdown()
    }
    
    // MARK: - Concurrent Communication Tests
    
    @Test("Concurrent sends and receives")
    func concurrentSendsAndReceives() async throws {
        let transport = StdioTransport()
        
        await withTaskGroup(of: Void.self) { group in
            for i in 0..<10 {
                group.addTask {
                    let request = JSONRPCRequest(
                        jsonrpc: "2.0",
                        id: .int(i),
                        method: "tools/list",
                        params: nil
                    )
                    
                    do {
                        try await transport.send(request)
                        _ = try await transport.receive()
                    } catch {
                        Issue.record("Request \(i) failed: \(error)")
                    }
                }
            }
        }
        
        try await transport.close()
    }
    
    @Test("Interleaved requests")
    func interleavedRequests() async throws {
        let transport = StdioTransport()
        
        // Send multiple requests without waiting for responses
        for i in 0..<5 {
            let request = JSONRPCRequest(
                jsonrpc: "2.0",
                id: .int(i),
                method: "tools/list",
                params: nil
            )
            try await transport.send(request)
        }
        
        // Now read all responses
        var responses: [JSONRPCResponse] = []
        for _ in 0..<5 {
            let response = try await transport.receive()
            responses.append(response)
        }
        
        #expect(responses.count == 5)
        #expect(responses.allSatisfy { $0.error == nil })
        
        try await transport.close()
    }
    
    // MARK: - Process Lifecycle Tests
    
    @Test("Process restart")
    func processRestart() async throws {
        var transport = StdioTransport()
        
        // First connection
        let request1 = JSONRPCRequest(jsonrpc: "2.0", id: .int(1), method: "initialize", params: nil)
        try await transport.send(request1)
        _ = try await transport.receive()
        
        // Close connection
        try await transport.close()
        
        // Create new transport (restart)
        transport = StdioTransport()
        
        // Second connection should work
        let request2 = JSONRPCRequest(jsonrpc: "2.0", id: .int(2), method: "initialize", params: nil)
        try await transport.send(request2)
        let response2 = try await transport.receive()
        
        #expect(response2.error == nil)
        
        try await transport.close()
    }
    
    @Test("Process crash recovery")
    func processCrashRecovery() async throws {
        var transport = StdioTransport()
        
        // Normal operation
        let request1 = JSONRPCRequest(jsonrpc: "2.0", id: .int(1), method: "initialize", params: nil)
        try await transport.send(request1)
        _ = try await transport.receive()
        
        // Simulate crash
        try await transport.killProcess()
        
        // Detect crash
        let crashed = !transport.isConnected
        #expect(crashed)
        
        // Recreate transport
        transport = StdioTransport()
        
        // Should be able to connect again
        try await transport.send(request1)
        let response = try await transport.receive()
        
        #expect(response.error == nil)
        
        try await transport.close()
    }
}

// MARK: - Mock Stdio Server

/// Mock stdio server for testing
actor MockStdioServer {
    private var process: Process?
    private let executablePath: String
    private let responseDelay: TimeInterval
    
    init(executablePath: String = "/usr/bin/swift", responseDelay: TimeInterval = 0) {
        self.executablePath = executablePath
        self.responseDelay = responseDelay
    }
    
    func spawn() throws -> Process {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executablePath)
        
        let inputPipe = Pipe()
        let outputPipe = Pipe()
        
        process.standardInput = inputPipe
        process.standardOutput = outputPipe
        process.standardError = Pipe()
        
        try process.run()
        
        self.process = process
        return process
    }
    
    func shutdown() async throws {
        process?.terminate()
        process?.waitUntilExit()
        process = nil
    }
}

// MARK: - Stdio Transport Implementation

/// Stdio transport for JSON-RPC communication over stdin/stdout
actor StdioTransport {
    private var process: Process?
    private var inputPipe: Pipe?
    private var outputPipe: Pipe?
    private let timeout: TimeInterval
    
    var isConnected: Bool {
        process?.isRunning ?? false
    }
    
    init(timeout: TimeInterval = 30.0) {
        self.timeout = timeout
    }
    
    func connect(executablePath: String, arguments: [String] = []) async throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executablePath)
        process.arguments = arguments
        
        let inputPipe = Pipe()
        let outputPipe = Pipe()
        
        process.standardInput = inputPipe
        process.standardOutput = outputPipe
        process.standardError = Pipe()
        
        try process.run()
        
        self.process = process
        self.inputPipe = inputPipe
        self.outputPipe = outputPipe
    }
    
    func send(_ request: JSONRPCRequest) async throws {
        guard isConnected, let inputPipe = inputPipe else {
            throw StdioTransportError.notConnected
        }
        
        let encoder = JSONEncoder()
        let data = try encoder.encode(request)
        
        guard var jsonString = String(data: data, encoding: .utf8) else {
            throw StdioTransportError.encodingFailed
        }
        
        jsonString += "\n"
        
        guard let lineData = jsonString.data(using: .utf8) else {
            throw StdioTransportError.encodingFailed
        }
        
        try inputPipe.fileHandleForWriting.write(contentsOf: lineData)
    }
    
    func sendRaw(_ raw: String) async throws {
        guard isConnected, let inputPipe = inputPipe else {
            throw StdioTransportError.notConnected
        }
        
        var line = raw
        if !line.hasSuffix("\n") {
            line += "\n"
        }
        
        guard let data = line.data(using: .utf8) else {
            throw StdioTransportError.encodingFailed
        }
        
        try inputPipe.fileHandleForWriting.write(contentsOf: data)
    }
    
    func receive() async throws -> JSONRPCResponse {
        guard isConnected, let outputPipe = outputPipe else {
            throw StdioTransportError.notConnected
        }
        
        // Read line with timeout
        let task = Task {
            try await withTimeout(timeout) {
                try await self.readLine(from: outputPipe)
            }
        }
        
        let line = try await task.value
        
        guard let data = line.data(using: .utf8) else {
            throw StdioTransportError.decodingFailed
        }
        
        let decoder = JSONDecoder()
        return try decoder.decode(JSONRPCResponse.self, from: data)
    }
    
    private func readLine(from pipe: Pipe) async throws -> String {
        let handle = pipe.fileHandleForReading
        var buffer = Data()
        
        while true {
            let chunk = try handle.read(upToCount: 1024) ?? Data()
            if chunk.isEmpty {
                throw StdioTransportError.connectionClosed
            }
            
            buffer.append(chunk)
            
            if let newlineIndex = buffer.firstIndex(of: UInt8(ascii: "\n")) {
                let line = buffer[..<newlineIndex]
                guard let string = String(data: line, encoding: .utf8) else {
                    throw StdioTransportError.decodingFailed
                }
                return string
            }
        }
    }
    
    func close() async throws {
        inputPipe = nil
        outputPipe = nil
        process?.terminate()
        process = nil
    }
    
    func killProcess() async throws {
        process?.interrupt()
        process = nil
    }
}

enum StdioTransportError: Error {
    case notConnected
    case encodingFailed
    case decodingFailed
    case connectionClosed
    case timeout
}

// MARK: - Timeout Helper

private func withTimeout<T>(_ seconds: TimeInterval, operation: @escaping () async throws -> T) async throws -> T {
    try await withThrowingTaskGroup(of: T.self) { group in
        group.addTask {
            try await operation()
        }
        
        group.addTask {
            try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            throw StdioTransportError.timeout
        }
        
        let result = try await group.next()!
        group.cancelAll()
        return result
    }
}
