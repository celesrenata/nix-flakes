# MCP Server Packages Overlay
# Packages MCP (Model Context Protocol) servers as proper Nix derivations.
#
# These are pre-built npm packages that ship JS in dist/ or build/.
# Uses a FOD (fixed-output derivation) for npm dependencies since
# registry tarballs don't include package-lock.json.

final: prev:

let
  # Helper: builds a pre-compiled MCP npm package from registry tarball.
  buildMcpServer =
    {
      pname,
      version,
      npmName,
      tarballName,
      entry,
      hash,
      depsHash,
      bin ? pname,
      description,
    }:

    let
      src = final.fetchurl {
        url = "https://registry.npmjs.org/${npmName}/-/${tarballName}-${version}.tgz";
        inherit hash;
      };

      # Fixed-output derivation that installs npm dependencies.
      deps = final.stdenv.mkDerivation {
        name = "${pname}-${version}-deps";
        inherit src;
        sourceRoot = "package";
        outputHashAlgo = "sha256";
        outputHashMode = "recursive";
        outputHash = depsHash;
        nativeBuildInputs = [ final.nodejs final.cacert ];
        buildPhase = ''
          export HOME=$TMPDIR
          npm install --omit=dev --ignore-scripts --no-audit --no-fund
        '';
        installPhase = ''
          mkdir -p $out
          cp -r node_modules $out/
        '';
      };
    in
    final.stdenv.mkDerivation {
      inherit pname version src;
      sourceRoot = "package";

      nativeBuildInputs = [ final.makeWrapper ];

      installPhase = ''
        runHook preInstall

        packageDir="$out/lib/node_modules/${npmName}"
        mkdir -p "$(dirname "$packageDir")" "$out/bin"

        cp -r . "$packageDir"
        ln -s ${deps}/node_modules "$packageDir/node_modules"

        makeWrapper "${final.nodejs}/bin/node" "$out/bin/${bin}" \
          --add-flags "$packageDir/${entry}"

        runHook postInstall
      '';

      meta = with final.lib; {
        inherit description;
        homepage = "https://www.npmjs.com/package/${npmName}";
        mainProgram = bin;
        platforms = platforms.all;
      };
    };
  # Helper: builds a Python MCP server from a GitHub source.
  buildPythonMcpServer =
    {
      pname,
      version,
      src,
      pythonDeps,
      bin ? pname,
      description,
    }:

    let
      python = final.python313;
      pythonWithDeps = python.withPackages pythonDeps;
    in
    final.stdenv.mkDerivation {
      inherit pname version src;

      nativeBuildInputs = [ final.makeWrapper ];

      dontBuild = true;

      installPhase = ''
        runHook preInstall
        mkdir -p $out/lib/${pname} $out/bin
        cp -r . $out/lib/${pname}/
        makeWrapper "${pythonWithDeps}/bin/python" "$out/bin/${bin}" \
          --add-flags "$out/lib/${pname}/mcp_server.py"
        runHook postInstall
      '';

      meta = with final.lib; {
        inherit description;
        mainProgram = bin;
        platforms = platforms.all;
      };
    };

