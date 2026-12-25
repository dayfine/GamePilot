(* Waiting for the answer to a request is a phase of its own: pictures taken
   meanwhile are still the phase's before it. *)
type phase =
  | Off of float option  (** since the picture of this time *)
  | Turning_on of int  (** the request *)
  | On
  | Turning_off of int  (** the request *)

type t = {
  probes : Wire.probe_spec list;
  ids : string list;
  rest_ms : float;
  mutable phase : phase;
  mutable wanted : bool;
}

type answered = Not_its | Now_on | Now_off

let ids t = t.ids

let start ~send ~rest_ms probes =
  let ids = List.map (fun (p : Wire.probe_spec) -> p.id) probes in
  let phase = Turning_on (send (Wire.Subscribe probes)) in
  { probes; ids; rest_ms; phase; wanted = true }

let looked t (f : Wire.frame) =
  List.exists (fun id -> List.mem_assoc id f.probes) t.ids

let picture t ~send f =
  match t.phase with
  | On when looked t f -> t.phase <- Turning_off (send (Wire.Unsubscribe t.ids))
  | Off (Some since) when t.wanted && f.t_ms -. since >= t.rest_ms ->
      t.phase <- Turning_on (send (Wire.Subscribe t.probes))
  | Off None -> t.phase <- Off (Some f.t_ms)
  | Off (Some _) | On | Turning_on _ | Turning_off _ -> ()

let answered t id =
  match t.phase with
  | Turning_on due when due = id ->
      t.phase <- On;
      Now_on
  | Turning_off due when due = id ->
      t.phase <- Off None;
      Now_off
  | _ -> Not_its

let leave t = t.wanted <- false

let taken_up t probes =
  let same = t.probes = probes in
  if same then t.wanted <- true;
  same

let over t =
  match t.phase with
  | Off _ -> not t.wanted
  | On | Turning_on _ | Turning_off _ -> false
