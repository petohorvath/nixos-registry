# Agent instructions

## Development and review

Before implementation, read [CONTRIBUTING.md](CONTRIBUTING.md), the [development guide](docs/development.md), and the shared policy linked from [CI and policy](docs/development.md#ci-and-policy). Use the root shell, formatter, and ordinary checks with committed locks; run the policy's local `check` and `test` commands that [CI and policy](docs/development.md#ci-and-policy) names, except for [docs-only changes](CONTRIBUTING.md#changes-and-review). Preserve plain-import access by path to `lib/`, `nixos/module.nix`, and `flake-module.nix` ([ADR 0002](docs/adr/0002-assemble-the-root-flake-with-flake-parts.md)), and the caller-owned module system. Keep validation evidence on the PR and leave required-status changes, merge, and release approval to a human.

## Agent skills

Shared agent workflow conventions live in [petohorvath/meta](https://github.com/petohorvath/meta/tree/main/docs/agents) (`meta/docs/agents/` at the devnix-labs workspace root): [issue-tracker.md](https://github.com/petohorvath/meta/blob/main/docs/agents/issue-tracker.md), [triage-labels.md](https://github.com/petohorvath/meta/blob/main/docs/agents/triage-labels.md), and [domain.md](https://github.com/petohorvath/meta/blob/main/docs/agents/domain.md). Repository-specific settings:

- **Issue tracker**: GitHub Issues for `petohorvath/nixos-registry`; PRs as a request surface: no.
- **Triage labels**: the five default triage roles (`needs-triage`, `needs-info`, `ready-for-agent`, `ready-for-human`, `wontfix`).
- **Domain docs**: single-context layout with root `GLOSSARY.md` and `docs/adr/`.
