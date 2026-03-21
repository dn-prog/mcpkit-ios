// MCPKit Tests — MCPServer Actor Tests
// Copyright © 2026 NOCTA DEV LLC. MIT License.

import Foundation
import Testing
@testable import MCPKit

@Suite("MCPServer Tests")
struct MCPServerTests {
    
    // MARK: - Tool Registration Tests
    
    @Test("Tool registration")
    func toolRegistration() async throws {
        let server = MCPServer(name: "TestServer", version: "1.0.0")
        
        let testTool = MCPToolDefinition(
            name: "test_tool",
            description: "A test tool",
            inputSchema: .object(properties: [:], required: []),
            handler: { _ in .string("OK") }
        )
        
        await server.register(testTool)
        
        // Verify tool is registered by calling tools/list
        let listRequest = JSONRPCRequest(
            jsonrpc: "2.0",
            id: .int(1),
            method: "tools/list",
            params: nil
        )
        
        let response = await server.handle(listRequest)
        
        #expect(response.result != nil)
        guard let result = response.result,
              case .object(let obj) = result,
              let tools = obj["tools"],
              case .array(let toolArray) = tools else {
            Issue.record("Expected tools array in response")
            return
        }
        
        #expect(toolArray.count == 1)
        
        if case .object(let tool) = toolArray.first,
           let name = tool["name"],
           case .string(let nameStr) = name {
            #expect(nameStr == "test_tool")
        } else {
            Issue.record("Expected tool object with name")
        }
    }
    
    @Test("Bulk tool registration")
    func bulkToolRegistration() async throws {
        let server = MCPServer(name: "TestServer")
        
        let tools = [
            MCPToolDefinition(name: "tool1", description: "First", inputSchema: .string, handler: { _ in .null }),
            MCPToolDefinition(name: "tool2", description: "Second", inputSchema: .integer, handler: { _ in .null }),
            MCPToolDefinition(name: "tool3", description: "Third", inputSchema: .boolean, handler: { _ in .null })
        ]
        
        await server.register(tools)
        
        let listRequest = JSONRPCRequest(jsonrpc: "2.0", id: .int(1), method: "tools/list", params: nil)
        let response = await server.handle(listRequest)
        
        guard let result = response.result,
              case .object(let obj) = result,
              let toolsValue = obj["tools"],
              case .array(let toolArray) = toolsValue else {
            Issue.record("Expected tools array")
            return
        }
        
        #expect(toolArray.count == 3)
    }
    
    // MARK: - JSON-RPC Request/Response Dispatch Tests
    
    @Test("Initialize request")
    func initializeRequest() async throws {
        let server = MCPServer(name: "TestServer", version: "2.0.0")
        
        let request = JSONRPCRequest(
            jsonrpc: "2.0",
            id: .int(42),
            method: "initialize",
            params: nil
        )
        
        let response = await server.handle(request)
        
        #expect(response.error == nil)
        #expect(response.result != nil)
        
        guard let result = response.result,
              case .object(let obj) = result else {
            Issue.record("Expected object result")
            return
        }
        
        #expect(obj["protocolVersion"] != nil)
        #expect(obj["capabilities"] != nil)
        #expect(obj["serverInfo"] != nil)
        
        // Verify server name and version
        if case .object(let serverInfo) = obj["serverInfo"],
           case .string(let name) = serverInfo["name"],
           case .string(let version) = serverInfo["version"] {
            #expect(name == "TestServer")
            #expect(version == "2.0.0")
        } else {
            Issue.record("Expected serverInfo with name and version")
        }
    }
    
    @Test("Tools list request")
    func toolsListRequest() async throws {
        let server = MCPServer(name: "TestServer")
        
        // Register some tools
        await server.register([
            MCPToolDefinition(name: "echo", description: "Echo input", inputSchema: .string, handler: { $0 }),
            MCPToolDefinition(name: "double", description: "Double number", inputSchema: .integer, handler: { input in
                if case .int(let n) = input {
                    return .int(n * 2)
                }
                return .null
            })
        ])
        
        let request = JSONRPCRequest(jsonrpc: "2.0", id: .int(1), method: "tools/list", params: nil)
        let response = await server.handle(request)
        
        #expect(response.error == nil)
        #expect(response.result != nil)
        
        guard let result = response.result,
              case .object(let obj) = result,
              case .array(let tools) = obj["tools"] else {
            Issue.record("Expected tools array")
            return
        }
        
        #expect(tools.count == 2)
    }
    
