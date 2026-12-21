(* Who starts a run through the hub, and the scarce-run gate's say on it
   (Run_gate.mli). The decision of which runs ask is Scarce_gate's, on the
   run's own flags, so the hub and the run it starts agree; the question is
   Scarce_verify's. No policy here. *)

type starter =
  | Person
  | Agent of { launch : string option; stale_token : bool }

type t = {
  token : Person_token.t;
  ask : env:string array -> command:string -> string -> Scarce_verify.answer;
  log : string -> unit;
}

let create ?(ask = fun ~env -> Scarce_verify.ask ~env) ?(log = prerr_endline)
    token =
  { token; ask; log }

let refusing =
  create
    ~ask:(fun ~env:_ ~command:_ _ ->
      Refused "this hub was started with no scarce-run gate")
    (Person_token.of_string "")

let launch_header = "X-Scarce-Run-Id"
let command = "gamepilot ui"
let http_forbidden = 403

let non_blank s =
  match String.trim s with "" -> None | trimmed -> Some trimmed

let starter t ~header =
  let sent = header Person_token.header in
  match sent with
  | Some s when Person_token.matches t.token s -> Person
  | Some _ | None ->
      Agent
        {
          launch = Option.bind (header launch_header) non_blank;
          stale_token = Option.is_some sent;
        }

let embed_token t page = Person_token.embed t.token page
let marks = [ Scarce_gate.human_env; Scarce_verify.run_id_env ]

let is_mark entry =
  List.exists (fun k -> String.starts_with ~prefix:(k ^ "=") entry) marks

let without_marks env =
  Array.of_list (List.filter (fun e -> not (is_mark e)) (Array.to_list env))

let inherited_env () = without_marks (Unix.environment ())

(* The marks a run gets from its request. *)
let starter_marks = function
  | Person -> [ Scarce_gate.human_env ^ "=1" ]
  | Agent { launch = Some id; _ } -> [ Scarce_verify.run_id_env ^ "=" ^ id ]
  | Agent { launch = None; _ } -> []

let lookup env key =
  let prefix = key ^ "=" in
  let n = String.length prefix in
  Array.find_map
    (fun e ->
      if String.starts_with ~prefix e then
        Some (String.sub e n (String.length e - n))
      else None)
    env

let stale_note =
  "This page's person token is not this hub's (the hub restarted): reload the \
   page."

let way_in =
  "From the hub, a person starts a console run on its page. An agent sends the \
   request from inside a gate launch (sh dev/lib/scarce-run.sh run --target T \
   --kind K --resource R -- COMMAND) with the header " ^ launch_header
  ^ ": $SCARCE_RUN_ID."

let refusal starter why =
  let stale =
    match starter with
    | Agent { stale_token = true; _ } -> [ stale_note ]
    | Agent { stale_token = false; _ } | Person -> []
  in
  Error (http_forbidden, String.concat "\n" (stale @ [ why; way_in ]))

let ask_gate t starter ~env resource =
  match t.ask ~env ~command resource with
  | Allowed -> Ok ()
  | Refused why -> refusal starter why
  | Unasked why ->
      t.log
        ("hub: could not ask the scarce-run gate (" ^ why
       ^ "), so the run goes on unchecked");
      Ok ()

(* [gamepilot run FLAGS]: the flags, as the run reads them. *)
let run_flags = function _ :: "run" :: flags -> flags | argv -> argv

let admit t starter consoles argv =
  let added = starter_marks starter in
  let env = Array.append (Array.of_list added) (inherited_env ()) in
  let ctx =
    { Scarce_gate.consoles; stdin_is_terminal = false; getenv = lookup env }
  in
  let checked =
    match (starter, Scarce_gate.decide ctx (run_flags argv)) with
    | Person, _ | Agent _, Ok (Not_a_console_run | Human) -> Ok ()
    | Agent _, Ok (Ask resource) -> ask_gate t starter ~env resource
    | Agent _, Error why -> refusal starter why
  in
  Result.map (fun () -> added) checked
