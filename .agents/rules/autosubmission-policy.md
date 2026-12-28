---
trigger: model_decision
description: Read before merging a PR, marking one ready, or deciding whether a PR needs the user's review.
harness: project
---

# Risk-based autosubmission policy — GamePilot

GamePilot classifies every PR into one of four risk tiers (**Tiers 0–3**). The PR gate
(`dev/review/gate_row.py`, invoked by `dev/review/pr_gate_status.sh` and `dev/review/merge_pr.sh`)
enforces the tier automatically from the PR's file list, diff size, reviews, and labels.

## Tiers 0–3

| Tier | Scope | Gate path | `gate_row.py` `NEXT` |
|---|---|---|---|
| **Tier 0** (zero-runtime-impact) | Docs-only (every file `.md` or under `docs/`, excluding `docs/design/` and gate/policy files); `.ml` comment-only (`status == modified`, `.ml` only, `<= 20` files, `<= 400` changed lines, verified by `dev/lint/lib/comment_only.ml` via `dev/review/annotate_comment_only.py`); waiver-shrink-only (`dev/lint/ocaml_lint_exceptions.conf`, `additions == 0`, `deletions > 0`). | CI green → squash merge (`qc-structural` skipped). Prose-only `.md` outside `docs/guide/` and `.agents/` needs only `review-tools`. | `merge` (docs-only) or `merge (tier 0: <reason>)` |
| **Tier 1** (low-risk mechanical / local) | Standard implementation, test, and mechanical code-health PRs within `<= 15` files and `<= 400` changed lines, touching no structural boundary. | CI green → `qc-structural` `APPROVED` at tip → squash merge. | `merge` |
| **Tier 2** (medium-risk structural / large) | Adds, deletes, or renames a library module or `dune` file under `src/`; edits a shared `.mli` (`src/base/`, `src/core/`, `src/engine/`, `src/pokemon/`); edits a format (`protocol/`, `*_decode.ml`); or exceeds Tier 1 bounds (`> 15` files or `> 400` changed lines). | CI green → `qc-structural` `APPROVED` at tip → squash merge (with user spot-check cadence). | `merge (structural: <reason>)` |
| **Tier 3** (high-risk mandatory user review) | `reworked twice` (`>= 2` `NEEDS_REWORK` verdicts, unless labeled `console:tested`: then Tier 2), `design doc` (`docs/design/`; not one in which only code names in backticks, and where those names link, were changed, as `dev/review/annotate_doc_renames.py` finds), `gate/policy` (files below), or `review:user` label. | CI green → `qc-structural` `APPROVED` (unless skipped) → wait for user approval + `user:approved` label → squash merge. | `user review (<reason>)` → `merge (structural: user approved)` |

### Gate and policy files (Tier 3 `gate/policy`)

Any PR touching these files or prefixes modifies the gate, reviewer rules, or CI itself and waits
for the user:

- `AGENTS.md`
- `.agents/rules/autosubmission-policy.md`
- `.agents/rules/qc-structural-authority.md`
- `.agents/rules/operating-rules.md`
- `.agents/agents/qc-structural.md`
- `dev/lint/lib/comment_only.ml`
- `dev/lint/lib/comment_only.mli`
- `dev/review/`
- `.agents/checks/`
- `.github/workflows/`

## Code-health area mapping

