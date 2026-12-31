module J = Plan_json
module T = Fragment_table

type resolve =
  kind:string -> string -> field:string option -> (string, string) result

let ( let* ) = Result.bind
let all_ok = Table_decode.all_ok
let call_fields = [ "id"; "fragment"; "args"; "why"; "skip_if" ]

let check_fields (call : J.fields) =
  match List.find_opt (fun (k, _) -> not (List.mem k call_fields)) call with
  | Some (k, _) -> Error (k ^ " is not a field a fragment call takes.")
  | None -> Ok ()

(* An argument: a key the game looks up, a whole number or a list. *)
type arg =
  | Key of { kind : string; key : string }
  | Number of int
  | Strings of string list

let strings_arg (p : T.param) value =
  let one = function `String s -> Some s | _ -> None in
  match value with
  | `List l when List.for_all (fun v -> one v <> None) l ->
      Ok (p.param, Strings (List.filter_map one l))
  | _ -> Error ("args." ^ p.param ^ " is not a list of strings.")

let arg (p : T.param) value =
  match (p.param_kind, value) with
  | kind, `Int n when kind = T.number_kind -> Ok (p.param, Number n)
  | kind, _ when kind = T.number_kind ->
      Error ("args." ^ p.param ^ " is not a whole number.")
  | kind, value when kind = T.strings_kind -> strings_arg p value
  | kind, `String key -> Ok (p.param, Key { kind; key })
  | _ -> Error ("args." ^ p.param ^ " is not a string.")

let named = function [] -> "none" | l -> String.concat ", " l

(* The call's args, by name: exactly the fragment's params, each of its
   kind. *)
let args (f : T.fragment) (call : J.fields) =
  let given = J.object_field "args" call in
  let names = List.sort compare (List.map fst given) in
  let params = List.map (fun (p : T.param) -> p.param) f.params in
  if names = List.sort compare params then
    all_ok
      (List.map
         (fun (p : T.param) -> arg p (List.assoc p.param given))
         f.params)
  else
    Error
      (Printf.sprintf "%s takes args %s, not %s." f.name (named params)
         (named names))

let text (name, field) =
  match field with
  | None -> "{" ^ name ^ "}"
  | Some f -> "{" ^ name ^ "." ^ f ^ "}"

(* [s] with every [sub] replaced by [by]. *)
let replace_all ~sub ~by s =
  let n = String.length sub and b = Buffer.create (String.length s) in
  let rec go i =
    match Strings.Find.substring ~from:i s sub with
    | None -> Buffer.add_string b (String.sub s i (String.length s - i))
    | Some j ->
        Buffer.add_string b (String.sub s i (j - i));
        Buffer.add_string b by;
        go (j + n)
  in
  go 0;
  Buffer.contents b

(* The string with each placeholder filled in by the game. *)
let fill (resolve : resolve) given s =
  let one acc ((name, field) as p) =
    let* s = acc in
    let* by =
      match (List.assoc name given, field) with
      | Key { kind; key }, _ -> resolve ~kind key ~field
      | Number n, None -> Ok (string_of_int n)
      | Strings l, None -> Ok (String.concat "," l)
      | Number _, Some f -> Error (Printf.sprintf "a number has no %s" f)
      | Strings _, Some f -> Error (Printf.sprintf "a list has no %s" f)
    in
    Ok (replace_all ~sub:(text p) ~by s)
  in
  List.fold_left one (Ok s) (T.placeholders s)

(* The number or list whose placeholder is the whole string, if it is one. *)
let whole_value given s : Yojson.Safe.t option =
  let value (name, arg) =
    match arg with
    | Number n when s = text (name, None) -> Some (`Int n)
    | Strings l when s = text (name, None) ->
        Some (`List (List.map (fun v -> `String v) l))
    | _ -> None
  in
  List.find_map value given

let rec substitute resolve given :
    Yojson.Safe.t -> (Yojson.Safe.t, string) result = function
  | `String s -> (
      match whole_value given s with
      | Some value -> Ok value
      | None -> Result.map (fun s -> `String s) (fill resolve given s))
  | `List l ->
      Result.map
        (fun l -> `List l)
        (all_ok (List.map (substitute resolve given) l))
  | `Assoc f ->
      let field (k, v) =
        Result.map (fun v -> (k, v)) (substitute resolve given v)
      in
      Result.map (fun f -> `Assoc f) (all_ok (List.map field f))
  | other -> Ok other

(* A fragment event's id is a suffix: [""] is the call's own id, ["walk"]
   is [CALL.walk]; a call with no id keeps the fragment's ids as they are. *)
let event_id call_id suffix =
  if suffix = "" then call_id
  else if call_id = "" then suffix
  else call_id ^ "." ^ suffix

(* An event's or a call's skip_if flags; none when it has none. *)
let skip_flags fields =
  match List.assoc_opt "skip_if" fields with
  | Some (`List flags) ->
      List.filter_map (function `String f -> Some f | _ -> None) flags
  | _ -> []

(* One of the fragment's events, filled in for the call: its own skip_if
   flags, then the call's. *)
let instance resolve ~call given template =
  let* filled = substitute resolve given (`Assoc template) in
  let filled = J.fields_of filled in
  let call_id = Option.value ~default:"" (J.string_field "id" call) in
  let id =
    event_id call_id (Option.value ~default:"" (J.string_field "id" filled))
  in
  let why =
    match (J.string_field "why" filled, List.assoc_opt "why" call) with
    | None, Some why -> [ ("why", why) ]
    | _ -> []
  in
  let own = skip_flags filled and calls = skip_flags call in
  let skip =
    match own @ calls with
    | [] -> []
    | flags -> [ ("skip_if", `List (List.map (fun f -> `String f) flags)) ]
  in
  let filled = List.filter (fun (k, _) -> k <> "skip_if") filled in
  Ok (`Assoc (J.set "id" (`String id) filled @ skip @ why))

let expand_call table resolve call name =
  let* () = check_fields call in
  let* fragment = T.find table name in
  let* given = args fragment call in
  all_ok (List.map (instance resolve ~call given) fragment.events)

let step table resolve () event =
  let* events =
    match List.assoc_opt "fragment" event with
    | None -> Ok [ `Assoc event ]
    | Some (`String name) -> expand_call table resolve event name
    | Some _ -> Error "fragment is not a string."
  in
  Ok (events, ())

let expand table resolve ~source json =
  J.rewrite_events ~source ~start:(fun _ -> ()) ~step:(step table resolve) json
