# Building a Pure Nix Flake for Vast.ai CLI

## Introduction

The Vast.ai CLI is a Python-based command-line interface for interacting with the Vast.ai GPU cloud platform. While the upstream project provides installation via pip and uses Poetry for dependency management, we set out to create a pure, declarative Nix flake that would allow users to build and run the CLI without any imperative setup steps, virtual environments, or reliance on cloning the repository locally.

This document chronicles the journey of creating that flake, the technical challenges encountered, and how each was systematically addressed through testing and iteration.

## Initial Exploration

The project structure revealed itself to be a Poetry-based Python package with a `pyproject.toml` file defining its build system and dependencies. The package lives at `github.com/vast-ai/vast-python` and is published to PyPI as `vastai`, currently at version 0.5.0. The main application consists of a large `vast.py` file containing the CLI implementation, along with a small `utils` package and supplementary scripts.

What immediately stood out was the use of `poetry-dynamic-versioning` in the build backend. This plugin determines the package version dynamically from git tags and metadata at build time, which presents an immediate challenge for Nix builds that operate in sandboxed environments without access to git history.

## The Poetry Dynamic Versioning Challenge

The first major hurdle was handling `poetry-dynamic-versioning`. The upstream `pyproject.toml` specified this as both a build dependency and runtime dependency, and configured it to extract version information from git metadata. In a Nix build sandbox, there is no git metadata available, and even if there were, we wanted a pure, deterministic build that didn't depend on repository state.

The solution involved patching the `pyproject.toml` file during the build's `postPatch` phase. We replaced the build backend from `poetry_dynamic_versioning.backend` to the standard `poetry.core.masonry.api`, removed the dynamic versioning configuration sections, and statically set the version number. This approach meant we could control the version explicitly in the flake itself, making it clear what version was being built and ensuring reproducibility.

## Dependency Version Constraints

With the build system sorted, the next challenge emerged during the dependency resolution phase. The upstream project specified very strict version constraints for several dependencies. Some used exact version pinning with `==`, while others used range constraints with upper bounds that were already exceeded by the versions available in nixpkgs.

Rather than blindly relaxing all constraints, we took a methodical approach. We tested each constraint individually by removing one relaxation at a time and attempting to rebuild. The pattern that emerged was illuminating: three dependencies absolutely required relaxation to work with nixpkgs, while one that we initially thought needed patching actually worked fine with its original specification.

The dependency `argcomplete` was pinned to exactly version 3.5.1, but nixpkgs provided 3.6.2. When we attempted to keep the strict pin, the Python runtime dependency checker correctly identified the mismatch and failed the build. Similarly, `python-dateutil` was pinned to version 2.6.1, an ancient release from 2017, while nixpkgs provided 2.9.0.post0. The `cryptography` package presented a different pattern: the upstream specified a range `>=44.0.2,<45.0.0`, but nixpkgs had already moved to version 45.0.4, exceeding the upper bound.

The fourth dependency, `xdg`, turned out to be interesting. We initially assumed it needed to be renamed to `xdg-base-dirs` based on common nixpkgs naming patterns. However, when we tested with the original name `xdg`, it worked perfectly. This revealed that nixpkgs actually has a package called `python3.pkgs.xdg` that matches exactly what the upstream project expected.

## The Import Check Problem

After resolving the dependency issues, builds began succeeding, but they failed during the post-build import check phase. Nix's Python infrastructure includes a `pythonImportsCheck` feature that attempts to import the specified modules to verify they're importable. This is a sanity check to catch issues early.

However, the Vast.ai CLI's `vast.py` module has code at the module level that creates directories using `os.makedirs()`. When the import check tried to import the module in the Nix build sandbox, it attempted to create directories in `$HOME`, which is set to `/homeless-shelter` in Nix builds and isn't writable. This resulted in a permission denied error.

The solution was simple: disable the import check by setting `pythonImportsCheck = [ ]`. While this means we lose automatic import verification, it's the correct tradeoff given that the module's import-time side effects aren't compatible with sandbox builds. The actual functionality can be verified through runtime testing instead.

