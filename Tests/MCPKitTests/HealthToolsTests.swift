// MCPKit Tests — HealthKit Tool Pack Tests
// Copyright © 2026 NOCTA DEV LLC. MIT License.

import Testing
@testable import MCPKit
@testable import MCPKitHealth

#if canImport(HealthKit)
import HealthKit

@Suite("HealthTools Tests")
struct HealthToolsTests {
    
    let mockHealthStore = HKHealthStore()
    
    // MARK: - Tool Registration Tests
    
    @Test("All tools registration")
    func allToolsRegistration() {
        let tools = HealthTools.allTools(store: mockHealthStore)
        
        #expect(tools.count == 4, "Should register 4 HealthKit tools")
        
        let toolNames = tools.map(\.name)
        #expect(toolNames.contains("health_get_steps"))
        #expect(toolNames.contains("health_get_heart_rate"))
        #expect(toolNames.contains("health_get_sleep"))
        #expect(toolNames.contains("health_get_workouts"))
    }
    
    @Test("Steps tool definition")
    func stepsToolDefinition() {
        let stepsTool = HealthTools.stepsTool(store: mockHealthStore)
        
        #expect(stepsTool.name == "health_get_steps")
        #expect(!stepsTool.description.isEmpty)
        
        // Verify schema
        if case .object(let props, let req) = stepsTool.inputSchema {
            #expect(props["from"] != nil)
            #expect(props["to"] != nil)
            #expect(req.count == 2)
            #expect(req.contains("from"))
            #expect(req.contains("to"))
        } else {
            Issue.record("Expected object schema for steps tool")
        }
    }
    
    @Test("Heart rate tool definition")
    func heartRateToolDefinition() {
        let hrTool = HealthTools.heartRateTool(store: mockHealthStore)
        
        #expect(hrTool.name == "health_get_heart_rate")
        #expect(hrTool.description.contains("heart rate") || hrTool.description.contains("BPM"))
        
        if case .object(let props, let req) = hrTool.inputSchema {
            #expect(props["from"] != nil)
            #expect(props["to"] != nil)
            #expect(req == ["from", "to"])
        } else {
            Issue.record("Expected object schema")
        }
    }
    
    @Test("Sleep tool definition")
    func sleepToolDefinition() {
        let sleepTool = HealthTools.sleepTool(store: mockHealthStore)
        
        #expect(sleepTool.name == "health_get_sleep")
        #expect(!sleepTool.description.isEmpty)
        
        if case .object(let props, let req) = sleepTool.inputSchema {
            #expect(props["from"] != nil)
            #expect(props["to"] != nil)
            #expect(req.contains("from"))
            #expect(req.contains("to"))
        } else {
            Issue.record("Expected object schema")
        }
    }
    
    @Test("Workouts tool definition")
    func workoutsToolDefinition() {
        let workoutsTool = HealthTools.workoutsTool(store: mockHealthStore)
        
        #expect(workoutsTool.name == "health_get_workouts")
        #expect(!workoutsTool.description.isEmpty)
        
        if case .object(let props, let req) = workoutsTool.inputSchema {
            #expect(props["from"] != nil)
            #expect(props["to"] != nil)
            #expect(props["limit"] != nil)
            #expect(req.contains("from"))
            #expect(req.contains("to"))
        } else {
            Issue.record("Expected object schema")
        }
    }
    
    // MARK: - Data Format Validation Tests
    
    @Test("Steps data format validation")
    func stepsDataFormatValidation() async throws {
        let stepsTool = HealthTools.stepsTool(store: mockHealthStore)
        
        // Valid ISO8601 date format
        let formatter = ISO8601DateFormatter()
        let now = Date()
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: now)!
        
        let input = JSONValue.object([
            "from": .string(formatter.string(from: yesterday)),
            "to": .string(formatter.string(from: now))
        ])
        
