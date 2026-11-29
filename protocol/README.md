Golden JSON-RPC 2.0 messages (one file per message). The OCaml types are the source of truth;
the daemon's tests parse every file here, and the OCaml tests round-trip them.

`run_folders/`: small run folders without a run.json (daemon.json, daemon.out, wire.jsonl) and
`facts.json`, each folder's backend, start and end (Unix ms; no `ended_ms` when there is none).
Both readers of an old folder check them: the hub's (`daemon/src/run_history.cpp`, in
`daemon/tests/run_history_test.cpp`) and `gamepilot runs --backfill`'s
(`src/core/run_record/lib/folder_facts.ml`, in `src/core/run_record/test`). A change to one reader
fails until the other and `facts.json` match. No case leans on a file's mtime, which a checkout sets.
