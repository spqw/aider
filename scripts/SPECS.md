# scripts/ — Development and Release Utilities Specification

## Overview

The `scripts/` directory contains development, release, documentation, and maintenance utilities for the Aider project. These are internal tools used by project maintainers — not part of the Aider application itself. They handle version management, documentation generation, analytics, Docker builds, and miscellaneous development tasks.

## Script Inventory

| Script | Purpose |
|---|---|
| `versionbump.py` | Automates version bumping: validates branch (must be `main`), ensures clean working directory, updates version strings, creates git tags, and pushes releases |
| `blame.py` | Analyzes git blame data between tags to calculate contribution statistics — used to determine what percentage of code was written by Aider itself |
| `homepage.py` | Generates homepage badge data (GitHub stars, PyPI downloads, tokens/week, OpenRouter rank, singularity percentage) by querying BigQuery, GitHub API, and PyPI |
| `update-history.py` | Processes git history to update the `HISTORY.md` changelog |
| `clean_metadata.py` | Cleans and normalizes model metadata files |
| `dl_icons.py` | Downloads and processes icon assets for the website |
| `history_prompts.py` | Generates prompts for LLM-assisted changelog writing |
| `issues.py` | Interacts with GitHub issues for project management |
| `logo_svg.py` | Generates/processes the Aider logo SVG |
| `my_models.py` | Personal model configuration utility |
| `recording_audio.py` | Audio recording utility for voice feature development |
| `redact-cast.py` | Redacts sensitive information from terminal recording casts |
| `tsl_pack_langs.py` | Lists languages supported by the `tree-sitter-language-pack` |
| `yank-old-versions.py` | Removes old versions from PyPI |
| `30k-image.py` | Generates test images for large-image handling tests |
| `pip-compile.sh` | Compiles pinned dependency files from requirements |
| `jekyll_build.sh` | Builds the Jekyll documentation site |
| `jekyll_run.sh` | Runs the Jekyll documentation site locally |
| `tmux_record.sh` | Records terminal sessions via tmux for demos |
| `update-blame.sh` | Shell wrapper for the blame analysis |
| `update-docs.sh` | Updates generated documentation |
| `Dockerfile.jekyll` | Docker configuration for the Jekyll documentation build environment |

## Flow Diagram

```mermaid
flowchart TD
    subgraph Release["Release Pipeline"]
        A[versionbump.py] --> B[Check branch = main]
        B --> C[Check clean working dir]
        C --> D[Bump version string]
        D --> E[Commit & tag]
        E --> F[Push to origin]
        F --> G[PyPI publish via CI]
    end

    subgraph Analytics["Analytics & Homepage"]
        H[homepage.py] --> I[Query BigQuery for download stats]
        H --> J[Query GitHub API for stars]
        H --> K[Query PyPI for install counts]
        H --> L[Query OpenRouter for ranking]
        I --> M[Generate badge data YAML]
        J --> M
        K --> M
        L --> M
    end

    subgraph Documentation["Documentation Pipeline"]
        N[update-docs.sh] --> O[jekyll_build.sh]
        O --> P[Dockerfile.jekyll]
        P --> Q[Built website]
        R[update-history.py] --> S[HISTORY.md]
    end

    subgraph Analysis["Code Analysis"]
        T[blame.py] --> U[git log between tags]
        U --> V[Categorize commits]
        V --> W[Calculate Aider vs human %]
        W --> X[Singularity metric]
    end

    subgraph Maintenance["Maintenance"]
        Y[clean_metadata.py] --> Z[Normalize model configs]
        AA[yank-old-versions.py] --> AB[Remove stale PyPI versions]
        AC[pip-compile.sh] --> AD[Update pinned dependencies]
    end
```

## Sequence Diagram

```mermaid
sequenceDiagram
    participant Dev as Developer
    participant VB as versionbump.py
    participant Git as Git
    participant CI as CI/CD Pipeline
    participant PyPI as PyPI
    participant HP as homepage.py
    participant BQ as BigQuery
    participant GH as GitHub API

    Note over Dev,PyPI: Release Process

    Dev->>VB: run with new version
    VB->>Git: check branch (must be main)
    VB->>Git: check working dir clean
    VB->>VB: update __version__ string
    VB->>Git: commit version bump
    VB->>Git: create version tag
    VB->>Git: push to origin
    Git->>CI: tag push triggers release
    CI->>PyPI: build & publish package

    Note over Dev,GH: Homepage Update

    Dev->>HP: run homepage.py
    HP->>BQ: query download statistics
    BQ-->>HP: weekly token counts
    HP->>GH: query star count
    GH-->>HP: star count
    HP->>HP: calculate singularity %
    HP-->>Dev: updated badge YAML
```

## State Diagram

```mermaid
stateDiagram-v2
    [*] --> Validation: versionbump.py invoked

    state Validation {
        [*] --> CheckBranch: verify main branch
        CheckBranch --> BranchOK: on main
        CheckBranch --> Abort: not on main
        BranchOK --> CheckClean: verify clean workdir
        CheckClean --> CleanOK: no uncommitted changes
        CheckClean --> Abort: dirty working directory
    }

    Abort --> [*]: exit with error

    CleanOK --> BumpVersion: update version strings

    state BumpVersion {
        [*] --> ParseCurrentVersion
        ParseCurrentVersion --> ComputeNewVersion
        ComputeNewVersion --> UpdateFiles
        UpdateFiles --> [*]
    }

    BumpVersion --> CommitAndTag: changes staged

    state CommitAndTag {
        [*] --> GitCommit: commit version files
        GitCommit --> GitTag: create annotated tag
        GitTag --> GitPush: push to remote
        GitPush --> [*]
    }

    CommitAndTag --> [*]: release complete
```

## Usage Notes

- Most scripts are meant to be run from the repository root directory.
- `homepage.py` requires Google Cloud credentials for BigQuery and a GitHub token for API access.
- `versionbump.py` enforces that you must be on the `main` branch with a clean working directory before releasing.
- `blame.py` is used to calculate the "singularity" metric — the percentage of new code in a release that was written by Aider itself, a key marketing data point.
- Shell scripts (`*.sh`) are thin wrappers that set up environments or chain Python scripts together.
- `Dockerfile.jekyll` provides a reproducible build environment for the documentation site, avoiding "works on my machine" issues with Ruby/Jekyll dependencies.
