// swiftlint:disable all
import Amplify
import Foundation

extension Todo {
  // MARK: - CodingKeys 
   public enum CodingKeys: String, ModelKey {
    case id
    case content
    case isDone
    case timestamp
    case isUploadedToCloud
    case lastSyncAttempt
    case createdAt
    case updatedAt
  }
  
  public static let keys = CodingKeys.self
  //  MARK: - ModelSchema 
  
  public static let schema = defineSchema { model in
    let todo = Todo.keys
    
    model.authRules = [
      rule(allow: .public, provider: .apiKey, operations: [.create, .update, .delete, .read])
    ]
    
    model.listPluralName = "Todos"
    model.syncPluralName = "Todos"
    
    model.attributes(
      .primaryKey(fields: [todo.id])
    )
    
    model.fields(
      .field(todo.id, is: .required, ofType: .string),
      .field(todo.content, is: .required, ofType: .string),
      .field(todo.isDone, is: .optional, ofType: .bool),
      .field(todo.timestamp, is: .required, ofType: .dateTime),
      .field(todo.isUploadedToCloud, is: .optional, ofType: .bool),
      .field(todo.lastSyncAttempt, is: .optional, ofType: .dateTime),
      .field(todo.createdAt, is: .optional, isReadOnly: true, ofType: .dateTime),
      .field(todo.updatedAt, is: .optional, isReadOnly: true, ofType: .dateTime)
    )
    }
    public class Path: ModelPath<Todo> { }
    
    public static var rootPath: PropertyContainerPath? { Path() }
}

extension Todo: ModelIdentifiable {
  public typealias IdentifierFormat = ModelIdentifierFormat.Default
  public typealias IdentifierProtocol = DefaultModelIdentifier<Self>
}
extension ModelPath where ModelType == Todo {
  public var id: FieldPath<String>   {
      string("id") 
    }
  public var content: FieldPath<String>   {
      string("content") 
    }
  public var isDone: FieldPath<Bool>   {
      bool("isDone") 
    }
  public var timestamp: FieldPath<Temporal.DateTime>   {
      datetime("timestamp") 
    }
  public var isUploadedToCloud: FieldPath<Bool>   {
      bool("isUploadedToCloud") 
    }
  public var lastSyncAttempt: FieldPath<Temporal.DateTime>   {
      datetime("lastSyncAttempt") 
    }
  public var createdAt: FieldPath<Temporal.DateTime>   {
      datetime("createdAt") 
    }
  public var updatedAt: FieldPath<Temporal.DateTime>   {
      datetime("updatedAt") 
    }
}