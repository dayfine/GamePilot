open Json_fields

type json = Yojson.Safe.t
type thread = { name : string; seq : int; t_ms : float }

type t = {
  t_ms : float;
  backend : string;
  client : string option;
  clients : int;  (** connections now *)
  lease : Lease.t option;  (** who may send input; [None] = free *)
  fidelity : string;
  threads : thread list;
  ring_depth : int;
  ring_capacity : int;
  gaps : int;
  gap_frames : int;
}

let what = "status.result"

(* Each decoder reads the last field first, as the record expression it
   replaces did, so the first error is the same. *)
let thread_of_json j =
  let what = what ^ ".threads" in
  let* t_ms = float_field what "t_ms" j in
  let* seq = int_field what "seq" j in
  let+ name = string_field what "name" j in
  { name; seq; t_ms }

let json_of_thread ({ name; seq; t_ms } : thread) =
  `Assoc [ ("name", `String name); ("seq", `Int seq); ("t_ms", `Float t_ms) ]

(* A field that may be [null]: [None] then, else the value [read] reads. *)
let nullable read name j =
  let* v = field what name j in
  match v with `Null -> Ok None | v -> map_option read (Some v)

type counts = {
  ring_depth : int;
  ring_capacity : int;
  gaps : int;
  gap_frames : int;
}

(* [ring] and [gaps] are both looked up before any other field. *)
let counts_of_json ring gaps =
  let* gap_frames = int_field (what ^ ".gaps") "frames" gaps in
  let* gaps = int_field (what ^ ".gaps") "count" gaps in
  let* ring_capacity = int_field (what ^ ".ring") "capacity" ring in
  let+ ring_depth = int_field (what ^ ".ring") "depth" ring in
  { ring_depth; ring_capacity; gaps; gap_frames }

let of_json j =
  let* ring = field what "ring" j in
  let* gaps = field what "gaps" j in
  let* { ring_depth; ring_capacity; gaps; gap_frames } =
    counts_of_json ring gaps
  in
  let* threads = list_field what "threads" j in
  let* threads = map_list thread_of_json threads in
  let* fidelity = string_field what "fidelity" j in
  let* lease = nullable Lease.of_json "lease" j in
  let* clients = int_field what "clients" j in
  let* client = nullable (to_string (what ^ ".client")) "client" j in
  let* backend = string_field what "backend" j in
  let+ t_ms = float_field what "t_ms" j in
  {
    t_ms;
    backend;
    client;
    clients;
    lease;
    fidelity;
    threads;
    ring_depth;
    ring_capacity;
    gaps;
    gap_frames;
  }

let to_json s =
  `Assoc
    [
      ("t_ms", `Float s.t_ms);
      ("backend", `String s.backend);
      ("client", match s.client with Some c -> `String c | None -> `Null);
      ("clients", `Int s.clients);
      ("lease", match s.lease with Some l -> Lease.to_json l | None -> `Null);
      ("fidelity", `String s.fidelity);
      ("threads", `List (List.map json_of_thread s.threads));
      ( "ring",
        `Assoc
          [ ("depth", `Int s.ring_depth); ("capacity", `Int s.ring_capacity) ]
      );
      ("gaps", `Assoc [ ("count", `Int s.gaps); ("frames", `Int s.gap_frames) ]);
    ]

let stuck_limit_ms = 2000.
let age_ms (s : t) (thread : thread) = s.t_ms -. thread.t_ms
let stuck s = List.filter (fun th -> age_ms s th > stuck_limit_ms) s.threads
