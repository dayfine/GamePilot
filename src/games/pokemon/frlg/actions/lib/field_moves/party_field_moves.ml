type t = {
  mutable users : Field_move_users.t;
  saved_users : Saved_field_move_users.t;
}

let create ?(saved = Saved_field_move_users.create Field_move_users.empty) () =
  { users = Saved_field_move_users.users saved; saved_users = saved }

let log_rejected ~log entry =
  log
    (Printf.sprintf
       "Field move users: can't read \"%s\"; the party is scanned for it." entry)

let parsed ~log text =
  let parsed = Field_move_users.parse text in
  List.iter (log_rejected ~log) parsed.rejected;
  parsed.users

(* The console's text, the entries not read logged. *)
let load ?path ~log console_id =
  match Field_move_users_file.load_console ?path ~console_id () with
  | Error e ->
      log ("Field move users: can't read the file: " ^ e);
      Field_move_users.empty
  | Ok None -> Field_move_users.empty
  | Ok (Some text) -> parsed ~log text

(* At each save: the text written when it changed. *)
let keeper ?path ~log console_id initial =
  let last = ref (Field_move_users.to_text initial) in
  fun users ->
    let text = Field_move_users.to_text users in
    if text <> !last then
      match Field_move_users_file.save_console ?path ~console_id text with
      | Ok () ->
          last := text;
          log (Printf.sprintf "Field move users set to \"%s\"." text)
      | Error e -> log ("Field move users: not kept: " ^ e)

let kept ?path ~log id =
  let users = load ?path ~log id in
  Saved_field_move_users.create ~keep:(keeper ?path ~log id users) users

let for_console ?path ~log ~console_id () =
  match console_id with
  | None -> create ()
  | Some id -> create ~saved:(kept ?path ~log id) ()

let users t = t.users

let record t ~move ~slot ~species =
  t.users <- Field_move_users.record t.users ~move ~slot ~species

let forget t move = t.users <- Field_move_users.forget t.users move

let invalidate ~log ~why t =
  if Field_move_users.to_text t.users <> "" then
    log (Printf.sprintf "Field move users: forgotten (%s)." why);
  t.users <- Field_move_users.empty

let saved t = Saved_field_move_users.save t.saved_users t.users
let back_to_save t = t.users <- Saved_field_move_users.users t.saved_users
