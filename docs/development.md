# Development

The [root flake](../flake.nix) delegates the development shell, formatter, and checks to a `dev` flake-parts partition in [dev/](../dev/default.nix). CI runs the shared project policy, and `main` requires its checks before merging, as [CI and policy](#ci-and-policy) describes.

## Host prerequisites

Install Nix with the `nix-command` and `flakes` experimental features enabled, Git for the checkout, and direnv with shell integration. The root `.envrc` uses nix-direnv for flake support, reusing an installed version of at least 3.2.0 or downloading the checksum-verified 3.2.0 release on first activation. This download requires network access. Run `direnv allow` at the repository root after reviewing `.envrc`, or enter the shell directly:

```sh
nix develop --no-update-lock-file
```

The default shell supplies Nix CLI, nix-unit, nil, Git, statix, and treefmt with every program that [dev/treefmt.nix](../dev/treefmt.nix) enables, all from the selected root `nixpkgs`. These tools require no KVM or other virtualization permissions.

Development outputs and hosted CI support `x86_64-linux` and `aarch64-linux`. Validation evidence must identify the actual host and any untested platforms.

## Run checks

Run commands from the repository root. Reject lock updates during ordinary validation so tests use the committed dependencies:

```sh
nix flake check --no-update-lock-file
```

The suite evaluates the public `lib.mkRegistry` function, the registry it returns, the generated and static modules, central data, combined data, and validation using the selected root Nixpkgs module system. Merge tests compare behavior with direct evaluation using the same library. The suites load the `lib` directory and both static modules by path, without the root flake; the library suite constructs and uses a registry with a caller-provided library and no flake inputs. Nix checks option types during evaluation; the project has no separate static typechecker.

The tests follow the devnix-labs test standard. Two nix-unit entry points list their suites by hand, and each suite receives one `testContext` argument from [tests/test-context.nix](../tests/test-context.nix): the selected Nixpkgs `lib` and `pkgs`, the `lib` directory as `registryLib`, the [helpers](../tests/helpers/default.nix) that evaluate the static modules, the [fixtures](../tests/fixtures/default.nix), and, for the integration suites, the flake itself as `self`. The fixtures hold module paths, the example schema and source modules that suites use by path under `schemas` and `sources`, and the evaluated examples under `examples`.

- [tests/unit/](../tests/unit/default.nix) holds the suites that use only `lib` and `mkRegistry`. Each suite of one source file mirrors its path: `lib/check-contribution.nix` maps to `tests/unit/check-contribution.nix`, `lib/default.nix` to `tests/unit/lib.nix`, and `lib/mk-registry.nix` to the suites in `tests/unit/mk-registry/`. The `diagnostics`, `recursion`, and `plain-nix-examples` suites cover several source files.
- [tests/integration/](../tests/integration/default.nix) holds the suites that evaluate NixOS or flake-parts: the static modules (`nixos-module`, `flake-module`, `static-reads`), the NixOS and flake-parts examples (`nixos-example`, `flake-parts-example`), the static `diagnostics` and `recursion` cases, and `flake-outputs`, which checks that the flake's outputs expose the same code that the suites import from source.

[nix-unit's flake-parts module](https://github.com/nix-community/nix-unit) runs both entry points. [dev/default.nix](../dev/default.nix) passes them the flake's inputs and exposes them as the `unit` and `integration` attributes of the `tests.systems.<system>` output. The module's `nix-unit` check runs that output in the build sandbox with nix-unit from the selected `nixpkgs`, overriding every root input with the selected one, so the policy's `nixpkgs` overrides reach the suites. The check copies each input into a store in its build directory, so each run first copies the Nixpkgs source. treefmt-nix's flake-parts module adds the `treefmt` check, and [dev/checks.nix](../dev/checks.nix) adds `lint`.

`nix flake check --no-update-lock-file` runs all tests, and the suites assert the result of every example. To run one entry point, or one suite in it, with the locked nix-unit and report each case, pass its attribute path under `tests.systems.<system>`:

```sh
nix run --inputs-from . nixpkgs#nix-unit -- --flake .#tests.systems.x86_64-linux.unit
nix run --inputs-from . nixpkgs#nix-unit -- --flake .#tests.systems.x86_64-linux.integration.diagnostics
```

To run one case, select its suite and name the case with `--attr`; nix-unit treats a selected case path as a suite:

```sh
nix run --inputs-from . nixpkgs#nix-unit -- --flake .#tests.systems.x86_64-linux.unit.diagnostics --attr testInvalidPort
```

Add `--override-input nixpkgs <flake-ref>` to run the suites against another Nixpkgs. To run every suite as the policy does, build the check:

```sh
nix build --no-update-lock-file --no-link .#checks.x86_64-linux.nix-unit
```

The alternate-package test selects Prometheus from a separately extended package set while retaining the selected NixOS module system. It verifies package selection and registry behavior without a second Nixpkgs input. No test mixes packages from different Nixpkgs revisions; the policy's stable and unstable test runs cover the full suite.

The static flake-module tests use the root `flake-parts` input with the selected root module library. They evaluate the project-level registry with real NixOS nodes, composed project settings, explicit membership, empty nodes, and separate schema/central and node arguments. A further case checks that a NixOS configuration rejects the module by its class. The [separate-source example tests](../tests/integration/flake-parts-example.nix) call the flake-parts example with the path-based exports and check its configured NixOS ports, completed partial records, distinct local contributions, and dependent backup command. Its nodes are evaluation-only configurations for the selected system. The diagnostic suite covers missing required settings, duplicate node names, and source attribution for central conflicts.

The [static read tests](../tests/integration/static-reads.nix) cover independent central and combined reads, partial records, strict and lazy collections, and explicit validation through consumer flake checks. They demand the check's derivation for valid data, while ordinary reads leave validation unevaluated. The diagnostic suite verifies error attribution through this flake-check path; the recursion suite also covers collection forcing, value cycles, and node imports selected from the `registry` module argument.

The [example guide](examples.md) lists the plain-Nix, NixOS, and flake-parts examples and expected results.

### Failure and diagnostic tests

Failure cases set nix-unit's `expectedError`, which also catches native type errors and infinite recursion that `builtins.tryEval` cannot. The ordering cases show that whole-contribution ordering fails, the recursion suites ([unit](../tests/unit/recursion.nix) and [integration](../tests/integration/recursion.nix)) demand strict collection reads, cyclic values, and copies keyed through references, and the diagnostic suites ([unit](../tests/unit/diagnostics.nix) and [integration](../tests/integration/diagnostics.nix)) assert option paths, node identities, and available source filenames rather than complete error snapshots. Each diagnostic case matches one regex that lists those facts in message order.

nix-unit matches the error message but not its trace, so library errors name their node and source file in the message itself. A native module-system error, such as a second `registry` option declaration, keeps the node name only in the trace. Tests use `tryEval` only to compare whether reads succeed or fail, as the laziness cases do.

Registry behavior, including merging, priorities, ordering, partial records, contribution checks, and validation, is tested once, through `lib.evalModules` nodes that import `registry.module`. Every node imports the same static NixOS module, so a NixOS case stays only if it covers what NixOS adds: the [NixOS module suite](../tests/integration/nixos-module.nix) covers the `registry` argument in real NixOS nodes, whole-contribution overrides, a second import of the static module through the flake's `nixosModules.default`, option listings, and separate schema and node arguments, and the `nixos` group of the integration diagnostic suite covers error attribution to a NixOS node's source file. A static flake-parts module case stays only if it covers settings composed from several project modules, the registry's shape, the module's class, the flake-check derivation, or the example's end-to-end result.

## Formatting and lint

[dev/treefmt.nix](../dev/treefmt.nix) configures [treefmt-nix](https://github.com/numtide/treefmt-nix), which builds the root formatter and the `treefmt` check from the same programs: nixfmt and deadnix for Nix, actionlint for the workflows, and Prettier for Markdown, YAML, and JSON. Format and fix the tree, or only the given files:

```sh
nix fmt --no-update-lock-file
nix fmt --no-update-lock-file -- <path>...
```

deadnix runs with `--edit`, so `nix fmt` also removes dead code; review the diff before committing. To check without changing files, build the `treefmt` check. It fails when a program would change a file or reports a finding that it cannot fix, and its log shows the diff that `nix fmt` would make. The `lint` check runs `statix check`, which also reports the lints that `statix fix` cannot fix:

```sh
nix build --no-update-lock-file --no-link .#checks.x86_64-linux.treefmt
nix build --no-update-lock-file --no-link .#checks.x86_64-linux.lint
```

`nix flake check --no-update-lock-file` runs both. The programs come from the selected `nixpkgs`, so the policy's unstable run can report findings of a newer tool release before the committed `nixpkgs` reaches it; fix them, or configure the tool to keep its old behavior.

treefmt-nix excludes lockfiles, local runs skip Git-ignored files, and the check sees only the flake source, so the configuration needs no excludes. Current fixtures are Nix modules whose exact text is not asserted, so they remain formatted; exclude future exact-text fixtures explicitly with `settings.excludes`. Prettier preserves existing prose wrapping; new prose uses one source line per paragraph.

## Dependencies and policy

The root declares two inputs, `nixpkgs` and `flake-parts`, whose exact revisions are recorded in [flake.lock](../flake.lock). The `flake-parts` library follows `nixpkgs`, so consumers lock no second Nixpkgs. Development-only inputs (`nix-unit` and `treefmt-nix`) live in [dev/\_inputs/flake.nix](../dev/_inputs/flake.nix) and [dev/\_inputs/flake.lock](../dev/_inputs/flake.lock), loaded through `partitions.dev.extraInputsFlake` so consumers never lock or fetch them; their own `nixpkgs` inputs follow nothing because their flake-parts modules take packages from the root flake's `perSystem`. Development tools, formatting, all examples, and all root checks use the selected root `nixpkgs`, including the flake-parts example and static flake-module tests. The committed `nixpkgs` revision may differ from the policy's stable and unstable pins. Update it deliberately with `nix flake update nixpkgs`, commit the lock, and rerun ordinary and compatibility checks.

The flake-parts example has no lock of its own. Root checks call it as a function with the root `flake-parts` input and the selected `nixpkgs`, so the policy's `nixpkgs` override also controls it, and `nix flake check --no-update-lock-file` covers it without a separate validation step. Update `flake-parts` deliberately with `nix flake update flake-parts`, commit the lock, and rerun ordinary and compatibility checks.

The public exports load through a [plain import by path](api.md#plain-import-access), while normal flake consumers acquire the root inputs in their lock graphs. The shared policy bundles its stable and unstable pins, so the root needs no additional input or compatibility flake. [ADR 0001](adr/0001-separate-test-dependencies-from-root-inputs.md) records this separation and its coverage trade-off; [ADR 0002](adr/0002-assemble-the-root-flake-with-flake-parts.md) records the flake-parts root, the `dev` partition, and path-based plain imports. [ADR 0003](adr/0003-run-the-suite-with-nix-unit.md) records the nix-unit suite and its `pkgs.nix-unit` source, and [ADR 0004](adr/0004-adopt-the-devnix-labs-test-standard.md) the unit and integration entry points and nix-unit's flake-parts module, which supplies the `tests` output. [ADR 0005](adr/0005-format-and-lint-with-treefmt-nix.md) records the treefmt-nix input and the `treefmt` check.

## CI and policy

The [CI workflow](../.github/workflows/check.yml) calls the [shared project policy](https://github.com/petohorvath/nixos-project-policy/blob/v0.6/POLICY.md) in a job named `Policy`. The workflow's `uses:` reference selects the policy release. Apart from the changelog and historical citations in ADRs, that reference and the policy link in this paragraph are the only places that name the policy version; a policy upgrade updates both and adds a changelog entry.

The workflow runs for every opened, synchronized, or reopened PR, for pushes to `main`, and on manual dispatch, with read-only repository permissions. The caller sets no inputs, so the policy runs on its default systems, `x86_64-linux` and `aarch64-linux`. The policy repository is not a flake input, shell dependency, or build dependency.

The policy checks the inputs, public outputs, development shell, and formatter. It also evaluates every root output and builds every entry of the `checks` output with the locked `nixpkgs` and with the stable and unstable nixpkgs pins that each policy release bundles, so the `nix-unit`, `treefmt`, and `lint` checks run on every system. To run the same checks locally, use the policy's `check .` and `test . --nixpkgs locked|stable|unstable` commands as its [README](https://github.com/petohorvath/nixos-project-policy#local-check) describes. Each local run covers only its host system.

The policy's Caller section lists the statuses to require, and the workflow's `Plan` job writes them to its step summary on every run. GitHub requires an up-to-date PR and these statuses on `main`, including for administrators. The project has no VM tests, so no VM test status applies. Passing local checks does not configure GitHub settings or authorize a merge.

### Compatibility checks

The stable and unstable test runs override root `nixpkgs` with `--override-input`, verify the effective input through Nix metadata, and run the full root suite. When a run's `nixpkgs` revision equals that of an earlier mode, in the order locked, stable, unstable, it instead passes without building and names that mode in its report. They use a different effective graph from the committed-lock check, and they fail if the run changes the lock or the sources. The pins stay outside the root lock and consumer dependency graphs, so a pin bump in a policy patch release needs no change here. Nix may reuse cached builds, so a passing run does not mean every check executed again.

## Documentation and issues

Keep the [README](../README.md) focused on the first complete use of the library. Describe arguments and behavior in the [API reference](api.md), and runnable examples in the [example guide](examples.md). Use the terms in [GLOSSARY.md](../GLOSSARY.md) and follow [CONTRIBUTING.md](../CONTRIBUTING.md) for review and releases.

Issues and specifications live in [GitHub Issues](https://github.com/petohorvath/nixos-registry/issues). Keep validation evidence on the relevant PR and CI run. Agent-specific issue instructions are in the [issue-tracker guide](agents/issue-tracker.md).
