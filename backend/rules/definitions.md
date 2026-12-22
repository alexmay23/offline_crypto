# Go Coding Rules and Patterns

This document outlines the coding rules, patterns, and conventions observed in the `rkz/backend` repository.

## 1. Project Structure and Organization

The project follows a structured layout commonly used in Go web applications, separating concerns into different layers:

- **`cmd/`**: Contains the entry points for different executable components (e.g., `main.go`, `subscribers.go`, `watcher.go`). Each command has its own directory.
- **`pkg/`**: Contains the core business logic, organized by domain (e.g., `auth`, `chat`, `idea`, `notification`, `profile`, `room`).
    - **Layered Architecture**: Each domain package within `pkg/` follows a layered pattern:
        - **`model.go`**: Defines the data structures (structs) used within the domain.
        - **`repository.go`**: Defines the interfaces for data persistence.
        - **`use_case.go`**: Implements the business logic, orchestrating calls between repositories and external services.
        - **`transport.go`**: Handles HTTP requests and responses, translating them into calls to the `use_case` layer.
- **`shared/`**: Contains common utilities and shared logic used across multiple domain packages.

## 2. Naming Conventions

- **Packages**: Package names are short, lowercase, and descriptive of their domain (e.g., `chat`, `auth`, `profile`).
- **Structs and Interfaces**: Use `PascalCase` for exported types (e.g., `UseCase`, `Transport`, `Message`, `MessageRepository`).
- **Functions**:
    - Exported functions use `PascalCase` (e.g., `NewUseCase`, `NewTransport`).
    - Unexported functions use `camelCase` (e.g., `getFullBundle`).
- **Variables and Fields**:
    - Exported fields use `PascalCase` (e.g., `Id`, `Receiver`, `Content` in `Message`).
    - Unexported fields use `camelCase` (e.g., `useCase`, `messageRepository` in `UseCase`).
- **Receiver Names**: Use short, consistent receiver names (e.g., `c` for `UseCase`, `t` for `Transport`).

## 3. Error Handling

The project follows standard Go error handling practices but with specific patterns for web responses:

- **Error Propagation**: Errors are returned up the stack from the `repository` to the `use_case` and finally to the `transport` layer.
- **HTTP Error Mapping**: The `transport` layer is responsible for converting business errors into appropriate HTTP responses.
    - A helper library `github.com/techpro-studio/gohttplib` is used for this purpose.
    - `gohttplib.WriteJsonOrError(w, result, statusCode, err)`: A central utility to write JSON responses or handle errors.
    - `gohttplib.SafeConvertToServerError(err).Write(w)`: Converts internal errors into server error responses for the client.
    - `gohttplib.HTTP404(address)`: Returns a 404 Not Found error.
- **Error Wrapping**: While not explicitly seen in all files, the pattern of returning errors from repositories suggests they might be wrapped if more context is needed.

## 4. Dependency Injection

The project heavily utilizes dependency injection to manage dependencies and facilitate testing:

- **Constructor Pattern**: Each layer's constructor (e.g., `NewUseCase`, `NewTransport`) accepts its dependencies as arguments.
- **Interface-based Injection**: `use_case` layers depend on interfaces (e.g., `MessageRepository`, `BundleRepository`) rather than concrete implementations, allowing for easy mocking in tests.

## 5. Data Transfer Objects (DTOs)

- **DTOs**: The `transport` layer often uses DTO structs (e.g., `SendMessageDTO`) to define the expected structure of incoming request bodies.
- **Parsing**: Input data is parsed within the `transport` layer (e.g., `ParseSendMessageDTO(r)`), keeping the `use_case` layer clean from HTTP-specific logic.

## 6. Common Patterns

- **Repository Pattern**: Abstracting data access behind interfaces to decouple business logic from the underlying storage (e.g., MongoDB, Redis).
- **Use Case Pattern**: Encapsulating discrete business operations within a `UseCase` struct.
- **Transport Pattern**: Decoupling the communication protocol (HTTP) from the business logic using a `Transport` struct.


## 7. Testing
- Testing must be implemented layer by layer. No duplication:
  1. Repository testing -> test_defs.go example how to get mongo instances. Repository tests must ensure correctness of
  queries. 
  2. UseCase testing. -> test business logic with testcontainers based repository. Should be covered business logic related tests.
  if business logic contains proxy to database, aka create instance, we can omit it, however if it has some additional branching inside
  it must be tested.
  3. Transport testing -> test of parser and response results. No duplication of testing business logic from transport. 

## 8. Libraries and Technologies

- **Database**: MongoDB (via `mongo_repository.go`) and Redis.
- **Authentication**: A custom authentication package (`github.com/rkz-app/auth`).
- **HTTP Library**: `github.com/techpro-studio/gohttplib`.
- **Pub/Sub**: `github.com/techpro-studio/gopubsub/abstract`.

## 9. Process of development. 
- Take big task, split it into subtasks that could be parallelized.
- If there are corner cases or additional questions arise in task, it must be clarified before implementation.
- Task should be implemented in TDD style, when requirements are clear. 

---
