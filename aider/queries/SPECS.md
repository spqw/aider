# aider/queries/ — Tree-sitter Language Queries Specification

## Overview

The `queries/` directory contains Tree-sitter query files (`.scm` format) that define how Aider extracts structural information — function definitions, class declarations, method references, and other identifiers — from source code across 50+ programming languages. These queries are the foundation of the RepoMap system: they determine what "tags" (definitions and references) are extracted from each file, which in turn feed into the PageRank-based ranking algorithm that decides what code context to show the LLM.

## Directory Structure

There are two subdirectories, reflecting the transition between Tree-sitter grammar packages:

- **`tree-sitter-languages/`** — Query files for the older `tree-sitter-languages` package. Each file is named `{language}-tags.scm` (e.g., `python-tags.scm`, `javascript-tags.scm`). This is the fallback set.
- **`tree-sitter-language-pack/`** — Query files for the newer `tree-sitter-language-pack`. Same naming convention. When available, these take priority (controlled by the `USING_TSL_PACK` flag in `repomap.py`). The cache version is bumped from 3 to 4 when using this pack to avoid stale tag data.

## Query Language

The `.scm` files use Tree-sitter's S-expression query syntax, a Scheme-like pattern language that matches against AST nodes. Each query defines named captures that Aider categorizes as either **definitions** or **references**:

- `@name.definition.class` — A class definition
- `@name.definition.function` — A function/method definition
- `@name.definition.module` — A module definition
- `@name.reference.call` — A function call reference
- `@name.reference.class` — A class reference

Any capture starting with `name.definition.` is tagged as `kind="def"`, and any starting with `name.reference.` is tagged as `kind="ref"`. This uniform convention means the RepoMap treats all languages the same way regardless of their syntax differences.

## How Queries Feed Into RepoMap

The flow from query files to the final repo map is:

1. `RepoMap.get_tags_raw()` determines the language of a file using `grep_ast.filename_to_lang()`
2. It loads the appropriate `.scm` query file via `get_scm_fname(lang)`
3. Tree-sitter parses the source file into an AST
4. The query is executed against the AST, yielding captured nodes
5. Each captured node becomes a `Tag(rel_fname, fname, line, name, kind)` namedtuple
6. Tags are cached in a SQLite-backed `diskcache` keyed by filename with mtime invalidation
7. The tags feed into `get_ranked_tags()` where definitions and references are assembled into a directed graph for PageRank ranking

### Pygments Fallback

Some Tree-sitter grammars (notably C++) only provide definition captures without reference captures. When `get_tags_raw()` detects definitions but no references, it falls back to Pygments lexer tokenization to extract `Token.Name` tokens as references. This ensures the dependency graph has edges even for languages with incomplete query files.

## Flow Diagram

```mermaid
flowchart TD
    subgraph Input["Source File Processing"]
        A[Source File] --> B[Detect Language]
        B --> C{Language supported?}
        C -->|No| D[Skip file]
        C -->|Yes| E[Select Query File]
    end

    subgraph QuerySelection["Query File Resolution"]
        E --> F{USING_TSL_PACK?}
        F -->|Yes| G[Check tree-sitter-language-pack/]
        F -->|No| I[Use tree-sitter-languages/]
        G --> H{File exists?}
        H -->|Yes| J[Load .scm query]
        H -->|No| I
        I --> J
    end

    subgraph Extraction["Tag Extraction"]
        J --> K[Parse source with Tree-sitter]
        K --> L[Execute query against AST]
        L --> M[Collect captured nodes]
        M --> N{Has references?}
        N -->|Yes| O[Yield def + ref Tags]
        N -->|No, but has defs| P[Pygments fallback for refs]
        P --> O
        N -->|Nothing| D
    end

    subgraph Caching["Tag Caching"]
        O --> Q[Check diskcache by filename + mtime]
        Q --> R{Cache hit?}
        R -->|Yes| S[Return cached tags]
        R -->|No| T[Store tags in cache]
        T --> S
    end

    subgraph Ranking["RepoMap Ranking"]
        S --> U[Build dependency graph]
        U --> V[Run PageRank]
        V --> W[Binary search for token budget]
        W --> X[Render final repo map]
    end
```

