# Vast.ai CLI Nix Flake

A pure, declarative Nix flake for the [Vast.ai](https://vast.ai) command-line interface. This flake builds the official Vast.ai CLI from source without requiring pip, virtual environments, or imperative setup steps.

**Note:** This is a community-maintained packaging project and is not affiliated with or endorsed by Vast.ai.

## Quick Start

Run the CLI directly without installing:

```bash
nix run github:sergioahp/vastai-nix -- search offers --limit 5
```

Use in a temporary shell:

```bash
nix shell github:sergioahp/vastai-nix
vastai search offers --limit 5
```

Add to your NixOS or home-manager configuration:

```nix
{
  inputs.vastai.url = "github:sergioahp/vastai-nix";

  # In your NixOS configuration:
  environment.systemPackages = [ inputs.vastai.packages.${system}.default ];

  # Or in home-manager:
  home.packages = [ inputs.vastai.packages.${system}.default ];
}
```

## Features

This flake provides a fully functional build of vastai version 0.5.0, matching the version published on PyPI. The build is completely pure and declarative, fetching source code directly from the official Vast.ai GitHub repository.

All major CLI features are supported, including searching for GPU offers, creating and managing instances, SSH connection management, log retrieval, and account operations. The build includes all necessary Python dependencies resolved from nixpkgs.

## Usage

### Setting up your API key

Before using the CLI, you need to configure your Vast.ai API key. Log in to the Vast.ai console and get your API key from the [CLI settings page](https://vast.ai/console/cli/). Then run:

```bash
vastai set api-key YOUR_API_KEY_HERE
```

The key will be stored in `~/.config/vastai/vast_api_key`.

### Basic commands

Search for available GPU instances:

```bash
vastai search offers 'gpu_ram >= 24' --limit 10
```

Create an instance:

```bash
vastai create instance OFFER_ID --image pytorch/pytorch:latest --ssh
```

List your running instances:

```bash
vastai show instances
```

Get SSH connection details:

```bash
vastai ssh-url INSTANCE_ID
```

Destroy an instance:

```bash
vastai destroy instance INSTANCE_ID
```

For complete documentation of all available commands, see the [official Vast.ai CLI documentation](https://vast.ai/docs/cli/commands).

### Development shell

Enter a development environment with vastai and Python available:

```bash
nix develop github:sergioahp/vastai-nix
```

### Using in your flake

Add this flake as an input to your own flake:

```nix
{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    vastai.url = "github:sergioahp/vastai-nix";
  };

  outputs = { self, nixpkgs, vastai }: {
    # Use vastai.packages.${system}.default in your configuration
  };
}
```

## Technical Details

This flake addresses several challenges in packaging the upstream Vast.ai CLI for Nix:

The upstream project uses poetry-dynamic-versioning to determine version numbers from git metadata at build time. Since Nix builds run in isolated sandboxes without git history, we patch the build configuration to use poetry-core with a static version number instead.

Several dependencies have version constraints that don't match nixpkgs versions. After systematic testing, we relax constraints on argcomplete, python-dateutil, and cryptography to work with available nixpkgs versions while maintaining functionality.

The CLI attempts to create directories at module import time, which fails in Nix's restricted build sandbox. We disable the automatic import check and verify functionality through runtime testing instead.

For a detailed narrative of the development process and technical decisions, see [FLAKE_REPORT.md](FLAKE_REPORT.md).

## Building from source

Clone this repository and build locally:

```bash
git clone https://github.com/sergioahp/vastai-nix.git
cd vastai-nix
nix build
./result/bin/vastai --version
```

## License

This packaging code is released under the MIT License. See [LICENSE](LICENSE) for details.

The Vast.ai CLI itself is released under its own license by Vast.ai. See the [upstream repository](https://github.com/vast-ai/vast-python) for details.

## Contributing

Contributions are welcome. If you encounter issues with the flake or have improvements to suggest, please open an issue or pull request.

## Disclaimer

This project is provided "as is" without warranty of any kind. It is a community packaging effort and is not officially supported by Vast.ai. For official support, please contact Vast.ai directly.