| Area | Typical change | Tier | Required checks | Spot-check cadence |
|---|---|---|---|---|
| **Comments** | `.ml` comment-only cleanup (`<= 20` files, `<= 400` lines; OCaml attributes `[@...]` count as code) | Tier 0 | Full CI + `dev/lint/lib/comment_only.ml` | Periodic audit of `merge (tier 0: comment-only)` commits |
| **Comments (`.mli` or oversized)** | `.mli` doc comments, or `.ml` comment sweeps `> 20` files / `> 400` lines | Tier 1 (or Tier 2 if shared `.mli` / large diff) | Full CI + `qc-structural` | Standard Tier 1 / Tier 2 cadence |
| **Waiver cleanup** | Deleting stale lines from `dev/lint/ocaml_lint_exceptions.conf` (`additions == 0`) | Tier 0 | Full CI (`lint_ocaml.sh` proves waivers were unused) | Periodic audit of `merge (tier 0: waiver-shrink)` commits |
| **Mechanical duplication** | Extracting a local helper or deduplicating plan steps (`<= 15` files, `<= 400` lines) | Tier 1 | Full CI + `qc-structural` | Standard Tier 1 |
| **Other rule fixes** | Fixing `review-rules.md` or `lint_ocaml.sh` violations (magic numbers, `no_exceptions`, naming) | Tier 1 (Tier 2 if adding/moving modules or `> 15` files / `> 400` lines) | Full CI + `qc-structural` | Standard Tier 1 / Tier 2 |
| **Over-complexity** | Splitting long functions or reducing nesting within a module (`<= 15` files, `<= 400` lines); cross-module splits or large refactors | Tier 1 (local) / Tier 2 (new modules or large diff) | Full CI + `qc-structural` | Hold `>= 1` Tier 2 PR per stack or per ~5 structural merges |
| **Conceptual cross-layer** | Changing shared `.mli` (`src/base/`, `src/core/`, `src/engine/`, `src/pokemon/`), `protocol/`, or `*_decode.ml`; accompanied by `docs/design/` | Tier 2 (Tier 3 if `docs/design/` or `review:user`) | Full CI + `qc-structural` (+ user approval for Tier 3) | Hold `>= 1` Tier 2 PR per stack or per ~5 structural merges; all Tier 3 held |
| **Harness / gate / policy** | Editing `AGENTS.md`, `dev/review/`, `.agents/checks/`, `.github/workflows/`, or gate rule docs | Tier 3 | Full CI + `qc-structural` (if non-docs) + user approval | 100% user-reviewed |

## Spot-check cadence

- **Tier 0**: No pre-merge human hold. Audited retroactively via commit history and
  `sh dev/review/ungated_merges.sh`.
- **Tier 1**: Merges on green CI + `qc-structural` `APPROVED` without human hold; the user reviews
  by exception on `FLAG`s or `NEEDS_REWORK` escalations.
- **Tier 2**: Merges on green CI + `qc-structural` `APPROVED`, while the main session holds at
  least one structural PR per stack or per ~5 structural merges for the user to spot-check
  (`.agents/rules/operating-rules.md`).
- **Tier 3**: Always held until the user approves (in chat or on GitHub) and the main session adds
  `user:approved`.

## Rollback and circuit-breaker guardrails

- **Conservative fallback on detection**: `dev/lint/lib/comment_only.ml` and
  `dev/review/annotate_comment_only.py` treat any lex error, unclosed comment/string, `.mli` file,
  non-`modified` status, `gh api` error, unavailable OCaml checker binary, or OCaml attribute
  change as `commentOnly: false`, falling back to Tier 1 (`qc-structural` required).
- **Immediate revert on `main` breakage**: If any Tier 0 or Tier 1 autosubmitted PR breaks `main`
  CI or causes a console regression, open a revert PR immediately and pause autonomous merges in
  that tier until the root cause is fixed.
- **False-positive circuit breaker**: If `dev/lint/lib/comment_only.ml` ever classifies a semantic
  edit as comment-only, disable comment-only Tier 0 immediately and add a failing regression case to
  `dev/lint/test/test_ocaml_lint.ml` before re-enabling.
- **Automatic escalation**: Two `NEEDS_REWORK` verdicts escalate any PR to Tier 3 (`reworked
  twice`), unless it carries `console:tested` (its body links a console run of the change, as
  `.agents/rules/operating-rules.md` says): then it is Tier 2, `merge (structural: reworked twice,
  console tested)`. Adding the `review:user` label escalates any PR (including Tier 0) to Tier 3.
- **Single merge path**: Agents merge only via `sh dev/review/merge_pr.sh`, which checks the gate
  at the exact head SHA passed to GitHub's squash merge API.
