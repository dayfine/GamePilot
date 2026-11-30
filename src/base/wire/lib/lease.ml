open Json_fields

type json = Yojson.Safe.t
type t = { owner : string; client : string; held_ms : int; ttl_ms : int }

let what = "lease"

(* Last field first, as the record expression this replaces read them, so the
   first error is the same. *)
let of_json j =
  let* ttl_ms = int_field what "ttl_ms" j in
  let* held_ms = int_field what "held_ms" j in
  let* client = string_field what "client" j in
  let+ owner = string_field what "owner" j in
  { owner; client; held_ms; ttl_ms }

let to_json { owner; client; held_ms; ttl_ms } =
  `Assoc
    [
      ("owner", `String owner);
      ("client", `String client);
      ("held_ms", `Int held_ms);
      ("ttl_ms", `Int ttl_ms);
    ]

let acquire_result_of_json j =
  let* lease = field "lease.acquire" "lease" j in
  of_json lease

let json_of_acquire_result t = `Assoc [ ("lease", to_json t) ]

let release_result_of_json j =
  let* released = field "lease.release" "released" j in
  match released with
  | `Bool b -> Ok b
  | _ -> error "lease.release.released: expected a bool"

let json_of_release_result b = `Assoc [ ("released", `Bool b) ]
let held_code = -32004

let refusal (e : Jsonrpc.error) =
  match e.data with
  | Some data when e.code = held_code -> Result.to_option (of_json data)
  | _ -> None

let ms_per_s = 1000

let describe t =
  let who =
    if t.client = "" || t.client = t.owner then t.owner
    else Printf.sprintf "%s (%s)" t.owner t.client
  in
  Printf.sprintf "%s, held %d s" who (t.held_ms / ms_per_s)

let describe_error (e : Jsonrpc.error) =
  match refusal e with
  | Some holder -> "refused: input lease held by " ^ describe holder
  | None -> Printf.sprintf "daemon error %d: %s" e.code e.message
