type 'a t = {
  name : string;
  log : Coord_log.recorder option;
  mutex : Mutex.t;
  cond : Condition.t;
  mutable value : 'a option;
}

let default_name = "ivar"

let create ?log ?(name = default_name) () =
  {
    name;
    log;
    mutex = Mutex.create ();
    cond = Condition.create ();
    value = None;
  }

let fill_locked t v () =
  match t.value with
  | Some _ -> false
  | None ->
      t.value <- Some v;
      Condition.broadcast t.cond;
      true

let record_fill ?summary t v =
  Option.iter
    (fun log ->
      let value = Option.map (fun f -> f v) summary in
      Coord_log.record log (Coord_log.Ivar_fill { name = t.name; value }))
    t.log

let fill ?summary t v =
  if not (Mutex.protect t.mutex (fill_locked t v)) then
    Error (Printf.sprintf "ivar %S is already filled" t.name)
  else (
    record_fill ?summary t v;
    Ok ())

let peek t = Mutex.protect t.mutex (fun () -> t.value)

let await ~scope ~timeout_s t =
  Scope.wait_on_cond ~scope ~mutex:t.mutex ~cond:t.cond ~timeout_s
    ~check:(fun () -> t.value)
    ()