    @Test("Tool call success")
    func toolCallSuccess() async throws {
        let server = MCPServer(name: "TestServer")
        
        let echoTool = MCPToolDefinition(
            name: "echo",
            description: "Echo the input",
            inputSchema: .object(properties: ["message": .string], required: ["message"]),
            handler: { input in
                if let msg = input["message"] {
                    return msg
                }
                return .null
            }
        )
        
        await server.register(echoTool)
        
        let request = JSONRPCRequest(
            jsonrpc: "2.0",
            id: .int(5),
            method: "tools/call",
            params: .object([
                "name": .string("echo"),
                "arguments": .object(["message": .string("Hello, World!")])
            ])
        )
        
        let response = await server.handle(request)
        
        #expect(response.error == nil)
        #expect(response.result != nil)
    }
    
    // MARK: - Error Handling Tests
    
    @Test("Tool not found")
    func toolNotFound() async throws {
        let server = MCPServer(name: "TestServer")
        
        let request = JSONRPCRequest(
            jsonrpc: "2.0",
            id: .int(1),
            method: "tools/call",
            params: .object([
                "name": .string("nonexistent_tool"),
                "arguments": .object([:])
            ])
        )
        
        let response = await server.handle(request)
        
        #expect(response.result == nil)
        #expect(response.error != nil)
        
        if let error = response.error {
            #expect(error.code == -32601) // Method not found
            #expect(error.message.contains("nonexistent_tool"))
        }
    }
    
    @Test("Invalid method name")
    func invalidMethodName() async throws {
        let server = MCPServer(name: "TestServer")
        
        let request = JSONRPCRequest(
            jsonrpc: "2.0",
            id: .int(99),
            method: "invalid/method",
            params: nil
        )
        
        let response = await server.handle(request)
        
        #expect(response.result == nil)
        #expect(response.error != nil)
        
        if let error = response.error {
            #expect(error.code == -32601)
        }
    }
    
    @Test("Missing tool name in call")
    func missingToolNameInCall() async throws {
        let server = MCPServer(name: "TestServer")
        
        let request = JSONRPCRequest(
            jsonrpc: "2.0",
            id: .int(1),
            method: "tools/call",
            params: .object([
                "arguments": .object([:])
            ])
        )
        
        let response = await server.handle(request)
        
        #expect(response.result == nil)
        #expect(response.error != nil)
        
        if let error = response.error {
            #expect(error.code == -32603) // Internal error
            #expect(error.message.contains("Missing tool name"))
        }
    }
    
    @Test("Tool handler throws error")
    func toolHandlerThrowsError() async throws {
        let server = MCPServer(name: "TestServer")
        
        struct CustomError: Error {
            let description: String
        }
        
        let failingTool = MCPToolDefinition(
            name: "failing_tool",
            description: "Always fails",
            inputSchema: .object(properties: [:], required: []),
            handler: { _ in
                throw CustomError(description: "Custom error occurred")
            }
        )
        
        await server.register(failingTool)
        
        let request = JSONRPCRequest(
            jsonrpc: "2.0",
            id: .int(10),
            method: "tools/call",
            params: .object([
                "name": .string("failing_tool"),
                "arguments": .object([:])
            ])
        )
        
        let response = await server.handle(request)
        
        #expect(response.result == nil)
        #expect(response.error != nil)
        
        if let error = response.error {
            #expect(error.code == -32603)
        }
    }
    
    // MARK: - Concurrent Request Handling Tests
    
