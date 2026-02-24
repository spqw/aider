# aider/ — Core Package Specification

## Overview

The `aider/` package is the main application package for Aider, an AI pair programming tool that runs in the terminal. It orchestrates LLM-powered code editing by connecting user input, model interaction, repository management, and file modification into a cohesive REPL loop. The package contains ~30 Python modules covering CLI entry, model abstraction, git operations, repository mapping, terminal I/O, linting, file watching, and command dispatch.

## Architecture

The core architecture follows a layered design where `main.py` bootstraps the application, instantiates the key objects (`InputOutput`, `GitRepo`, `Model`, `Coder`), and enters the main REPL loop. The `Coder` (from `coders/`) is the central orchestrator that coordinates between the user, the LLM, the repo map, and the file system. `Commands` handles slash-command dispatch, while `InputOutput` manages the terminal UI via `prompt-toolkit` and `rich`.

Key modules and their responsibilities:

- **`main.py`** — Application entry point. Parses CLI arguments, detects git repos, loads configuration from `.aider.conf.yml` and `.env` files, initializes all subsystems, and runs the main REPL loop.
- **`models.py`** — LLM provider abstraction. Wraps LiteLLM to support OpenAI, Anthropic, DeepSeek, Ollama, and other providers. Handles token counting, context window management, model aliases, and provider-specific quirks.
- **`repo.py`** — Git repository interface. Wraps GitPython for commit generation, diff tracking, `.aiderignore` support, and subtree-only mode.
- **`repomap.py`** — Repository map generator. Uses Tree-sitter AST extraction and PageRank to produce a ranked, token-budgeted summary of the codebase for LLM context.
- **`commands.py`** — Slash-command dispatcher. Handles 50+ user commands (`/add`, `/drop`, `/commit`, `/model`, etc.) with tab completion and contextual help.
- **`io.py`** — Terminal I/O layer. Uses `prompt-toolkit` for input with autocompletion and `rich` for formatted output including streaming markdown from LLM responses.
- **`linter.py`** — Code linting integration. Runs language-specific linters (built-in Python linting via Tree-sitter, configurable external commands) and maps errors back to line numbers.
- **`watch.py`** — File system watcher. Monitors source files for changes and AI comment annotations (e.g., `// ai do something`), triggering automatic coder actions.
- **`sendchat.py`** — LLM communication. Handles the actual API calls to LLMs with retry logic, streaming, and message sanitization.
- **`history.py`** — Chat history and summarization. Manages conversation context and can compress old messages to stay within token limits.

## Flow Diagram

```mermaid
flowchart TD
    subgraph Initialization
        A[CLI Entry: main.py] --> B[Parse Arguments & Config]
        B --> C[Detect Git Repository]
        C --> D[Initialize InputOutput]
        D --> E[Initialize Model]
        E --> F[Initialize GitRepo]
        F --> G[Initialize Coder]
        G --> H[Initialize FileWatcher]
    end

    subgraph REPL["Main REPL Loop"]
        I[Wait for User Input] --> J{Input Type?}
        J -->|Slash Command| K[Commands.run]
        J -->|Chat Message| L[Coder.run]
        J -->|File Watch Event| M[Process AI Comments]
        K --> N{SwitchCoder?}
        N -->|Yes| O[Create New Coder]
        N -->|No| I
        O --> I
        L --> P[Build Messages + RepoMap]
        P --> Q[Send to LLM via sendchat]
        Q --> R[Parse LLM Response]
        R --> S[Apply Edits to Files]
        S --> T{Auto-lint?}
        T -->|Yes| U[Run Linter]
        T -->|No| V{Auto-test?}
        U --> V
        V -->|Yes| W[Run Test Command]
        V -->|No| X[Auto-commit Changes]
        W --> X
        X --> I
        M --> L
    end

    subgraph External["External Systems"]
        Y[LLM APIs]
        Z[Git Repository]
        AA[File System]
    end

    Q --> Y
    S --> AA
    X --> Z

    H --> M
    Initialization --> REPL
```

## Sequence Diagram

