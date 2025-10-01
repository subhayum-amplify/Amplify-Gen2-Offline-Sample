# iOS Offline-First Todo App with Amplify Gen2 Setup Guide

This guide will help you integrate offline-first capabilities with local queues into any iOS app using AWS Amplify Gen2 AppSync APIs.

## 📋 Table of Contents

1. [Prerequisites](#prerequisites)
2. [Amplify Backend Setup](#amplify-backend-setup)
3. [iOS Project Setup](#ios-project-setup)
4. [Code Integration](#code-integration)
5. [Testing & Verification](#testing--verification)
6. [Troubleshooting](#troubleshooting)

## 🔧 Prerequisites

### Required Tools
- **Xcode 15.0+** with iOS 17.0+ deployment target
- **Node.js 18+** and npm
- **AWS CLI** configured with appropriate permissions
- **Git** for version control

### AWS Account Setup
- AWS account with programmatic access
- IAM user with permissions for:
  - AppSync
  - DynamoDB
  - CloudFormation
  - S3 (for deployment artifacts)

## 🚀 Amplify Backend Setup

### Step 1: Initialize Amplify Gen2 Project

```bash
# Create new directory for your project
mkdir my-todo-app
cd my-todo-app

# Initialize npm project
npm init -y

# Install Amplify Gen2
npm install @aws-amplify/backend @aws-amplify/backend-cli
```

### Step 2: Create Backend Configuration

Create `amplify/backend.ts`:

```typescript
import { defineBackend } from '@aws-amplify/backend';
import { data } from './data/resource';

const backend = defineBackend({
  data,
});
```

### Step 3: Define Data Schema

Create `amplify/data/resource.ts`:

```typescript
import { type ClientSchema, a, defineData } from '@aws-amplify/backend';

const schema = a.schema({
  Todo: a
    .model({
      content: a.string().required(),
      isDone: a.boolean().default(false),
      timestamp: a.datetime().required(),
      isUploadedToCloud: a.boolean().default(false),
      lastSyncAttempt: a.datetime(),
    })
    .authorization((allow) => [allow.guest()]),
});

export type Schema = ClientSchema<typeof schema>;

export const data = defineData({
  schema,
  authorizationModes: {
    defaultAuthorizationMode: 'identityPool',
  },
});
```

### Step 4: Deploy Backend

```bash
# Deploy to AWS
npx ampx sandbox

# Note: Keep this terminal open - it will watch for changes
# The deployment will generate amplify_outputs.json
```

### Step 5: Generate iOS Models

```bash
# Install Amplify CLI for model generation
npm install -g @aws-amplify/cli

# Generate iOS models (run this after deployment completes)
npx ampx generate graphql-client-code --format modelgen --model-target swift
```

This creates the `AmplifyModels` folder with Swift model files.

## 📱 iOS Project Setup

### Step 1: Create iOS Project

1. Open Xcode
2. Create new iOS project
3. Choose SwiftUI interface
4. Set minimum deployment target to iOS 17.0+

### Step 2: Add Amplify Swift SDK

1. In Xcode: **File → Add Package Dependencies**
2. Enter URL: `https://github.com/aws-amplify/amplify-swift`
3. Select these products:
   - `Amplify`
   - `AWSAPIPlugin`
4. Add to your app target

### Step 3: Add Generated Files

1. **Copy `amplify_outputs.json`** from your backend project root to your iOS project
2. **Add to Xcode**: Right-click project → Add Files → Select `amplify_outputs.json`
3. **Copy `AmplifyModels` folder** to your iOS project
4. **Add to Xcode**: Drag the entire `AmplifyModels` folder into your project

## 💻 Code Integration

### Step 1: Create Core Data Structures

Create `QueuedOperation.swift`:

```swift
import Foundation

struct QueuedOperation: Codable, Identifiable {
    let id: UUID
    let type: OperationType
    let todoId: String?
    let content: String?
    let isDone: Bool?
    let timestamp: Date
    
    init(type: OperationType, todoId: String?, content: String? = nil, isDone: Bool? = nil, timestamp: Date = Date()) {
        self.id = UUID()
        self.type = type
        self.todoId = todoId
        self.content = content
        self.isDone = isDone
        self.timestamp = timestamp
    }
    
    enum OperationType: String, Codable {
        case create, update, delete
    }
}
```

Create `LocalTodo.swift`:

```swift
import Foundation

struct LocalTodo: Codable, Identifiable {
    var id: String
    var content: String
    var isDone: Bool
    var timestamp: Date
    var isUploadedToCloud: Bool
    var lastSyncAttempt: Date?
    var cloudId: String?
    
    init(content: String, isDone: Bool = false) {
        self.id = UUID().uuidString
        self.content = content
        self.isDone = isDone
        self.timestamp = Date()
        self.isUploadedToCloud = false
        self.lastSyncAttempt = nil
        self.cloudId = nil
    }
    
    init(id: String, content: String, isDone: Bool, timestamp: Date, isUploadedToCloud: Bool, lastSyncAttempt: Date? = nil) {
        self.id = id
        self.content = content
        self.isDone = isDone
        self.timestamp = timestamp
        self.isUploadedToCloud = isUploadedToCloud
        self.lastSyncAttempt = lastSyncAttempt
        self.cloudId = id
    }
}
```

### Step 2: Create TodoService

Create `TodoService.swift` - this is the core service that handles offline queues and cloud sync:

```swift
import Foundation
import Amplify
import Network

@MainActor
class TodoService: ObservableObject {
    @Published var todos: [LocalTodo] = []
    @Published var isOnline: Bool = false
    @Published var pendingOperations: Int = 0
    
    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "NetworkMonitor")
    private let userDefaults = UserDefaults.standard
    
    private let todosKey = "local_todos"
    private let queueKey = "operation_queue"
    
    init() {
        loadLocalTodos()
        startNetworkMonitoring()
        loadPendingOperations()
    }
    
    // MARK: - Local Storage Operations
    
    func loadLocalTodos() {
        if let data = userDefaults.data(forKey: todosKey),
           let todos = try? JSONDecoder().decode([LocalTodo].self, from: data) {
            self.todos = todos.sorted { $0.timestamp > $1.timestamp }
        }
    }
    
    private func saveLocalTodos() {
        if let data = try? JSONEncoder().encode(todos) {
            userDefaults.set(data, forKey: todosKey)
        }
    }
    
    func createTodo(content: String, isDone: Bool = false) {
        let newTodo = LocalTodo(content: content, isDone: isDone)
        todos.append(newTodo)
        todos.sort { $0.timestamp > $1.timestamp }
        saveLocalTodos()
        
        queueOperation(.create, todoId: newTodo.id, content: content, isDone: isDone)
        
        if isOnline {
            syncPendingOperations()
        }
    }
    
    func updateTodo(_ todo: LocalTodo, isDone: Bool? = nil) {
        guard let index = todos.firstIndex(where: { $0.id == todo.id }) else { return }
        
        if let isDone = isDone {
            todos[index].isDone = isDone
        }
        
        todos[index].isUploadedToCloud = false
        todos[index].lastSyncAttempt = nil
        
        saveLocalTodos()
        objectWillChange.send()
        
        queueOperation(.update, todoId: todo.id, content: todos[index].content, isDone: todos[index].isDone)
        
        if isOnline {
            syncPendingOperations()
        }
    }
    
    func deleteTodo(_ todo: LocalTodo) {
        todos.removeAll { $0.id == todo.id }
        saveLocalTodos()
        
        queueOperation(.delete, todoId: todo.id)
        
        if isOnline {
            syncPendingOperations()
        }
    }
    
    // MARK: - Queue Operations
    
    private func queueOperation(_ type: QueuedOperation.OperationType, todoId: String, content: String? = nil, isDone: Bool? = nil) {
        let operation = QueuedOperation(
            type: type,
            todoId: todoId,
            content: content,
            isDone: isDone,
            timestamp: Date()
        )
        
        var queue = getOperationQueue()
        queue.append(operation)
        saveOperationQueue(queue)
        updatePendingCount()
    }
    
    private func getOperationQueue() -> [QueuedOperation] {
        if let data = userDefaults.data(forKey: queueKey),
           let queue = try? JSONDecoder().decode([QueuedOperation].self, from: data) {
            return queue
        }
        return []
    }
    
    private func saveOperationQueue(_ queue: [QueuedOperation]) {
        if let data = try? JSONEncoder().encode(queue) {
            userDefaults.set(data, forKey: queueKey)
        }
    }
    
    private func updatePendingCount() {
        pendingOperations = getOperationQueue().count
    }
    
    // MARK: - Cloud Sync Operations
    
    func syncPendingOperations() {
        guard isOnline else { return }
        
        let queue = getOperationQueue()
        guard !queue.isEmpty else { return }
        
        Task {
            var successfulOperations: [QueuedOperation] = []
            var failedOperations: [QueuedOperation] = []
            
            for operation in queue {
                do {
                    try await syncOperation(operation)
                    successfulOperations.append(operation)
                } catch {
                    failedOperations.append(operation)
                }
            }
            
            await MainActor.run {
                self.saveOperationQueue(failedOperations)
                self.updatePendingCount()
            }
        }
    }
    
    private func syncOperation(_ operation: QueuedOperation) async throws {
        switch operation.type {
        case .create:
            if let content = operation.content, let isDone = operation.isDone, let localId = operation.todoId {
                let todo = Todo(
                    content: content,
                    isDone: isDone,
                    timestamp: Temporal.DateTime(operation.timestamp),
                    isUploadedToCloud: true
                )
                
                let result = try await Amplify.API.mutate(request: .create(todo))
                switch result {
                case .success(let createdTodo):
                    await MainActor.run {
                        if let index = self.todos.firstIndex(where: { $0.id == localId }) {
                            self.todos[index].cloudId = createdTodo.id
                            self.todos[index].isUploadedToCloud = true
                            self.todos[index].lastSyncAttempt = Date()
                            self.saveLocalTodos()
                            self.objectWillChange.send()
                        }
                    }
                case .failure(let error):
                    throw error
                }
            }
            
        case .update:
            if let localId = operation.todoId,
               let content = operation.content,
               let isDone = operation.isDone {
                
                let localTodo = todos.first { $0.id == localId }
                let cloudId = localTodo?.cloudId ?? localId
                
                let queryResult = try await Amplify.API.query(request: .get(Todo.self, byId: cloudId))
                switch queryResult {
                case .success(let existingTodo):
                    if let existingTodo = existingTodo {
                        var updatedTodo = existingTodo
                        updatedTodo.content = content
                        updatedTodo.isDone = isDone
                        updatedTodo.isUploadedToCloud = true
                        
                        let updateResult = try await Amplify.API.mutate(request: .update(updatedTodo))
                        switch updateResult {
                        case .success(_):
                            await MainActor.run {
                                if let index = self.todos.firstIndex(where: { $0.id == localId }) {
                                    self.todos[index].isUploadedToCloud = true
                                    self.todos[index].lastSyncAttempt = Date()
                                    self.saveLocalTodos()
                                    self.objectWillChange.send()
                                }
                            }
                        case .failure(let error):
                            throw error
                        }
                    }
                case .failure(let error):
                    throw error
                }
            }
            
        case .delete:
            if let localId = operation.todoId {
                let localTodo = todos.first { $0.id == localId }
                let cloudId = localTodo?.cloudId ?? localId
                
                let queryResult = try await Amplify.API.query(request: .get(Todo.self, byId: cloudId))
                switch queryResult {
                case .success(let existingTodo):
                    if let existingTodo = existingTodo {
                        let deleteResult = try await Amplify.API.mutate(request: .delete(existingTodo))
                        switch deleteResult {
                        case .success(_):
                            break // Todo already removed from local array
                        case .failure(let error):
                            throw error
                        }
                    }
                case .failure(let error):
                    throw error
                }
            }
        }
    }
    
    func loadFromCloud() {
        guard isOnline else { return }
        
        Task {
            do {
                let result = try await Amplify.API.query(request: .list(Todo.self))
                let cloudTodos = try result.get()
                
                await MainActor.run {
                    var mergedTodos: [LocalTodo] = []
                    
                    for cloudTodo in cloudTodos {
                        if let existingIndex = self.todos.firstIndex(where: { $0.cloudId == cloudTodo.id }) {
                            var existingTodo = self.todos[existingIndex]
                            existingTodo.content = cloudTodo.content
                            existingTodo.isDone = cloudTodo.isDone ?? false
                            existingTodo.timestamp = cloudTodo.timestamp.foundationDate
                            existingTodo.isUploadedToCloud = true
                            existingTodo.lastSyncAttempt = Date()
                            mergedTodos.append(existingTodo)
                        } else {
                            let localTodo = LocalTodo(
                                id: cloudTodo.id,
                                content: cloudTodo.content,
                                isDone: cloudTodo.isDone ?? false,
                                timestamp: cloudTodo.timestamp.foundationDate,
                                isUploadedToCloud: true,
                                lastSyncAttempt: Date()
                            )
                            mergedTodos.append(localTodo)
                        }
                    }
                    
                    for localTodo in self.todos {
                        if localTodo.cloudId == nil && !localTodo.isUploadedToCloud {
                            mergedTodos.append(localTodo)
                        }
                    }
                    
                    self.todos = mergedTodos.sorted { $0.timestamp > $1.timestamp }
                    self.saveLocalTodos()
                }
            } catch {
                print("Failed to load from cloud: \(error)")
            }
        }
    }
    
    // MARK: - Network Monitoring
    
    private func startNetworkMonitoring() {
        monitor.pathUpdateHandler = { [weak self] path in
            DispatchQueue.main.async {
                self?.isOnline = path.status == .satisfied
                
                if path.status == .satisfied {
                    self?.syncPendingOperations()
                }
            }
        }
        monitor.start(queue: queue)
    }
}
```

### Step 3: Configure Amplify in App

Update your main App file:

```swift
import SwiftUI
import Amplify
import AWSAPIPlugin

@main
struct MyTodoApp: App {
    
    init() {
        configureAmplify()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
    
    private func configureAmplify() {
        do {
            try Amplify.add(plugin: AWSAPIPlugin())
            
            guard let path = Bundle.main.path(forResource: "amplify_outputs", ofType: "json") else {
                print("Could not find amplify_outputs.json file")
                return
            }
            
            try Amplify.configure(configurationFile: path)
            print("Amplify configured successfully")
        } catch {
            print("Failed to configure Amplify: \(error)")
        }
    }
}
```

### Step 4: Create UI

Create your SwiftUI views using the TodoService:

```swift
import SwiftUI

struct ContentView: View {
    @StateObject private var todoService = TodoService()
    @State private var newTodoContent = ""
    @State private var newTodoIsDone = false

    var body: some View {
        NavigationView {
            VStack {
                // Network status
                HStack {
                    Image(systemName: todoService.isOnline ? "wifi" : "wifi.slash")
                        .foregroundColor(todoService.isOnline ? .green : .red)
                    Text(todoService.isOnline ? "Online" : "Offline")
                        .font(.caption)
                    
                    Spacer()
                    
                    if todoService.pendingOperations > 0 {
                        Text("\(todoService.pendingOperations) pending")
                            .font(.caption)
                            .foregroundColor(.orange)
                    }
                }
                .padding(.horizontal)
                
                // Todo list
                List {
                    ForEach(todoService.todos) { todo in
                        HStack {
                            Button(action: {
                                todoService.updateTodo(todo, isDone: !todo.isDone)
                            }) {
                                Image(systemName: todo.isDone ? "checkmark.circle.fill" : "circle")
                                    .foregroundColor(todo.isDone ? .green : .gray)
                            }
                            .buttonStyle(PlainButtonStyle())
                            
                            VStack(alignment: .leading) {
                                Text(todo.content)
                                    .strikethrough(todo.isDone)
                                Text(todo.timestamp, format: Date.FormatStyle(date: .abbreviated, time: .shortened))
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            
                            Spacer()
                            
                            VStack(alignment: .trailing, spacing: 2) {
                                Image(systemName: todo.isUploadedToCloud ? "cloud.fill" : "cloud.slash")
                                    .foregroundColor(todo.isUploadedToCloud ? .blue : .orange)
                                    .font(.caption)
                                
                                Text(todo.isUploadedToCloud ? "Synced" : "Local")
                                    .font(.caption2)
                                    .foregroundColor(todo.isUploadedToCloud ? .blue : .orange)
                            }
                        }
                    }
                    .onDelete { offsets in
                        for index in offsets {
                            todoService.deleteTodo(todoService.todos[index])
                        }
                    }
                }
                
                // Add new todo
                HStack {
                    TextField("Enter new todo...", text: $newTodoContent)
                        .textFieldStyle(RoundedBorderTextFieldStyle())
                    
                    Button("Add") {
                        todoService.createTodo(content: newTodoContent, isDone: newTodoIsDone)
                        newTodoContent = ""
                        newTodoIsDone = false
                    }
                    .disabled(newTodoContent.isEmpty)
                }
                .padding()
            }
            .navigationTitle("Todo List")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Menu {
                        Button("Load from Cloud") {
                            todoService.loadFromCloud()
                        }
                        .disabled(!todoService.isOnline)
                        
                        Button("Sync Pending") {
                            todoService.syncPendingOperations()
                        }
                        .disabled(!todoService.isOnline || todoService.pendingOperations == 0)
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                }
            }
        }
    }
}
```

## 🧪 Testing & Verification

### Test Offline Functionality

1. **Create todos while offline**:
   - Turn off WiFi/cellular
   - Add new todos
   - Verify they appear with "Local" status

2. **Test sync when online**:
   - Turn on connectivity
   - Watch todos change to "Synced" status
   - Verify data appears in AWS console

3. **Test updates**:
   - Toggle todo completion
   - Verify status changes to "Local" then "Synced"

### Verify Cloud Data

1. **AWS Console**:
   - Go to AppSync → Data Sources → DynamoDB
   - Check your Todo table for synced data

2. **GraphQL Playground**:
   - Use AppSync console to query data
   - Verify `isUploadedToCloud` field values

## 🔧 Troubleshooting

### Common Issues

#### 1. "No such module 'Amplify'" Error
**Solution**: Ensure Amplify Swift SDK is properly added to your project target.

#### 2. Configuration File Not Found
**Solution**: Verify `amplify_outputs.json` is added to your Xcode project and included in the app bundle.

#### 3. Network Requests Failing
**Solution**: Check AWS credentials and ensure your backend is deployed and accessible.

#### 4. Models Not Found
**Solution**: Ensure `AmplifyModels` folder is properly added to your Xcode project.

### Debug Tips

1. **Enable verbose logging**:
```swift
Amplify.Logging.logLevel = .verbose
```

2. **Check console output** for detailed sync information

3. **Use debug functions** in TodoService for sync status verification

## 🎯 Customization for Your App

### Adapting the Data Model

1. **Modify the schema** in `amplify/data/resource.ts` for your needs
2. **Regenerate models** after schema changes
3. **Update LocalTodo struct** to match your data structure
4. **Adjust sync operations** in TodoService

### Adding Authentication

1. **Add auth to schema**:
```typescript
.authorization((allow) => [allow.owner()])
```

2. **Add AWSCognitoAuthPlugin** to your iOS project
3. **Configure authentication** in your app initialization

### Performance Optimization

1. **Implement pagination** for large datasets
2. **Add selective sync** based on user preferences
3. **Optimize queue processing** for better performance

## 📚 Additional Resources

- [AWS Amplify Gen2 Documentation](https://docs.amplify.aws/gen2/)
- [Amplify Swift SDK Documentation](https://docs.amplify.aws/swift/)
- [AppSync GraphQL API Documentation](https://docs.aws.amazon.com/appsync/)

## 🤝 Contributing

Feel free to submit issues and enhancement requests to improve this setup guide!