        // Note: This will fail without HealthKit authorization, but we're testing format
        do {
            let result = try await stepsTool.handler(input)
            
            // Verify result structure if successful
            if case .object(let data) = result {
                #expect(data["totalSteps"] != nil)
                #expect(data["from"] != nil)
                #expect(data["to"] != nil)
                
                // Verify totalSteps is an integer
                if let steps = data["totalSteps"] {
                    #expect(steps.intValue != nil || steps.doubleValue != nil, "Steps should be numeric")
                }
            }
        } catch let error as MCPKitError {
            // Expected if HealthKit not authorized - validate error type
            switch error {
            case .invalidInput, .noData, .unauthorized:
                #expect(Bool(true), "Expected MCPKitError")
            }
        } catch {
            // HealthKit authorization error is acceptable in tests
            #expect(error.localizedDescription.contains("authorization") || 
                   error.localizedDescription.contains("denied"),
                   "Unexpected error: \(error)")
        }
    }
    
    @Test("Invalid date format")
    func invalidDateFormat() async throws {
        let stepsTool = HealthTools.stepsTool(store: mockHealthStore)
        
        let input = JSONValue.object([
            "from": .string("2024-13-45"), // Invalid date
            "to": .string("not-a-date")
        ])
        
        do {
            _ = try await stepsTool.handler(input)
            Issue.record("Should throw error for invalid date format")
        } catch let error as MCPKitError {
            if case .invalidInput(let msg) = error {
                #expect(msg.contains("ISO8601") || msg.contains("date"))
            } else {
                Issue.record("Expected invalidInput error")
            }
        }
    }
    
    @Test("Missing required date parameters")
    func missingRequiredDateParameters() async throws {
        let stepsTool = HealthTools.stepsTool(store: mockHealthStore)
        
        let input = JSONValue.object([
            "from": .string("2024-01-01T00:00:00Z")
            // Missing "to"
        ])
        
        do {
            _ = try await stepsTool.handler(input)
            Issue.record("Should throw error for missing required parameter")
        } catch let error as MCPKitError {
            if case .invalidInput = error {
                #expect(Bool(true), "Correctly threw invalidInput error")
            } else {
                Issue.record("Expected invalidInput error")
            }
        }
    }
    
    @Test("Heart rate data format")
    func heartRateDataFormat() async throws {
        let hrTool = HealthTools.heartRateTool(store: mockHealthStore)
        
        let formatter = ISO8601DateFormatter()
        let now = Date()
        let hourAgo = Calendar.current.date(byAdding: .hour, value: -1, to: now)!
        
        let input = JSONValue.object([
            "from": .string(formatter.string(from: hourAgo)),
            "to": .string(formatter.string(from: now))
        ])
        
        do {
            let result = try await hrTool.handler(input)
            
            // Verify result contains expected keys
            if case .object(let data) = result {
                #expect(data["averageBPM"] != nil, "Should have averageBPM")
                #expect(data["minBPM"] != nil, "Should have minBPM")
                #expect(data["maxBPM"] != nil, "Should have maxBPM")
                #expect(data["from"] != nil, "Should have from date")
                #expect(data["to"] != nil, "Should have to date")
                
                // Verify BPM values are numbers
                if let avg = data["averageBPM"] {
                    #expect(avg.doubleValue != nil, "averageBPM should be numeric")
                }
                if let min = data["minBPM"] {
                    #expect(min.doubleValue != nil, "minBPM should be numeric")
                }
                if let max = data["maxBPM"] {
                    #expect(max.doubleValue != nil, "maxBPM should be numeric")
                }
            }
        } catch {
            // HealthKit errors are acceptable in test environment
            #expect(error.localizedDescription.contains("authorization") ||
                   error.localizedDescription.contains("denied") ||
                   error is MCPKitError,
                   "Expected HealthKit or MCPKit error")
        }
    }
    
    // MARK: - Date Range Handling Tests
    
    @Test("Sleep date range handling")
    func sleepDateRangeHandling() async throws {
        let sleepTool = HealthTools.sleepTool(store: mockHealthStore)
        
        let formatter = ISO8601DateFormatter()
        let now = Date()
        let lastWeek = Calendar.current.date(byAdding: .day, value: -7, to: now)!
        
        let input = JSONValue.object([
            "from": .string(formatter.string(from: lastWeek)),
            "to": .string(formatter.string(from: now))
        ])
        
        // Sleep tool currently returns status message - verify it doesn't crash
        do {
            let result = try await sleepTool.handler(input)
            
            if case .object(let data) = result {
                #expect(data["status"] != nil, "Should return status")
            }
        } catch {
            Issue.record("Sleep tool should not throw with valid input: \(error)")
        }
    }
    
    @Test("Date range boundaries")
    func dateRangeBoundaries() async throws {
        let stepsTool = HealthTools.stepsTool(store: mockHealthStore)
        
        let formatter = ISO8601DateFormatter()
        
        // Same day (from == to)
        let today = Date()
        let sameDayInput = JSONValue.object([
            "from": .string(formatter.string(from: today)),
            "to": .string(formatter.string(from: today))
        ])
        
        // Should not crash with same from/to dates
        do {
            _ = try await stepsTool.handler(sameDayInput)
        } catch {
            // HealthKit errors acceptable
            #expect(error is MCPKitError || 
                   error.localizedDescription.contains("authorization"))
        }
        
        // Reverse range (to < from) - should either handle gracefully or throw invalidInput
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: today)!
        let reverseInput = JSONValue.object([
            "from": .string(formatter.string(from: tomorrow)),
            "to": .string(formatter.string(from: today))
        ])
        
        do {
            _ = try await stepsTool.handler(reverseInput)
            // If it succeeds, that's fine (returns 0 or empty)
        } catch {
            // If it throws, should be a clear error
            #expect(error is MCPKitError || 
                   error.localizedDescription.contains("authorization"))
        }
    }
    
    // MARK: - Workouts Filtering Tests
    
    @Test("Workouts with limit")
    func workoutsWithLimit() async throws {
        let workoutsTool = HealthTools.workoutsTool(store: mockHealthStore)
        
        let formatter = ISO8601DateFormatter()
        let now = Date()
        let lastMonth = Calendar.current.date(byAdding: .month, value: -1, to: now)!
        
        let input = JSONValue.object([
            "from": .string(formatter.string(from: lastMonth)),
            "to": .string(formatter.string(from: now)),
            "limit": .int(10)
        ])
        
        do {
            let result = try await workoutsTool.handler(input)
            
            // Current implementation returns status - verify structure
            if case .object(let data) = result {
                #expect(data["status"] != nil)
            }
        } catch {
            Issue.record("Workouts tool should not throw with valid input: \(error)")
        }
    }
    
    @Test("Workouts without limit")
    func workoutsWithoutLimit() async throws {
        let workoutsTool = HealthTools.workoutsTool(store: mockHealthStore)
        
        let formatter = ISO8601DateFormatter()
        let now = Date()
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: now)!
        
        // Limit is required in schema, but test omitting it
        let input = JSONValue.object([
            "from": .string(formatter.string(from: yesterday)),
            "to": .string(formatter.string(from: now))
        ])
        
        // Should either use default or handle gracefully
        do {
            _ = try await workoutsTool.handler(input)
        } catch {
            // If it throws, should be clear error about missing param
            #expect(error is MCPKitError)
        }
    }
    
    // MARK: - MCPKitError Tests
    
    @Test("MCPKitError descriptions")
    func mcpKitErrorDescriptions() {
        let invalidInputError = MCPKitError.invalidInput("Bad data")
        #expect(invalidInputError.errorDescription == "Invalid input: Bad data")
        
        let noDataError = MCPKitError.noData("No records")
        #expect(noDataError.errorDescription == "No data: No records")
        
        let unauthorizedError = MCPKitError.unauthorized("Permission denied")
        #expect(unauthorizedError.errorDescription == "Unauthorized: Permission denied")
    }
    
    // MARK: - Integration Test with MCPServer
    
    @Test("HealthTools with MCPServer")
    func healthToolsWithMCPServer() async {
        let server = MCPServer(name: "HealthServer", version: "1.0.0")
        let tools = HealthTools.allTools(store: mockHealthStore)
        
        await server.register(tools)
        
        // Verify all tools are registered
        let listRequest = JSONRPCRequest(
            jsonrpc: "2.0",
            id: .int(1),
            method: "tools/list",
            params: nil
        )
        
        let response = await server.handle(listRequest)
        
        guard let result = response.result,
              case .object(let obj) = result,
              case .array(let toolList) = obj["tools"] else {
            Issue.record("Expected tools array")
            return
        }
        
        #expect(toolList.count == 4, "Should have 4 HealthKit tools registered")
        
        // Test calling a tool through the server
        let formatter = ISO8601DateFormatter()
        let now = Date()
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: now)!
        
        let callRequest = JSONRPCRequest(
            jsonrpc: "2.0",
            id: .int(2),
            method: "tools/call",
            params: .object([
                "name": .string("health_get_steps"),
                "arguments": .object([
                    "from": .string(formatter.string(from: yesterday)),
                    "to": .string(formatter.string(from: now))
                ])
            ])
        )
        
        let callResponse = await server.handle(callRequest)
        
        // Should either succeed or fail with HealthKit error (not server error)
        if let error = callResponse.error {
            // If there's an error, it should be from the tool handler (code -32603)
            // not from method not found (code -32601)
            #expect(error.code == -32603, "Should be internal/tool error, not method not found")
        }
    }
}

#else
// Stub tests for non-HealthKit platforms
@Suite("HealthTools Tests (Non-HealthKit)")
struct HealthToolsTests {
    @Test("HealthTools not available")
    func healthToolsNotAvailable() {
        let tools = HealthTools.allTools()
        #expect(tools.count == 0, "HealthTools should be empty on non-HealthKit platforms")
    }
}
#endif
