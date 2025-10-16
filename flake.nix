{
  description = "Vast.ai CLI - Command line interface for Vast.ai GPU cloud platform";

  # This flake builds the vastai Python package from source using a pure, declarative approach.
  #
  # Key challenges addressed:
  # 1. poetry-dynamic-versioning: The upstream package uses poetry-dynamic-versioning which
  #    requires git metadata at build time. We patch pyproject.toml to use poetry-core with
  #    a static version instead.
  #
  # 2. Version constraints: The upstream pyproject.toml has overly strict version pins that
  #    don't match nixpkgs versions. After testing each constraint individually:
  #    - argcomplete==3.5.1 must be relaxed (nixpkgs has 3.6.2)
  #    - python-dateutil==2.6.1 must be relaxed (nixpkgs has 2.9.0.post0)
  #    - cryptography<45.0.0 must be relaxed (nixpkgs has 45.0.4)
  #    - xdg works with original name (no patching needed)
  #
  # 3. Import check: vast.py creates directories at import time, which fails in the Nix
  #    sandbox with permission errors. We disable pythonImportsCheck to work around this.

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-utils.url = "github:numtide/flake-utils";
  };

  outputs = { self, nixpkgs, flake-utils }:
    flake-utils.lib.eachDefaultSystem (system:
      let
        pkgs = nixpkgs.legacyPackages.${system};

        python = pkgs.python312;

        vastai = python.pkgs.buildPythonPackage rec {
          pname = "vastai";
          version = "0.5.0";
          pyproject = true;

          src = pkgs.fetchFromGitHub {
            owner = "vast-ai";
            repo = "vast-python";
            rev = "v${version}";
            hash = "sha256-9SEPWRZnFRjZHh2NH3rpL3cThDcUAuXmtiU4js48m0g=";
          };

          # Handle poetry-dynamic-versioning which requires git metadata
          # We patch pyproject.toml to use poetry-core instead and set a static version
          postPatch = ''
            # Replace poetry-dynamic-versioning with poetry-core in build-system
            substituteInPlace pyproject.toml \
              --replace-fail 'requires = ["poetry-core>=1.0.0", "poetry-dynamic-versioning>=1.0.0,<2.0.0"]' \
                             'requires = ["poetry-core>=1.0.0"]' \
              --replace-fail 'build-backend = "poetry_dynamic_versioning.backend"' \
                             'build-backend = "poetry.core.masonry.api"'

            # Remove poetry-dynamic-versioning configuration and plugin requirement
            sed -i '/\[tool.poetry-dynamic-versioning\]/,/^$/d' pyproject.toml
            sed -i '/\[tool.poetry.requires-plugins\]/,/^$/d' pyproject.toml

            # Set static version instead of dynamic = ["version"]
            substituteInPlace pyproject.toml \
              --replace-fail 'dynamic = ["version"]' 'version = "${version}"'

            # Remove poetry-dynamic-versioning from runtime dependencies
            substituteInPlace pyproject.toml \
              --replace-fail '"poetry-dynamic-versioning (>=1.8.1,<2.0.0)",' ""

            # Relax overly strict dependency version constraints to match nixpkgs
            # - argcomplete: pyproject wants ==3.5.1, nixpkgs has 3.6.2
            # - python-dateutil: pyproject wants ==2.6.1, nixpkgs has 2.9.0.post0
            # - cryptography: pyproject wants >=44.0.2,<45.0.0, nixpkgs has 45.0.4
            substituteInPlace pyproject.toml \
              --replace-fail '"argcomplete==3.5.1"' '"argcomplete"' \
              --replace-fail '"python-dateutil==2.6.1"' '"python-dateutil"' \
              --replace-fail '"cryptography (>=44.0.2,<45.0.0)"' '"cryptography"'
          '';

          build-system = with python.pkgs; [
            poetry-core
          ];

          dependencies = with python.pkgs; [
            xdg
            argcomplete
            requests
            borb
            python-dateutil
            pytz
            urllib3
            gitpython
            toml
            curlify
            setuptools
            cryptography
          ];

          # The package structure is non-standard - vast.py is a single module, not a package
          # Poetry packaging expects this structure based on pyproject.toml
          # We don't run tests because they require API access
          doCheck = false;

          # Skip import check because vast.py tries to create directories at import time
          # which fails in the Nix build sandbox
          pythonImportsCheck = [ ];

          meta = with pkgs.lib; {
            description = "Command line interface for Vast.ai GPU cloud platform";
            homepage = "https://cloud.vast.ai/";
            license = licenses.mit;
            maintainers = [ ];
            mainProgram = "vastai";
          };
        };

      in
      {
        packages = {
          default = vastai;
          vastai = vastai;
        };

        apps = {
          default = {
            type = "app";
            program = "${vastai}/bin/vastai";
          };
          vastai = {
            type = "app";
            program = "${vastai}/bin/vastai";
          };
        };

        devShells.default = pkgs.mkShell {
          buildInputs = [
            vastai
            python
          ];

          shellHook = ''
            echo "Vast.ai CLI development environment"
            echo "Run 'vastai --help' to get started"
          '';
        };
      }
    );
}