    @Test("Concurrent tool calls")
    func concurrentToolCalls() async throws {
        let server = MCPServer(name: "TestServer")
        
        let delayTool = MCPToolDefinition(
            name: "delay",
            description: "Delays then returns value",
            inputSchema: .object(properties: ["value": .integer], required: ["value"]),
            handler: { input in
                try await Task.sleep(nanoseconds: 10_000_000) // 10ms
                return input["value"] ?? .null
            }
        )
        
        await server.register(delayTool)
        
        // Execute 10 concurrent requests
        await withTaskGroup(of: JSONRPCResponse.self) { group in
            for i in 0..<10 {
                group.addTask {
                    let request = JSONRPCRequest(
                        jsonrpc: "2.0",
                        id: .int(i),
                        method: "tools/call",
                        params: .object([
                            "name": .string("delay"),
                            "arguments": .object(["value": .int(i)])
                        ])
                    )
                    return await server.handle(request)
                }
            }
            
            var successCount = 0
            for await response in group {
                if response.error == nil {
                    successCount += 1
                }
            }
            
            #expect(successCount == 10, "All concurrent requests should succeed")
        }
    }
    
    @Test("Concurrent different methods")
    func concurrentDifferentMethods() async throws {
        let server = MCPServer(name: "TestServer")
        
        await server.register([
            MCPToolDefinition(name: "tool1", description: "Tool 1", inputSchema: .string, handler: { _ in .string("1") }),
            MCPToolDefinition(name: "tool2", description: "Tool 2", inputSchema: .string, handler: { _ in .string("2") })
        ])
        
        await withTaskGroup(of: Void.self) { group in
            // Mix of initialize, tools/list, and tools/call
            group.addTask {
                _ = await server.handle(JSONRPCRequest(jsonrpc: "2.0", id: .int(1), method: "initialize", params: nil))
            }
            group.addTask {
                _ = await server.handle(JSONRPCRequest(jsonrpc: "2.0", id: .int(2), method: "tools/list", params: nil))
            }
            group.addTask {
                let req = JSONRPCRequest(
                    jsonrpc: "2.0",
                    id: .int(3),
                    method: "tools/call",
                    params: .object(["name": .string("tool1"), "arguments": .object([:])])
                )
                _ = await server.handle(req)
            }
            group.addTask {
                let req = JSONRPCRequest(
                    jsonrpc: "2.0",
                    id: .int(4),
                    method: "tools/call",
                    params: .object(["name": .string("tool2"), "arguments": .object([:])])
                )
                _ = await server.handle(req)
            }
        }
        
        // If we get here without crashing/deadlock, concurrent access is safe
        #expect(Bool(true))
    }
    
    // MARK: - JSONValue Tests
    
    @Test("JSONValue subscript")
    func jsonValueSubscript() {
        let obj = JSONValue.object([
            "name": .string("test"),
            "count": .int(42),
            "active": .bool(true)
        ])
        
        #expect(obj["name"]?.stringValue == "test")
        #expect(obj["count"]?.intValue == 42)
        #expect(obj["missing"] == nil)
    }
    
    @Test("JSONValue conversions")
    func jsonValueConversions() {
        let stringVal = JSONValue.string("hello")
        #expect(stringVal.stringValue == "hello")
        #expect(stringVal.intValue == nil)
        
        let intVal = JSONValue.int(100)
        #expect(intVal.intValue == 100)
        #expect(intVal.doubleValue == 100.0)
        
        let doubleVal = JSONValue.double(3.14)
        #expect(doubleVal.doubleValue == 3.14)
        #expect(doubleVal.intValue == nil)
    }
    
    // MARK: - JSONSchema Encoding/Decoding Tests
    
    @Test("JSONSchema encode and decode")
    func jsonSchemaEncodeDecode() throws {
        let schema = JSONSchema.object(
            properties: [
                "name": .string,
                "age": .integer,
                "active": .boolean,
                "tags": .array(items: .string),
                "metadata": .object(properties: ["key": .string], required: ["key"])
            ],
            required: ["name", "age"]
        )
        
        let encoder = JSONEncoder()
        let data = try encoder.encode(schema)
        
        let decoder = JSONDecoder()
        let decoded = try decoder.decode(JSONSchema.self, from: data)
        
        // Verify structure
        if case .object(let props, let req) = decoded {
            #expect(req.count == 2)
            #expect(req.contains("name"))
            #expect(req.contains("age"))
            #expect(props["name"] != nil)
            #expect(props["tags"] != nil)
        } else {
            Issue.record("Expected object schema")
        }
    }
}
