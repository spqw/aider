# tests/ — Test Suite Specification

## Overview

The `tests/` directory contains the comprehensive test suite for Aider, organized into subdirectories by functional area. The suite uses `pytest` as its test runner with `unittest.TestCase` as the base class for most tests. Tests extensively use temporary directories, mock LLM responses, and disposable git repositories to validate behavior in isolation. The suite covers core editing logic, command dispatch, model integration, git operations, repo map generation, terminal I/O, and more.

## Directory Structure

| Directory | Purpose | Key Files |
|---|---|---|
| `tests/basic/` | Core functionality tests (~34 files) | `test_coder.py`, `test_commands.py`, `test_main.py`, `test_repomap.py`, `test_repo.py` |
| `tests/browser/` | Browser/scraping integration tests | Playwright-based web scraping tests |
| `tests/fixtures/` | Test data and language samples | Multi-language source files for parser testing |
| `tests/help/` | Help system tests | RAG-based help retrieval tests |
| `tests/scrape/` | Web scraping tests | URL content extraction tests |

## Test Patterns and Conventions

### Temporary Git Repositories

Most tests create ephemeral git repositories in temp directories. The pattern:

```python
class TestSomething(unittest.TestCase):
    def setUp(self):
        self.tempdir = tempfile.mkdtemp()
        os.chdir(self.tempdir)
        self.repo = git.Repo.init(self.tempdir)
        # ... setup files ...

    def tearDown(self):
        os.chdir(original_dir)
        shutil.rmtree(self.tempdir, ignore_errors=True)
```

This ensures every test starts with a clean git state and avoids cross-test contamination.

### LLM Response Mocking

Tests mock LLM responses rather than making real API calls. The common approach patches the `send` method on coders or uses `MagicMock` to simulate streaming responses:

```python
coder.partial_response_content = "```python\nfile.py\nnew content\n```"
```

This allows testing the full edit-parse-apply pipeline without network calls.

### InputOutput Mocking

The `InputOutput` class is instantiated with `yes=True` to auto-confirm prompts, and output is captured via `StringIO` for assertion:

```python
io = InputOutput(yes=True)
```

## Flow Diagram

```mermaid
flowchart TD
    subgraph TestExecution["Test Execution Pipeline"]
        A[pytest invocation] --> B[Discover test files]
        B --> C[tests/basic/]
        B --> D[tests/browser/]
        B --> E[tests/help/]
        B --> F[tests/scrape/]
    end

    subgraph BasicTests["tests/basic/ — Core Tests"]
        C --> G[test_coder.py]
        C --> H[test_commands.py]
        C --> I[test_main.py]
        C --> J[test_repomap.py]
        C --> K[test_repo.py]
        C --> L[test_editblock.py]
        C --> M[test_io.py]
        C --> N[test_models.py]
        C --> O[test_wholefile.py]
        C --> P[test_udiff.py]
        C --> Q[Other test files...]
    end

    subgraph TestSetup["Common Test Setup"]
        R[Create temp directory] --> S[Initialize git repo]
        S --> T[Create test files]
        T --> U[Mock LLM / IO]
        U --> V[Instantiate component under test]
    end

    subgraph TestTeardown["Common Teardown"]
        W[Remove temp directory] --> X[Restore working directory]
    end

    G --> TestSetup
    H --> TestSetup
    I --> TestSetup
    TestSetup --> Y[Execute test assertions]
    Y --> TestTeardown
```

## Sequence Diagram

```mermaid
sequenceDiagram
    participant Runner as pytest
    participant Test as TestCase
    participant TmpDir as Temp Directory
    participant Git as git.Repo
    participant Mock as Mock LLM
    participant CUT as Component Under Test

    Runner->>Test: setUp()
    Test->>TmpDir: mkdtemp()
    TmpDir-->>Test: /tmp/test_xyz/
    Test->>Git: Repo.init(/tmp/test_xyz/)
    Git-->>Test: repo instance
    Test->>Test: create fixture files
    Test->>Mock: configure mock responses

    Runner->>Test: test_method()
    Test->>CUT: instantiate (e.g., Coder, Commands)
    Test->>CUT: invoke method under test
    CUT->>Mock: call LLM (intercepted)
    Mock-->>CUT: return canned response
    CUT->>TmpDir: modify files
    Test->>Test: assert expected outcomes
    Test->>Git: verify commit state

    Runner->>Test: tearDown()
    Test->>TmpDir: shutil.rmtree()
```

## State Diagram

```mermaid
stateDiagram-v2
    [*] --> Discovery: pytest starts

    Discovery --> Collection: find test_*.py files
    Collection --> Filtering: apply markers/filters

    Filtering --> Execution: tests selected

    state Execution {
        [*] --> SetUp: test begins
        SetUp --> CreateTempDir: allocate workspace
        CreateTempDir --> InitGitRepo: git init
        InitGitRepo --> CreateFixtures: write test files
        CreateFixtures --> ConfigureMocks: mock LLM + IO
        ConfigureMocks --> RunTest: setup complete

        RunTest --> Passing: assertions pass
        RunTest --> Failing: assertion error
        RunTest --> Error: unexpected exception

        Passing --> TearDown
        Failing --> TearDown
        Error --> TearDown

        TearDown --> CleanTempDir: remove workspace
        CleanTempDir --> [*]: test complete
    }

    Execution --> Reporting: all tests done
    Reporting --> [*]: exit with status code
```

## Key Test Files by Component

### `test_coder.py` — Core Coder Tests
Tests the `Coder` base class and edit format implementations. Verifies message building, file tracking, edit application, reflection loops, and cost tracking. The largest and most critical test file.

### `test_commands.py` (~90KB)
Tests every slash command (`/add`, `/drop`, `/commit`, `/model`, `/run`, etc.). Verifies command parsing, file operations, and coder switching behavior.

### `test_main.py` (~62KB)
Tests the application bootstrap process: argument parsing, git detection, config loading, and the main REPL integration. Uses subprocess calls to test CLI behavior end-to-end.

### `test_repomap.py`
Tests the RepoMap system: tag extraction, PageRank ranking, token budget fitting, cache behavior, and language-specific query execution.

### `test_repo.py` (~29KB)
Tests the `GitRepo` wrapper: commit creation, diff generation, `.aiderignore` pattern matching, and subtree-only mode.

### `test_editblock.py`
Tests the SEARCH/REPLACE block parser: exact matching, fuzzy matching, multi-block edits, and edge cases with whitespace and encoding.

### `test_io.py` (~24KB)
Tests the `InputOutput` class: autocompletion, prompt display, confirmation flows, and file encoding handling.

## Running Tests

```bash
# Run all tests
pytest tests/

# Run only core tests
pytest tests/basic/

# Run a specific test file
pytest tests/basic/test_repomap.py

# Run with verbose output
pytest tests/basic/ -v

# Run tests matching a pattern
pytest tests/basic/ -k "test_repo_map"
```

## Test Configuration

The `pytest.ini` at the project root configures test discovery and default options. Tests requiring network access or specific API keys are typically skipped via conditional markers or environment variable checks.
