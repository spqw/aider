# aider/coders/ — Code Editing Strategies Specification

## Overview

The `coders/` package implements the Strategy pattern for code editing. Each "coder" is a subclass of `Coder` (defined in `base_coder.py`) that uses a different edit format to instruct the LLM on how to express code changes. The edit format determines the prompt structure, how the LLM's response is parsed, and how file modifications are applied. This design allows Aider to adapt its editing approach to different LLM capabilities — some models work better with search/replace blocks, others with unified diffs, and others with whole-file replacement.

## Coder Hierarchy

The base class `Coder` in `base_coder.py` (~2500 lines) handles all common functionality: chat message management, LLM interaction, streaming response display, repo map integration, linting, testing, auto-commit, cost tracking, and reflection on malformed responses. Subclasses only need to override the edit format name, prompts, and the response parsing/application logic.

**Registered coders and their edit formats:**

| Coder Class | Edit Format | Strategy |
|---|---|---|
| `EditBlockCoder` | `diff` | SEARCH/REPLACE blocks targeting specific code sections |
| `EditBlockFencedCoder` | `diff-fenced` | Same as above but with fenced code blocks |
| `WholeFileCoder` | `whole` | Entire file replacement |
| `PatchCoder` | `patch` | Unified diff patch format (v1/v2/v3 variants) |
| `UnifiedDiffCoder` | `udiff` | Standard unified diff format |
| `UnifiedDiffSimpleCoder` | `udiff-simple` | Simplified unified diff |
| `ArchitectCoder` | `architect` | Two-phase: architect plans, then editor executes |
| `AskCoder` | `ask` | Conversational only — no file edits |
| `HelpCoder` | `help` | Retrieval-augmented help using Aider docs |
| `ContextCoder` | `context` | Context-only mode for understanding code |
| `EditorEditBlockCoder` | `editor-diff` | Editor sub-mode for architect using diff blocks |
| `EditorWholeFileCoder` | `editor-whole` | Editor sub-mode for architect using whole files |
| `EditorDiffFencedCoder` | `editor-diff-fenced` | Editor sub-mode using fenced diff blocks |

## Coder Selection

The `Coder.create()` class method is a factory that selects the appropriate coder subclass based on the `edit_format` parameter. When switching coders (e.g., via `/model` or `/edit-format`), it transfers chat history, file lists, cost tracking, and the file watcher from the old coder to the new one. If the edit format changes, it summarizes old assistant messages to prevent format confusion.

## Prompt Architecture

Each coder has a companion `*_prompts.py` file defining its system prompt, reminder messages, and edit format examples. The `ChatChunks` class (`chat_chunks.py`) structures the full message payload sent to the LLM:

1. **System messages** — Role, edit format instructions, and conventions
2. **Repo map** — Ranked code context from `RepoMap`
3. **File contents** — Full source of files added to the chat
4. **Done messages** — Previous conversation turns (possibly summarized)
5. **Current messages** — The current user request and any reflection feedback

## Flow Diagram

```mermaid
flowchart TD
    subgraph Factory["Coder Factory (Coder.create)"]
        A[edit_format string] --> B{Match registered coders}
        B --> C[EditBlockCoder]
        B --> D[WholeFileCoder]
        B --> E[PatchCoder]
        B --> F[ArchitectCoder]
        B --> G[AskCoder]
        B --> H[UnifiedDiffCoder]
        B --> I[Other coders...]
    end

    subgraph BaseCoder["Base Coder Lifecycle"]
        J[Coder.run] --> K[Format chat messages]
        K --> L[Include RepoMap context]
        L --> M[Send to LLM]
        M --> N[Stream response to terminal]
        N --> O[Parse edit instructions]
        O --> P{Edits valid?}
        P -->|Yes| Q[Apply edits to files]
        P -->|No| R{Reflections left?}
        R -->|Yes| S[Send error feedback to LLM]
        S --> M
        R -->|No| T[Report failure]
        Q --> U[Run linter]
        U --> V{Lint errors?}
        V -->|Yes| W[Auto-fix via reflection]
        V -->|No| X[Run tests if enabled]
        W --> M
        X --> Y{Tests pass?}
        Y -->|Yes| Z[Auto-commit]
        Y -->|No| W
        Z --> AA[Done]
        T --> AA
    end

    subgraph Architect["Architect Mode (two-phase)"]
        AB[ArchitectCoder.run] --> AC[Send to Architect LLM]
        AC --> AD[Receive high-level plan]
        AD --> AE[Create Editor sub-coder]
        AE --> AF[Editor applies planned changes]
        AF --> AG[Return to architect]
    end

    Factory --> BaseCoder
    F --> Architect
```

