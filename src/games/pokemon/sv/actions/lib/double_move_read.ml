open Sv_readers
open Battle_press

(* An action menu with its cursor on Battle reads as the move menu on slot 1,
   so a move menu counts only with its PP digits showing. *)
let menu m =
  match (Battle_move_menu.shown_with_pp m, Battle_move_menu.read m) with
  | Some s, _ -> `Move_menu s
  | None, Some _ -> `Action_menu
  | None, None ->
      if Option.is_some (Battle_menu.read m) then `Action_menu else `Neither

let menu_gone () =
  match Option.map menu (read_frame ()) with
  | Some (`Move_menu _) -> None
  | Some (`Action_menu | `Neither) | None -> Some ()

let after_choice slot () =
  match Option.map menu (read_frame ()) with
  | Some (`Move_menu s) when s = slot -> Some `Move
  | Some `Action_menu -> Some `Action
  | Some (`Move_menu _ | `Neither) | None -> None

let refusal_holds slot =
  wait_ms settle_ms;
  after_choice slot () = Some `Move
