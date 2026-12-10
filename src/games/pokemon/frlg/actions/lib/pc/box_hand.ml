type spot = Title | Slot of int | Button of int

let columns = 6
let rows = 5
let slots = columns * rows
let buttons = 2

(* Each button sits under half the columns. *)
let columns_per_button = columns / buttons

let spot_to_string = function
  | Title -> "title"
  | Slot p -> Printf.sprintf "slot %d" p
  | Button b -> Printf.sprintf "button %d" b

let on_screen = function
  | Title -> true
  | Slot p -> p >= 0 && p < slots
  | Button b -> b >= 0 && b < buttons

(* HandleInput_InBox_Normal. *)
let from_slot p (press : Wire.button) =
  let col = p mod columns in
  match press with
  | Up -> Some (if p >= columns then Slot (p - columns) else Title)
  | Down ->
      Some
        (if p + columns < slots then Slot (p + columns)
         else Button (col / columns_per_button))
  | Left -> Some (Slot (if col <> 0 then p - 1 else p + columns - 1))
  | Right -> Some (Slot (if col <> columns - 1 then p + 1 else p - col))
  | Start -> Some Title
  | _ -> None

(* HandleInput_BoxTitle: LEFT and RIGHT scroll the box, not the hand. *)
let first_below_title = 2

let from_title (press : Wire.button) =
  match press with
  | Up -> Some (Button 0)
  | Down -> Some (Slot first_below_title)
  | _ -> None

(* HandleInput_OnButtons: UP to the bottom row's first or last slot. *)
let from_button b (press : Wire.button) =
  match press with
  | Up -> Some (Slot (if b = 0 then slots - columns else slots - 1))
  | Down | Start -> Some Title
  | Left | Right -> Some (Button ((b + 1) mod buttons))
  | _ -> None

(* UP from the top row goes to the title and DOWN from the bottom row to the
   button below (columns 0-2 PARTY POKéMON, 3-5 CLOSE BOX); START goes to the
   title from a slot or a button. START on the title, any other button and a
   spot off the screen do not move the hand. *)
let step spot press =
  if not (on_screen spot) then None
  else
    match spot with
    | Title -> from_title press
    | Slot p -> from_slot p press
    | Button b -> from_button b press

(* Spots as array indices: the title, the slots, the buttons. *)
let spots = 1 + slots + buttons
let index = function Title -> 0 | Slot p -> 1 + p | Button b -> 1 + slots + b

let moves start =
  [ Wire.Up; Wire.Down; Wire.Left; Wire.Right ]
  @ if start then [ Wire.Start ] else []

type search = {
  came : (int * Wire.button) option array;  (** each spot's (previous, press) *)
  seen : bool array;
  queue : spot Queue.t;
}

(* One press from [here]: a spot not seen yet that the hand may [enter] is
   queued, reached by this press. *)
let visit s ~enter here press =
  match step here press with
  | Some next when (not s.seen.(index next)) && enter next ->
      s.seen.(index next) <- true;
      s.came.(index next) <- Some (index here, press);
      Queue.add next s.queue
  | _ -> ()

(* Breadth-first from [from]: each spot's first-found (previous spot, press),
   so the shortest path, and among those the first in {!moves}' order. *)
let search ~start ~enter from =
  let s =
    {
      came = Array.make spots None;
      seen = Array.make spots false;
      queue = Queue.create ();
    }
  in
  s.seen.(index from) <- true;
  Queue.add from s.queue;
  while not (Queue.is_empty s.queue) do
    let here = Queue.pop s.queue in
    List.iter (visit s ~enter here) (moves start)
  done;
  s.came

let rec walk_back came ~from i acc =
  if i = index from then Some acc
  else
    match came.(i) with
    | None -> None
    | Some (prev, press) -> walk_back came ~from prev (press :: acc)

let no_way ~avoid from to_ =
  Error
    (Printf.sprintf "no way from %s to %s off slots %s" (spot_to_string from)
       (spot_to_string to_)
       (String.concat ", " (List.map string_of_int avoid)))

(* Breadth-first over UP, DOWN, LEFT, RIGHT, START: among equally short paths
   the one whose presses come first in that order. [from] and [to_] may be
   avoided slots (the hand starts or ends there); never LEFT or RIGHT on the
   title. *)
let path ?(start = true) ?(avoid = []) ~from ~to_ () =
  match List.find_opt (fun s -> not (on_screen s)) [ from; to_ ] with
  | Some s -> Error (spot_to_string s ^ " is not on the box screen")
  | None ->
      (* An avoided slot is entered only as the end. *)
      let enter next =
        next = to_
        || match next with Slot p -> not (List.mem p avoid) | _ -> true
      in
      let came = search ~start ~enter from in
      Option.fold ~none:(no_way ~avoid from to_) ~some:Result.ok
        (walk_back came ~from (index to_) [])