## Sequence Diagram

```mermaid
sequenceDiagram
    participant User
    participant Main as main.py
    participant Factory as Coder.create()
    participant Coder as Coder subclass
    participant Chunks as ChatChunks
    participant RM as RepoMap
    participant LLM as LLM API
    participant Parser as Edit Parser
    participant FS as File System
    participant Lint as Linter
    participant Git as GitRepo

    User->>Main: send message
    Main->>Coder: run(message)

    Coder->>RM: get_repo_map(chat_files, other_files)
    RM-->>Coder: ranked code map

    Coder->>Chunks: build message payload
    Note over Chunks: system + repo_map + files + history + current

    Coder->>LLM: send_chat(messages, stream=True)
    loop Streaming
        LLM-->>Coder: response chunk
        Coder->>Coder: display via mdstream
    end

    Coder->>Parser: parse response for edit instructions
    Parser-->>Coder: list of (filename, original, updated)

    alt Valid edits
        Coder->>FS: write modified files
        Coder->>Lint: check modified files
        alt Lint errors found
            Lint-->>Coder: error report
            Coder->>LLM: reflection with lint errors
        else Clean
            Coder->>Git: stage + commit
            Git-->>Coder: commit hash
        end
    else Parse failure
        Coder->>Coder: increment reflection count
        alt Under max_reflections
            Coder->>LLM: send error + retry
        else Over limit
            Coder-->>User: report malformed response
        end
    end
```

## State Diagram

```mermaid
stateDiagram-v2
    [*] --> Idle: coder instantiated

    Idle --> PreparingMessages: run() called
    PreparingMessages --> FetchingRepoMap: need context
    FetchingRepoMap --> BuildingPayload: map ready
    BuildingPayload --> SendingToLLM: messages built

    SendingToLLM --> Streaming: LLM connection open
    Streaming --> ResponseComplete: all chunks received
    Streaming --> SendingToLLM: connection error (retry)

    ResponseComplete --> ParsingEdits: parse response

    ParsingEdits --> ApplyingEdits: edits valid
    ParsingEdits --> Reflecting: parse error

    Reflecting --> SendingToLLM: reflections < max
    Reflecting --> Idle: max reflections reached

    ApplyingEdits --> Linting: files written
    Linting --> ApplyingEdits: lint errors → auto-fix reflection
    Linting --> Testing: lint clean or skipped

    Testing --> Committing: tests pass or skipped
    Testing --> Reflecting: test failure → feedback

    Committing --> Idle: commit done

    state Reflecting {
        [*] --> BuildErrorFeedback
        BuildErrorFeedback --> IncrementCounter
        IncrementCounter --> [*]
    }
```

## Edit Format Deep Dive

### Search/Replace Blocks (`EditBlockCoder`)

The most commonly used format. The LLM outputs blocks like:

```
path/to/file.py
<<<<<<< SEARCH
original code to find
=======
replacement code
>>>>>>> REPLACE
```

The parser (`search_replace.py`) finds these blocks, matches the SEARCH section against the file contents (with fuzzy matching as fallback), and applies the replacement. This is the default format for most capable models because it minimizes token usage — only the changed sections are transmitted.

### Whole File (`WholeFileCoder`)

The LLM outputs the complete new contents of each file. Simple but token-expensive. Used for smaller files or less capable models that struggle with search/replace precision.

### Architect Mode (`ArchitectCoder`)

A two-phase approach where one LLM (the "architect") produces a high-level plan in natural language, then a second LLM (the "editor") translates that plan into concrete file edits. This leverages stronger reasoning models for planning while using editing-optimized models for implementation.

## Key Implementation Details

- **Reflection loop**: When the LLM produces unparseable output or lint/test failures, the coder sends the error back as a new user message and retries (up to `max_reflections=3`).
- **Token management**: The `ChatChunks` system carefully budgets tokens across system prompts, repo map, file contents, and history to stay within the model's context window.
- **Cache warming**: The base coder supports a background thread that sends prefill requests to warm the LLM's prompt cache, reducing latency for subsequent requests.
- **Streaming**: All coders stream the LLM response in real-time, displaying formatted markdown via `MarkdownStream` for a responsive user experience.
