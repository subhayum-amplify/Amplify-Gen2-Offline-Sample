# iOS Offline-First Todo App Architecture

This document provides a comprehensive overview of the architecture, data flow, and technical implementation of the offline-first iOS Todo application with AWS Amplify Gen2 backend.

## 📋 Table of Contents

1. [System Overview](#system-overview)
2. [Architecture Components](#architecture-components)
3. [Data Flow Diagrams](#data-flow-diagrams)
4. [AWS Services Architecture](#aws-services-architecture)
5. [iOS Application Architecture](#ios-application-architecture)
6. [Data Models & Structures](#data-models--structures)
7. [Sync Mechanisms](#sync-mechanisms)
8. [Network & Offline Handling](#network--offline-handling)
9. [Security & Authorization](#security--authorization)
10. [Performance Considerations](#performance-considerations)

## 🏗️ System Overview

### High-Level Architecture

```
┌─────────────────────────────────────────────────────────────────┐
│                        iOS Application                          │
├─────────────────────────────────────────────────────────────────┤
│  ┌─────────────┐  ┌─────────────┐  ┌─────────────┐            │
│  │   SwiftUI   │  │ TodoService │  │Local Storage│            │
│  │     UI      │◄─┤   (Queue    │◄─┤ UserDefaults│            │
│  │             │  │  Manager)   │  │             │            │
│  └─────────────┘  └─────────────┘  └─────────────┘            │
│         │                 │                                    │
│         │                 ▼                                    │
│         │        ┌─────────────┐                               │
│         │        │  Network    │                               │
│         └────────┤  Monitor    │                               │
│                  │ (NWPath)    │                               │
│                  └─────────────┘                               │
│                         │                                      │
└─────────────────────────┼──────────────────────────────────────┘
                          │
                          ▼ HTTPS/GraphQL
┌─────────────────────────────────────────────────────────────────┐
│                     AWS Cloud Services                         │
├─────────────────────────────────────────────────────────────────┤
│  ┌─────────────┐  ┌─────────────┐  ┌─────────────┐            │
│  │   Amazon    │  │   AWS       │  │  Amazon     │            │
│  │  AppSync    │◄─┤ Amplify     │◄─┤ Cognito     │            │
│  │ (GraphQL)   │  │   Gen2      │  │Identity Pool│            │
│  └─────────────┘  └─────────────┘  └─────────────┘            │
│         │                                                      │
│         ▼                                                      │
│  ┌─────────────┐  ┌─────────────┐  ┌─────────────┐            │
│  │  Amazon     │  │   AWS       │  │ CloudWatch  │            │
│  │ DynamoDB    │  │ CloudFormation│  │   Logs      │            │
│  │             │  │             │  │             │            │
│  └─────────────┘  └─────────────┘  └─────────────┘            │
└─────────────────────────────────────────────────────────────────┘
```

### Core Principles

1. **Offline-First**: All operations work locally first, sync when possible
2. **Queue-Based Sync**: Operations are queued and processed when online
3. **Eventual Consistency**: Local and cloud data converge over time
4. **Graceful Degradation**: Full functionality even when offline
5. **Real-time Feedback**: Immediate UI updates with sync status indicators

## 🧩 Architecture Components

### iOS Application Layer

#### 1. Presentation Layer (SwiftUI)
```swift
ContentView
├── TodoListView
│   ├── TodoRowView
│   │   ├── CompletionButton
│   │   ├── ContentDisplay
│   │   ├── SyncStatusIndicator
│   │   └── DeleteButton
│   └── AddTodoForm
├── NetworkStatusBar
└── SyncControlsMenu
```

#### 2. Business Logic Layer
```swift
TodoService (@MainActor, ObservableObject)
├── Local Operations
│   ├── createTodo()
│   ├── updateTodo()
│   ├── deleteTodo()
│   └── loadLocalTodos()
├── Queue Management
│   ├── queueOperation()
│   ├── getOperationQueue()
│   ├── saveOperationQueue()
│   └── updatePendingCount()
├── Cloud Sync
│   ├── syncPendingOperations()
│   ├── syncOperation()
│   ├── loadFromCloud()
│   └── verifyCloudSyncStatus()
└── Network Monitoring
    ├── startNetworkMonitoring()
    └── pathUpdateHandler()
```

#### 3. Data Layer
```swift
Local Storage (UserDefaults)
├── LocalTodo Array (JSON)
├── QueuedOperation Array (JSON)
└── App Preferences

Generated Models (AmplifyModels)
├── Todo.swift
├── Todo+Schema.swift
└── AmplifyModels.swift
```

### AWS Backend Layer

#### 1. API Layer (AWS AppSync)
```
GraphQL Schema
├── Queries
│   ├── getTodo(id: ID!)
│   └── listTodos()
├── Mutations
│   ├── createTodo(input: CreateTodoInput!)
│   ├── updateTodo(input: UpdateTodoInput!)
│   └── deleteTodo(input: DeleteTodoInput!)
└── Subscriptions
    ├── onCreateTodo()
    ├── onUpdateTodo()
    └── onDeleteTodo()
```

#### 2. Data Layer (Amazon DynamoDB)
```
Todo Table
├── Partition Key: id (String)
├── Attributes:
│   ├── content (String)
│   ├── isDone (Boolean)
│   ├── timestamp (AWSDateTime)
│   ├── isUploadedToCloud (Boolean)
│   ├── lastSyncAttempt (AWSDateTime)
│   ├── createdAt (AWSDateTime)
│   └── updatedAt (AWSDateTime)
└── Global Secondary Indexes: (Auto-generated)
```

## 📊 Data Flow Diagrams

### 1. Create Todo Flow

```mermaid
sequenceDiagram
    participant UI as SwiftUI
    participant TS as TodoService
    participant LS as Local Storage
    participant NM as Network Monitor
    participant AS as AppSync
    participant DB as DynamoDB

    UI->>TS: createTodo(content, isDone)
    TS->>TS: Create LocalTodo with UUID
    TS->>LS: Save to UserDefaults
    TS->>UI: Update @Published todos
    TS->>TS: queueOperation(.create)
    TS->>LS: Save operation queue
    
    alt Online
        TS->>AS: GraphQL Mutation (createTodo)
        AS->>DB: Insert record
        DB-->>AS: Return created Todo with cloud ID
        AS-->>TS: Success with cloud Todo
        TS->>TS: Update local todo with cloud ID
        TS->>LS: Save updated local data
        TS->>UI: Update sync status to "Synced"
    else Offline
        TS->>UI: Show "Local" status
        Note over TS: Operation remains in queue
    end
```

### 2. Update Todo Flow

```mermaid
sequenceDiagram
    participant UI as SwiftUI
    participant TS as TodoService
    participant LS as Local Storage
    participant AS as AppSync
    participant DB as DynamoDB

    UI->>TS: updateTodo(todo, isDone: true)
    TS->>TS: Find todo by local ID
    TS->>TS: Update local todo.isDone
    TS->>TS: Set isUploadedToCloud = false
    TS->>LS: Save to UserDefaults
    TS->>UI: Update UI immediately
    TS->>TS: queueOperation(.update)
    
    alt Online
        TS->>AS: GraphQL Query (getTodo by cloud ID)
        AS->>DB: Fetch existing record
        DB-->>AS: Return existing Todo
        AS-->>TS: Existing Todo data
        TS->>TS: Update Todo with new values
        TS->>AS: GraphQL Mutation (updateTodo)
        AS->>DB: Update record
        DB-->>AS: Return updated Todo
        AS-->>TS: Success confirmation
        TS->>TS: Set local isUploadedToCloud = true
        TS->>LS: Save updated status
        TS->>UI: Update sync status to "Synced"
    else Offline
        TS->>UI: Show "Local" status
        Note over TS: Operation queued for later sync
    end
```

### 3. Delete Todo Flow

```mermaid
sequenceDiagram
    participant UI as SwiftUI
    participant TS as TodoService
    participant LS as Local Storage
    participant AS as AppSync
    participant DB as DynamoDB

    UI->>TS: deleteTodo(todo) or deleteFromCloud(todo)
    TS->>TS: Remove from local todos array
    TS->>LS: Save updated local data
    TS->>UI: Remove from UI immediately
    
    alt Queue-based Delete (Swipe)
        TS->>TS: queueOperation(.delete)
        TS->>LS: Save operation queue
        Note over TS: Will sync when online
    else Direct Cloud Delete (Button)
        TS->>AS: GraphQL Query (getTodo by cloud ID)
        AS->>DB: Fetch existing record
        DB-->>AS: Return existing Todo
        AS-->>TS: Existing Todo data
        TS->>AS: GraphQL Mutation (deleteTodo)
        AS->>DB: Delete record
        DB-->>AS: Confirm deletion
        AS-->>TS: Success confirmation
    end
```

### 4. Network State Change Flow

```mermaid
sequenceDiagram
    participant NM as Network Monitor
    participant TS as TodoService
    participant UI as SwiftUI
    participant AS as AppSync

    NM->>NM: Network path changes
    NM->>TS: pathUpdateHandler(online: true)
    TS->>UI: Update isOnline = true
    TS->>TS: Check pending operations queue
    
    alt Has Pending Operations
        TS->>TS: syncPendingOperations()
        loop For each queued operation
            TS->>AS: Process operation
            AS-->>TS: Success/Failure
            alt Success
                TS->>TS: Remove from queue
                TS->>UI: Update sync status
            else Failure
                TS->>TS: Keep in queue for retry
            end
        end
        TS->>UI: Update pending count
    else No Pending Operations
        Note over TS: No action needed
    end
```

## ☁️ AWS Services Architecture

### 1. AWS Amplify Gen2 Stack

```yaml
Amplify Backend Resources:
  - AWS CloudFormation Stack
  - Amazon Cognito Identity Pool (Guest access)
  - AWS AppSync GraphQL API
  - Amazon DynamoDB Table
  - AWS IAM Roles and Policies
  - Amazon CloudWatch Logs
```

### 2. Amazon AppSync Configuration

```typescript
// GraphQL Schema Definition
type Todo @model @auth(rules: [{allow: public}]) {
  id: ID!
  content: String!
  isDone: Boolean
  timestamp: AWSDateTime!
  isUploadedToCloud: Boolean
  lastSyncAttempt: AWSDateTime
  createdAt: AWSDateTime!
  updatedAt: AWSDateTime!
}
```

### 3. DynamoDB Table Structure

```json
{
  "TableName": "Todo-<environment-id>",
  "KeySchema": [
    {
      "AttributeName": "id",
      "KeyType": "HASH"
    }
  ],
  "AttributeDefinitions": [
    {
      "AttributeName": "id",
      "AttributeType": "S"
    }
  ],
  "BillingMode": "PAY_PER_REQUEST",
  "StreamSpecification": {
    "StreamEnabled": true,
    "StreamViewType": "NEW_AND_OLD_IMAGES"
  }
}
```

### 4. IAM Permissions

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": [
        "dynamodb:GetItem",
        "dynamodb:PutItem",
        "dynamodb:UpdateItem",
        "dynamodb:DeleteItem",
        "dynamodb:Query",
        "dynamodb:Scan"
      ],
      "Resource": "arn:aws:dynamodb:*:*:table/Todo-*"
    }
  ]
}
```

## 📱 iOS Application Architecture

### 1. SwiftUI Architecture Pattern

```swift
// MVVM + Service Layer Pattern
View (SwiftUI) ↔ ViewModel (@StateObject) ↔ Service Layer ↔ Data Layer
     ↑                    ↑                      ↑              ↑
ContentView        TodoService           Network/Storage    UserDefaults
                (@MainActor,                               AmplifyModels
               ObservableObject)
```

### 2. iOS Frameworks Used

#### Core Frameworks
- **SwiftUI**: Declarative UI framework
- **Foundation**: Core data types and utilities
- **Network**: Network path monitoring (NWPathMonitor)
- **Combine**: Reactive programming (@Published, objectWillChange)

#### Third-Party Frameworks
- **Amplify**: AWS SDK for iOS
- **AWSAPIPlugin**: GraphQL API client

### 3. Data Persistence Strategy

```swift
Local Storage Hierarchy:
├── UserDefaults (Primary)
│   ├── "local_todos" → [LocalTodo] (JSON)
│   └── "operation_queue" → [QueuedOperation] (JSON)
├── Memory Cache
│   ├── @Published var todos: [LocalTodo]
│   ├── @Published var isOnline: Bool
│   └── @Published var pendingOperations: Int
└── Temporary State
    ├── UI form data
    └── Network request states
```

### 4. Concurrency Model

```swift
Concurrency Architecture:
├── @MainActor (UI Updates)
│   ├── TodoService class
│   ├── UI state updates
│   └── Published property changes
├── Task/async-await (Network Operations)
│   ├── Amplify API calls
│   ├── Cloud sync operations
│   └── Batch processing
└── DispatchQueue (Background Tasks)
    ├── Network monitoring
    ├── File I/O operations
    └── JSON encoding/decoding
```

## 🔄 Data Models & Structures

### 1. Local Data Models

#### LocalTodo Structure
```swift
struct LocalTodo: Codable, Identifiable {
    var id: String              // Local UUID
    var content: String         // Todo text
    var isDone: Bool           // Completion status
    var timestamp: Date        // Creation time
    var isUploadedToCloud: Bool // Sync status
    var lastSyncAttempt: Date? // Last sync time
    var cloudId: String?       // AWS-generated ID
}
```

#### QueuedOperation Structure
```swift
struct QueuedOperation: Codable, Identifiable {
    let id: UUID               // Operation UUID
    let type: OperationType    // create/update/delete
    let todoId: String?        // Target todo ID
    let content: String?       // Todo content (for create/update)
    let isDone: Bool?         // Completion status (for create/update)
    let timestamp: Date       // Operation timestamp
}
```

### 2. Cloud Data Models (Generated)

#### Todo Model (Amplify Generated)
```swift
public struct Todo: Model {
    public let id: String                    // AWS-generated ID
    public var content: String               // Todo text
    public var isDone: Bool?                // Completion status
    public var timestamp: Temporal.DateTime // Creation time
    public var isUploadedToCloud: Bool?     // Sync status
    public var lastSyncAttempt: Temporal.DateTime? // Last sync time
    public var createdAt: Temporal.DateTime? // AWS timestamp
    public var updatedAt: Temporal.DateTime? // AWS timestamp
}
```

### 3. Data Transformation Layer

```swift
Local ↔ Cloud Data Mapping:
├── ID Mapping
│   ├── Local UUID → Cloud ID (after creation)
│   └── Cloud ID → Local reference (cloudId field)
├── Date Conversion
│   ├── Date → Temporal.DateTime (to cloud)
│   └── Temporal.DateTime → Date (from cloud)
└── Optional Handling
    ├── Bool? → Bool (with defaults)
    └── Nil coalescing for optional fields
```

## 🔄 Sync Mechanisms

### 1. Queue-Based Synchronization

#### Operation Queue Processing
```swift
Sync Process Flow:
1. Check network connectivity
2. Retrieve pending operations from UserDefaults
3. Process operations sequentially
4. Handle success/failure for each operation
5. Update local sync status
6. Remove successful operations from queue
7. Retry failed operations on next sync
```

#### Conflict Resolution Strategy
```swift
Conflict Resolution Rules:
├── Local Changes Priority
│   ├── Local modifications always applied first
│   ├── Cloud sync updates local sync status only
│   └── No automatic cloud-to-local overwrites
├── ID Mapping Resolution
│   ├── Use cloudId for existing records
│   ├── Fall back to local ID for new records
│   └── Update local record with cloud ID after creation
└── Timestamp-Based Decisions
    ├── Use operation timestamp for ordering
    ├── Respect last sync attempt timing
    └── Handle stale operation detection
```

### 2. Network State Management

#### Network Monitoring Implementation
```swift
Network State Handling:
├── NWPathMonitor Setup
│   ├── Monitor network path changes
│   ├── Detect WiFi/Cellular availability
│   └── Handle network transitions
├── State Propagation
│   ├── Update @Published isOnline property
│   ├── Trigger UI updates automatically
│   └── Enable/disable network-dependent features
└── Auto-Sync Triggers
    ├── Sync on network restoration
    ├── Background sync when app becomes active
    └── Manual sync via user interaction
```

### 3. Sync Status Tracking

#### Multi-Level Status System
```swift
Sync Status Levels:
├── Local Level (Per Todo)
│   ├── isUploadedToCloud: Bool
│   ├── lastSyncAttempt: Date?
│   └── cloudId: String?
├── Operation Level (Per Queue Item)
│   ├── Operation type and timestamp
│   ├── Retry count and failure tracking
│   └── Success/failure state
└── Global Level (App-wide)
    ├── pendingOperations count
    ├── Overall connectivity status
    └── Sync progress indicators
```

## 🌐 Network & Offline Handling

### 1. Offline-First Design Principles

#### Immediate Local Operations
```swift
Offline Operation Flow:
1. User performs action (create/update/delete)
2. Update local data immediately
3. Update UI with new state
4. Queue operation for later sync
5. Show "Local" status indicator
6. Continue normal app functionality
```

#### Graceful Degradation
```swift
Feature Availability Matrix:
├── Always Available (Offline)
│   ├── Create new todos
│   ├── Update existing todos
│   ├── Delete todos (local)
│   ├── View all local todos
│   └── Basic app navigation
├── Online Required
│   ├── Load from cloud
│   ├── Immediate cloud delete
│   ├── Real-time sync status
│   └── Cloud verification
└── Enhanced When Online
    ├── Automatic background sync
    ├── Real-time status updates
    └── Conflict resolution
```

### 2. Network Error Handling

#### Retry Mechanisms
```swift
Error Handling Strategy:
├── Network Errors
│   ├── Queue operations for retry
│   ├── Exponential backoff (future enhancement)
│   └── User notification of sync issues
├── API Errors
│   ├── Authentication failures
│   ├── Rate limiting responses
│   └── Server-side validation errors
└── Data Errors
    ├── Malformed response handling
    ├── Missing field validation
    └── Type conversion errors
```

## 🔐 Security & Authorization

### 1. Authentication Model

#### Guest Access Configuration
```typescript
// Amplify Gen2 Authorization Rules
.authorization((allow) => [allow.guest()])

// Translates to:
- Amazon Cognito Identity Pool (Unauthenticated access)
- IAM roles for guest users
- Scoped DynamoDB permissions
```

### 2. Data Security

#### Client-Side Security
```swift
Security Measures:
├── Local Data Protection
│   ├── UserDefaults (sandboxed to app)
│   ├── No sensitive data caching
│   └── Automatic data cleanup on uninstall
├── Network Security
│   ├── HTTPS/TLS for all API calls
│   ├── Certificate pinning (Amplify handled)
│   └── Request signing (AWS Signature V4)
└── Input Validation
    ├── Content length limits
    ├── XSS prevention in UI
    └── SQL injection prevention (NoSQL)
```

#### Server-Side Security
```yaml
AWS Security Features:
- VPC isolation for DynamoDB
- IAM role-based access control
- CloudTrail audit logging
- Encryption at rest (DynamoDB)
- Encryption in transit (HTTPS)
```

## ⚡ Performance Considerations

### 1. Local Performance Optimizations

#### Memory Management
```swift
Performance Strategies:
├── Efficient Data Structures
│   ├── Array-based todo storage
│   ├── Dictionary lookups for ID mapping
│   └── Lazy loading for large datasets
├── UI Performance
│   ├── @Published property optimization
│   ├── List view recycling (SwiftUI)
│   └── Minimal view updates
└── Storage Optimization
    ├── JSON compression for UserDefaults
    ├── Batch operations for queue processing
    └── Periodic cleanup of old operations
```

### 2. Network Performance

#### API Optimization
```swift
Network Efficiency:
├── Request Batching
│   ├── Process multiple queue operations
│   ├── Minimize API call frequency
│   └── Batch similar operations
├── Caching Strategy
│   ├── Local data as primary cache
│   ├── Timestamp-based cache invalidation
│   └── Selective cloud data fetching
└── Connection Management
    ├── Reuse Amplify client connections
    ├── Automatic retry with backoff
    └── Connection pooling (Amplify handled)
```

### 3. Scalability Considerations

#### Data Growth Handling
```swift
Scalability Features:
├── Pagination Support (Future)
│   ├── Limit initial data load
│   ├── Load more on demand
│   └── Virtual scrolling for large lists
├── Storage Limits
│   ├── UserDefaults size monitoring
│   ├── Queue size limitations
│   └── Automatic cleanup policies
└── Performance Monitoring
    ├── Sync operation timing
    ├── Queue processing metrics
    └── User experience tracking
```

## 🔧 Development & Deployment

### 1. Build Configuration

#### Xcode Project Settings
```swift
Build Configuration:
├── Deployment Target: iOS 17.0+
├── Swift Version: 5.9+
├── Frameworks:
│   ├── SwiftUI (System)
│   ├── Foundation (System)
│   ├── Network (System)
│   ├── Amplify (SPM)
│   └── AWSAPIPlugin (SPM)
└── Build Settings:
    ├── Enable bitcode: NO
    ├── Swift optimization: -O (Release)
    └── Debug information: dSYM
```

### 2. Environment Management

#### Configuration Files
```
Project Structure:
├── amplify_outputs.json (Environment config)
├── AmplifyModels/ (Generated models)
├── Info.plist (App configuration)
└── Build Configurations
    ├── Debug (Development backend)
    ├── Release (Production backend)
    └── Testing (Test backend)
```

### 3. Monitoring & Analytics

#### Observability Stack
```swift
Monitoring Components:
├── Client-Side Logging
│   ├── Console.log for development
│   ├── Structured logging for operations
│   └── Error tracking and reporting
├── AWS CloudWatch Integration
│ 
│   ├── AppSync operation logs
│   └── DynamoDB performance metrics
└── User Analytics (Future)
    ├── Usage patterns tracking
    ├── Performance metrics
    └── Error rate monitoring
```

This architecture provides a robust, scalable foundation for offline-first mobile applications with cloud synchronization capabilities, ensuring excellent user experience regardless of network conditions.