in
{
  mcp-searxng-enhanced = buildPythonMcpServer {
    pname = "mcp-searxng-enhanced";
    version = "0.1.0";
    src = final.fetchFromGitHub {
      owner = "OvertliDS";
      repo = "mcp-searxng-enhanced";
      rev = "master";
      hash = "sha256-a+pV5+VMiN9QNx2t24OeEvIRGt0rGGvyK8EisswGBQY=";
    };
    pythonDeps = ps: with ps; [
      fastmcp
      httpx
      beautifulsoup4
      pydantic
      tzdata
      trafilatura
      python-dateutil
      cachetools
      filetype
      pymupdf
      pymupdf4llm
      lxml
    ];
    bin = "mcp-searxng-enhanced";
    description = "Enhanced MCP server for SearXNG: category-aware web search, scraping, and date/time";
  };

  mcp-server-sequential-thinking = buildMcpServer {
    pname = "mcp-server-sequential-thinking";
    version = "2025.12.18";
    npmName = "@modelcontextprotocol/server-sequential-thinking";
    tarballName = "server-sequential-thinking";
    entry = "dist/index.js";
    bin = "mcp-server-sequential-thinking";
    hash = "sha256-WiHm+kc3IrjmIqm7vdcrxtvN30MPJqtZic0z3+XcdwM=";
    depsHash = if final.stdenv.hostPlatform.isAarch64
      then "sha256-2c+snmvNQeHNOKHBIB0LGCjjrFSa2iGh3L2tlMp9+1A="
      else "sha256-iX0+iMMOO1ImuFeb7K4uX6YvBUbQMiHQNEk2AKwl/zI=";
    description = "MCP server for structured sequential thinking and problem decomposition";
  };

  mcp-server-memory = buildMcpServer {
    pname = "mcp-server-memory";
    version = "2026.1.26";
    npmName = "@modelcontextprotocol/server-memory";
    tarballName = "server-memory";
    entry = "dist/index.js";
    bin = "mcp-server-memory";
    hash = "sha256-cD9iexZwFnV0ofEZAxgWSBvgENaLcv8JypuZ1x5e9SQ=";
    depsHash = if final.stdenv.hostPlatform.isAarch64
      then "sha256-n9JJPa8l90cL78j0Sx5HZD7MpfazXm2Lve9s3XD7UN0="
      else "sha256-RDOBfPgOI6gtYG8CYDkGGqy0OiGNXTIpoRBPWDrgLfQ=";
    description = "MCP server providing persistent knowledge graph memory";
  };

  mcp-server-github = buildMcpServer {
    pname = "mcp-server-github";
    version = "2025.4.8";
    npmName = "@modelcontextprotocol/server-github";
    tarballName = "server-github";
    entry = "dist/index.js";
    bin = "mcp-server-github";
    hash = "sha256-HVsbypMFrfDIBVEx8ihlFMm+pusxEARgiZoe2f/s5cE=";
    depsHash = if final.stdenv.hostPlatform.isAarch64
      then "sha256-XBmhiAnZBs4NorY7UTzKbciS4bYQSuHuO2ATm+t+oms="
      else "sha256-KbcTUqhAxGKKDbRsIQShmuPjDuLcNoNFgLnc8nND+JM=";
    description = "MCP server for GitHub repository interaction";
  };

  any-chat-completions-mcp = buildMcpServer {
    pname = "any-chat-completions-mcp";
    version = "0.1.1";
    npmName = "@pyroprompts/any-chat-completions-mcp";
    tarballName = "any-chat-completions-mcp";
    entry = "build/index.js";
    bin = "any-chat-completions-mcp";
    hash = "sha256-IA1PNlF7pmt3H1nSzxpZ32bxsml7SS6UVrkp0Djw4IM=";
    depsHash = if final.stdenv.hostPlatform.isAarch64
      then "sha256-SPq1I75BYi0e5q5tFFvWCiJ1yG7GRnUM0WOjPUxs8/M="
      else "sha256-gKJW3FPL7C8ocgqiSw+69GyQCM+JKhI+hE56pAtOcQM=";
    description = "MCP server bridging to any OpenAI-compatible chat completions API";
  };

  # Override fastmcp to exclude flaky supabase integration test (needs network in sandbox)
  pythonPackagesExtensions = (prev.pythonPackagesExtensions or []) ++ [
    (pyfinal: pyprev: {
      # nixpkgs ships mcp 2.3.0, which renamed the top-level `McpError`
      # exception to `MCPError`. fastmcp 3.4.7 (and its fastmcp-slim subpackage,
      # which fastmcp depends on) still `from mcp import McpError` across ~22
      # modules and pins `mcp>=1.24.0,<2.0` in its own pyproject — so nixpkgs
      # marks fastmcp-slim `broken = versionAtLeast mcp.version "2"`, which
      # wedges the whole fastmcp stack (and thus mcp-searxng-enhanced).
      #
      # Fix the root cause the way the version solver would: honour fastmcp's
      # `<2.0` constraint by pinning mcp to the newest 1.x (1.30.0). The 1.x
      # dependency set differs from 2.x (httpx not httpx2, adds httpx-sse +
      # pydantic-settings, drops the 2.x-only mcp-types), so override the
      # dependency list to match. This also auto-clears the broken flag since
      # versionAtLeast "1.30.0" "2" == false.
      #
      # Remove once nixpkgs' fastmcp/mcp are mutually version-compatible again.
      mcp = pyprev.mcp.overridePythonAttrs (old: {
        version = "1.30.0";
        src = final.fetchFromGitHub {
          owner = "modelcontextprotocol";
          repo = "python-sdk";
          tag = "v1.30.0";
          hash = "sha256-EkmTqsK+vBJcURuwFkhtNJMFgtzgw/7Cd+Fpav4P/ko=";
        };
        dependencies = with pyfinal; [
          anyio
          httpx
          httpx-sse
          jsonschema
          pydantic
          pydantic-settings
          pyjwt
          python-multipart
          sse-starlette
          starlette
          typing-extensions
          typing-inspection
          uvicorn
        ] ++ pyfinal.pyjwt.optional-dependencies.crypto;
        # test_command_execution shells out (`subprocess.run([...,"--help"])`)
        # to actually run the generated server command, which needs uv/network
        # unavailable in the Nix sandbox. test_lifespan_cleanup_executed is a
        # timing-sensitive Windows-cleanup regression test that flakes under
        # the sandbox with McpError('Connection closed'). Both are test-env
        # artifacts, not code defects.
        disabledTests = (old.disabledTests or []) ++ [
          "test_command_execution"
          "test_lifespan_cleanup_executed"
        ];
        # The websocket test modules import the optional `websockets` dep,
        # which 1.30.0 ships only under the `ws` extra (not a base dependency),
        # so they fail collection with ModuleNotFoundError. Skip the modules
        # rather than pull an optional feature into the base build.
        disabledTestPaths = (old.disabledTestPaths or []) ++ [
          "tests/server/test_websocket_security.py"
          "tests/shared/test_ws.py"
        ];
      });
      fastmcp = pyprev.fastmcp.overrideAttrs (old: {
        disabledTestPaths = (old.disabledTestPaths or []) ++ [
          "tests/server/auth/providers/test_supabase.py"
        ];
        # test_storage_data_structure asserts an OAuth client record byte-for-
        # byte against an inline snapshot. With mcp pinned to 1.30.0 (see the
        # mcp override above), mcp's OAuthClientInformationFull model serialises
        # one extra additive field (allowed_redirect_uri_patterns: None) that
        # fastmcp 3.4.7's snapshot predates — the other 22 fields are identical.
        # Pure version-skew between the snapshot and mcp's model, harmless at
        # runtime; drop once the snapshot matches the pinned mcp.
        disabledTests = (old.disabledTests or []) ++ [
          "test_storage_data_structure"
        ];
      });
      # anyio 4.14.2's check phase is nondeterministic with this pin's
      # Python 3.12/3.14 asyncio and OpenSSL stack (TLS, thread-count, and
      # unhandled-thread warnings fail on different runs). Runtime code is
      # unaffected; remove this once nixpkgs carries a stable check fix.
      anyio = pyprev.anyio.overridePythonAttrs (_: {
        doCheck = false;
      });
      # primp 2.0.1's maturin/rust build vendors native crates whose build
      # scripts nixpkgs' cargoSetupHook steers toward SYSTEM libraries via its
      # cargoUseSystemLibs() policy (it exports ZSTD_SYS_USE_PKG_CONFIG=1,
      # AWS_LC_SYS_USE_SYSTEM=1, ...). The nixpkgs primp expression honours
      # neither, so the build fails twice:
      #
      #   1. zstd-sys: "The pkg-config command could not be found" — no
      #      pkg-config (nativeBuildInputs) and no zstd (buildInputs).
      #   2. aws-lc-sys: "AWS_LC_SYS_USE_SYSTEM=1 requires a system-installed
      #      AWS-LC, but none was found" — no aws-lc (buildInputs).
      #
      # The Nix-idiomatic fix is to satisfy that system-libs policy rather than
      # fight it: supply pkg-config + the system libraries the hook points the
      # build scripts at. Remove once nixpkgs' primp carries these inputs.
      primp = pyprev.primp.overridePythonAttrs (old: {
        nativeBuildInputs = (old.nativeBuildInputs or []) ++ [ final.pkg-config ];
        buildInputs = (old.buildInputs or []) ++ [
          final.zstd
          final.aws-lc
        ];
      });
    })
  ];
}