```mermaid
sequenceDiagram
    actor User
    participant Main as main.py
    participant IO as InputOutput
    participant Cmd as Commands
    participant Coder as Coder
    participant RM as RepoMap
    participant LLM as LLM API
    participant Git as GitRepo
    participant FS as File System

    User->>Main: Launch aider
    Main->>IO: Create terminal session
    Main->>Git: Detect & wrap repository
    Main->>Coder: Create with Model + Git + IO

    loop REPL
        IO->>User: Display prompt
        User->>IO: Enter message
        IO->>Coder: Forward input

        alt Slash command (e.g., /add file.py)
            Coder->>Cmd: Dispatch command
            Cmd->>Git: Perform action
            Cmd-->>IO: Display result
        else Chat message
            Coder->>RM: get_repo_map(chat_files, other_files)
            RM->>RM: Extract tags via Tree-sitter
            RM->>RM: Build dependency graph
            RM->>RM: Run PageRank
            RM->>RM: Binary search for token budget
            RM-->>Coder: Return ranked code map

            Coder->>Coder: Build system + user messages
            Coder->>LLM: Send messages (streaming)
            LLM-->>Coder: Stream response chunks
            Coder->>IO: Display streaming markdown

            Coder->>Coder: Parse edit instructions
            Coder->>FS: Apply file modifications
            Coder->>Coder: Run linter (if enabled)
            Coder->>Coder: Run tests (if enabled)

            alt Changes detected
                Coder->>Git: Stage and commit
                Git-->>IO: Show commit info
            end
        end
    end
```

## State Diagram

```mermaid
stateDiagram-v2
    [*] --> Initializing: aider launched

    Initializing --> ConfigLoading: parse args
    ConfigLoading --> RepoDetection: load .env & yml
    RepoDetection --> Ready: all subsystems initialized

    Ready --> WaitingForInput: enter REPL

    state REPL {
        WaitingForInput --> ProcessingCommand: slash command entered
        WaitingForInput --> ProcessingChat: chat message entered
        WaitingForInput --> ProcessingWatch: file watcher event

        ProcessingCommand --> SwitchingCoder: /model or /edit-format
        ProcessingCommand --> WaitingForInput: command completed
        SwitchingCoder --> WaitingForInput: new coder created

        ProcessingWatch --> ProcessingChat: AI comments extracted

        ProcessingChat --> BuildingContext: prepare messages
        BuildingContext --> GeneratingRepoMap: fetch repo map
        GeneratingRepoMap --> SendingToLLM: messages ready
        SendingToLLM --> StreamingResponse: LLM responds
        StreamingResponse --> ParsingEdits: response complete
        ParsingEdits --> ApplyingEdits: edits parsed
        ApplyingEdits --> Linting: files modified
        Linting --> Testing: lint pass or skip
        Testing --> Committing: test pass or skip
        Committing --> WaitingForInput: cycle complete

        StreamingResponse --> Reflecting: malformed response
        Reflecting --> SendingToLLM: retry with feedback
        Reflecting --> WaitingForInput: max reflections hit
    }

    WaitingForInput --> [*]: user exits (Ctrl+D)
```

## Module Dependency Map

The following describes the internal dependency flow between major modules:

- `main.py` depends on nearly every other module to wire the system together.
- `coders/base_coder.py` is the hub — it imports `models`, `repo`, `repomap`, `commands`, `io`, `linter`, `sendchat`, `history`, and `utils`.
- `repomap.py` depends on Tree-sitter (via `grep_ast`), Pygments for fallback tokenization, NetworkX for PageRank, and `diskcache` for persistent tag caching.
- `commands.py` depends on `models`, `io`, `repo`, `voice`, `scrape`, and `linter`.
- `io.py` is relatively self-contained, depending on `prompt-toolkit` and `rich` with minimal internal imports.
- `models.py` wraps `litellm` and provides the `Model` class used throughout the system for token counting and LLM configuration.

## Configuration Precedence

Configuration is loaded in the following order (later overrides earlier):

1. Built-in defaults in `args.py`
2. `.aider.conf.yml` in git root or home directory
3. `.env` file (environment variables)
4. CLI arguments
5. In-session `/` commands
