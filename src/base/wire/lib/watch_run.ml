open Json_fields

type json = Yojson.Safe.t
type state = Pending | Current | Passed | Failed | Skipped
type checkpoint = { id : string; state : state; elapsed_ms : int }

type t = {
  mode : string;
  trial : int;
  trials : int;
  passes : int;
  fails : int;
  started_ms : int;
  checkpoints : checkpoint list;
}

let what = "watch.run.params"

let states =
  [
    ("pending", Pending);
    ("current", Current);
    ("passed", Passed);
    ("failed", Failed);
    ("skipped", Skipped);
  ]

let state_of_string s =
  match List.assoc_opt s states with
  | Some state -> Ok state
  | None -> error "%s.checkpoints.state: unknown state %S" what s

let string_of_state state = fst (List.find (fun (_, st) -> st = state) states)

(* Each decoder reads the last field first, as the record expression it
   replaces did, so the first error is the same. *)
let checkpoint_of_json j =
  let what = what ^ ".checkpoints" in
  let* elapsed_ms = int_field what "elapsed_ms" j in
  let* state = string_field what "state" j in
  let* state = state_of_string state in
  let+ id = string_field what "id" j in
  { id; state; elapsed_ms }

let json_of_checkpoint { id; state; elapsed_ms } =
  `Assoc
    [
      ("id", `String id);
      ("state", `String (string_of_state state));
      ("elapsed_ms", `Int elapsed_ms);
    ]

let of_json j =
  let* checkpoints = list_field what "checkpoints" j in
  let* checkpoints = map_list checkpoint_of_json checkpoints in
  let* started_ms = int_field what "started_ms" j in
  let* fails = int_field what "fails" j in
  let* passes = int_field what "passes" j in
  let* trials = int_field what "trials" j in
  let* trial = int_field what "trial" j in
  let+ mode = string_field what "mode" j in
  { mode; trial; trials; passes; fails; started_ms; checkpoints }

let to_json t =
  `Assoc
    [
      ("mode", `String t.mode);
      ("trial", `Int t.trial);
      ("trials", `Int t.trials);
      ("passes", `Int t.passes);
      ("fails", `Int t.fails);
      ("started_ms", `Int t.started_ms);
      ("checkpoints", `List (List.map json_of_checkpoint t.checkpoints));
    ]