## Building from GitHub

A key requirement was that the final solution fetch the source code directly from GitHub rather than relying on a local clone. This ensures the flake is self-contained and can be used by anyone without needing to clone repositories first. We configured `pkgs.fetchFromGitHub` to pull from the `vast-ai/vast-python` repository using the `v0.5.0` git tag.

The first attempt used a placeholder hash, which Nix helpfully rejected while providing the correct hash in the error message. After updating with the proper SHA-256 hash, the source fetching worked perfectly, and the flake became truly standalone.

## Comprehensive Testing

With the flake building successfully, we moved to comprehensive functional testing. Using a configured API key, we exercised the major features of the CLI to verify that the Nix-built binary was fully operational.

We started with search functionality, querying for RTX 4090 GPU offers with specific reliability thresholds and observing that the CLI correctly communicated with the Vast.ai API and displayed results in formatted tables. The filtering and sorting features worked as expected, allowing queries like "find RTX 4090s with reliability above 98% ordered by price."

Moving to instance management, we created a test instance with an RTX 4090 GPU, specifying a PyTorch Docker image and SSH access. The CLI successfully communicated with the API, and we received back an instance ID (26846640). We then explored the various instance operations: checking status with `show instances`, retrieving the SSH connection string with `ssh-url`, attempting to fetch logs (which showed appropriate waiting behavior for a newly created instance), and modifying the instance label.

The CLI's debugging features proved valuable during testing. The `--explain` flag provided verbose output showing the exact API request being constructed, including the JSON payload and query parameters. The `--curl` flag generated equivalent curl commands, demonstrating that the CLI's API interactions could be reproduced with standard tools. The `--raw` flag output machine-readable JSON that could be piped to other tools.

Finally, we successfully destroyed the test instance, verifying that the cleanup operation worked correctly and the instance list returned to empty.

## Documentation and Maintainability

Recognizing that this flake involves several non-obvious workarounds, we added comprehensive documentation directly in the flake code. At the top of the file, a detailed comment section explains each major challenge and why specific approaches were taken. This includes documentation of which dependency constraints need relaxing and what versions nixpkgs provides versus what upstream specifies.

The `postPatch` section includes inline comments explaining each substitution. This ensures that future maintainers understand not just what patches are applied, but why they're necessary and what problems they solve.

## Architectural Decisions

The flake follows modern Nix patterns, using `flake-utils` for multi-system support and providing multiple output types. The `packages` output provides both `default` and `vastai` attributes, allowing users to build with either `nix build` or `nix build .#vastai`. The `apps` output enables direct execution via `nix run`, which immediately invokes the CLI without needing to know the binary path. A `devShell` provides a development environment with both the CLI and Python available.

We chose Python 3.12 as the base Python version, aligning with modern Python usage while ensuring compatibility with nixpkgs-unstable's package set. The flake pins to nixpkgs-unstable rather than a specific revision, prioritizing recent package versions over absolute reproducibility. For production use cases requiring stronger guarantees, the nixpkgs input could be pinned to a specific commit hash.

## Results and Conclusion

The resulting flake successfully builds vastai version 0.5.0 in a completely pure, declarative manner. Users can install it with `nix profile install github:user/repo#vastai`, run it directly with `nix run github:user/repo#vastai`, or include it in their own flakes as a dependency. The build process requires no network access beyond fetching the source tarball and binary cache hits, no virtual environments, no pip commands, and no imperative setup steps.

All major CLI features were verified to work correctly: searching offers, creating and managing instances, retrieving connection information, viewing account details, and accessing debugging features. The CLI properly reads the API key from the standard location, formats output correctly, and handles errors gracefully.

The journey from initial exploration to working flake required addressing three distinct technical challenges: replacing dynamic versioning with static versioning, relaxing dependency constraints through systematic testing, and working around import-time side effects. Each challenge was solved through understanding the root cause, implementing a targeted fix, and verifying the solution through testing. The result is a maintainable, well-documented flake that serves as both a working tool and a reference for handling similar Python packaging challenges in Nix.