## Sequence Diagram

```mermaid
sequenceDiagram
    participant Coder as Coder
    participant RM as RepoMap
    participant Cache as Tag Cache (SQLite)
    participant TS as Tree-sitter Parser
    participant QF as Query File (.scm)
    participant PG as Pygments (fallback)
    participant NX as NetworkX PageRank

    Coder->>RM: get_repo_map(chat_files, other_files)

    loop For each file in repo
        RM->>Cache: get_tags(fname)
        alt Cache hit (mtime matches)
            Cache-->>RM: cached Tag list
        else Cache miss
            RM->>TS: parse(source_code)
            TS-->>RM: AST root node
            RM->>QF: load {lang}-tags.scm
            QF-->>RM: query S-expression
            RM->>TS: query.captures(root_node)
            TS-->>RM: captured nodes with tag names

            alt Only definitions, no references
                RM->>PG: guess_lexer_for_filename(fname)
                PG-->>RM: Token.Name tokens as ref tags
            end

            RM->>Cache: store tags with mtime
        end
    end

    RM->>NX: build graph from tags, run PageRank
    NX-->>RM: ranked file/identifier pairs
    RM->>RM: binary search to fit token budget
    RM-->>Coder: formatted repo map string
```

## State Diagram

```mermaid
stateDiagram-v2
    [*] --> FileReceived: process file for tags

    FileReceived --> CheckLanguage: filename_to_lang()

    CheckLanguage --> Unsupported: language not recognized
    CheckLanguage --> CheckCache: language supported
    Unsupported --> [*]: skip file

    CheckCache --> CacheHit: mtime matches
    CheckCache --> CacheMiss: mtime differs or no entry

    CacheHit --> TagsReady: return cached tags

    CacheMiss --> SelectQueryPack: determine pack

    state SelectQueryPack {
        [*] --> TryLanguagePack: USING_TSL_PACK = true
        [*] --> UseLegacyPack: USING_TSL_PACK = false
        TryLanguagePack --> PackFileFound: .scm exists
        TryLanguagePack --> UseLegacyPack: .scm not found
        PackFileFound --> [*]
        UseLegacyPack --> [*]
    }

    SelectQueryPack --> ParseAST: query loaded
    ParseAST --> RunQuery: AST built
    RunQuery --> ClassifyCaptures: nodes captured

    ClassifyCaptures --> HasBothKinds: defs + refs found
    ClassifyCaptures --> DefsOnly: only defs found
    ClassifyCaptures --> NothingFound: no captures

    HasBothKinds --> StoreCache: yield tags
    DefsOnly --> PygmentsFallback: extract ref tokens
    PygmentsFallback --> StoreCache: yield combined tags
    NothingFound --> [*]: skip file

    StoreCache --> TagsReady: persist to diskcache

    TagsReady --> [*]: tags returned to RepoMap
```

## Adding Support for a New Language

To add repo map support for a new programming language:

1. Ensure Tree-sitter has a grammar for the language (check `grep_ast.parsers.PARSERS`)
2. Create a `{language}-tags.scm` file in the appropriate subdirectory
3. Define `@name.definition.*` captures for functions, classes, methods, etc.
4. Optionally define `@name.reference.*` captures for calls and usages (if omitted, Pygments will provide references)
5. Test with `python -m aider.repomap <files>` to verify tag extraction
6. If using `tree-sitter-language-pack`, place the file in `tree-sitter-language-pack/`; otherwise use `tree-sitter-languages/`

## Example Query (Python)

A simplified example of what a Python tags query looks like:

```scheme
;; Function definitions
(function_definition
  name: (identifier) @name.definition.function)

;; Class definitions
(class_definition
  name: (identifier) @name.definition.class)

;; Function calls (references)
(call
  function: (identifier) @name.reference.call)

;; Attribute access (references)
(call
  function: (attribute
    attribute: (identifier) @name.reference.call))
```

Each `@name.*` capture extracts the identifier text and its line number, producing `Tag` namedtuples that feed into the RepoMap dependency graph.
