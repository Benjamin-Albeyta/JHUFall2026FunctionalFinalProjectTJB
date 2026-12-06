(** {2 Example of data} *)

type datum =
  | IntCell of int
  | StringCell of string
  | BoolCell of bool
  | FloatCell of float

module type DATUM = sig
  type t = datum
  val to_string : t -> string
  val compare : t -> t -> int
  val hash : t -> int
  val equal : t -> t -> bool
end

module Value : DATUM = struct
  type t = datum
  let to_string (x : t) : string =
    match x with
    | IntCell x -> string_of_int x
    | StringCell x -> x
    | BoolCell x -> string_of_bool x
    | FloatCell x -> string_of_float x

  let compare x y = String.compare (to_string x) (to_string y)
  let hash x = Hashtbl.hash (to_string x)
  let equal x y = String.equal (to_string x) (to_string y)
end

module type INDICATOR = sig
  type t
  val compare : t -> t -> int
  val hash : t -> int
  val equal : t -> t -> bool
end

module Indicator : INDICATOR = struct
  type t = int
  let compare = Int.compare
  let hash = Int.hash
  let equal = Int.equal
end

(** {2 Example of a graph} *)

module Vertex = struct
  type t = string
  let compare = String.compare
  let hash = Hashtbl.hash
  let equal = String.equal
end

module Dag = Graph.Imperative.Digraph.Concrete(Vertex)

let g = Dag.create ()

let () =
  Dag.add_vertex g "X1";
  Dag.add_vertex g "X2";
  Dag.add_vertex g "X3";
  Dag.add_vertex g "R1";
  Dag.add_vertex g "R2";
  Dag.add_vertex g "R3";
  Dag.add_edge g "X2" "X1";
  Dag.add_edge g "X3" "X2";
  Dag.add_edge g "X3" "X1";
  Dag.add_edge g "R1" "X2";
  Dag.add_edge g "R1" "X3";
  Dag.add_edge g "R2" "R1";
  Dag.add_edge g "R2" "X3";
  Dag.add_edge g "R3" "X1";
  Dag.add_edge g "R3" "R2"

(** {2 Definition of `Model`} *)

module type GRAPHICAL_MODEL = sig

  module V : Graph.Sig.VERTEX

  type datum
  type data = datum list
  type graph
  type vertex
  type t
  type state_dict

  val get_state_dict : graph -> state_dict

  val get_random_dgp : state_dict -> graph -> t

  (* val sample : int -> t -> data list *)

end

module type DAG_MAKE = functor
  (Datum : DATUM) (Dag : Graph.Sig.I) -> GRAPHICAL_MODEL
  with type datum = Datum.t
  and type graph = Dag.t

module DagMake : DAG_MAKE = functor
  (Datum : DATUM) (Dag : Graph.Sig.I) -> struct

  module V = Dag.V
  module Vmap = Map.Make(V)

  type datum = Datum.t
  type data = datum list
  type graph = Dag.t
  type vertex = V.t

  module DatumList = struct
    type t = data
    let compare a b = List.compare Datum.compare a b
  end

  module Dist = Cpmf.Make(DatumList)(Datum)
  type t = Dist.dist Vmap.t

  type state_dict = data Vmap.t
  (**
    Object mapping from [vertex] to [datum list].
    This object specifies all possible values of each vertex.
    Example: "X1" -> [1;2;3], "X2" -> ["a";"b";"c"]
  *)


  let get_state_dict (g : graph) : state_dict =
    let mathcal = [IntCell 1; IntCell 2]
    (* and xcal = [IntCell 1; IntCell 2] *)
    in
    Dag.fold_vertex (fun v acc -> Vmap.add v mathcal acc) g Vmap.empty
    (* Vmap.empty
    |> Vmap.add (V.label  "X1") xcal |> Vmap.add "X2" xcal
    |> Vmap.add "X3" xcal |> Vmap.add "R1" rcal
    |> Vmap.add "R2" rcal |> Vmap.add "R3" rcal *)

  let to_datum (x : int) : datum = IntCell x

  let cartesian_prod (la : 'a list list) (lb : 'a list) =
    (** Must be non-empty *)
    List.map (
      fun a -> List.map (fun b -> b :: a) lb
    ) la |> List.flatten

  let get_random_dgp (d : state_dict) (g : graph) : t =
    let parent_states (ls : vertex list) : data list =
      (** Return the map from [vertex] to all possible values of its parents.
      Example, let d contain "X1" -> [1;2;3], "X2" -> ["a";"b";"c"], "X3" -> [4;5],
      and parents of "X1" is ["X2"; "X3"], then this function returns a mapping
      with binding "X1" -> [["a";4]; ["a";5]; ["b";4]; ["b";5]; ["c";4]; ["c";5]]
      *)
      let s = List.map (fun pa -> Vmap.find pa d) ls in
      match s with
      | [] -> []
      | hd :: [] -> s
      | hd :: tl -> List.fold_left (fun acc l -> cartesian_prod acc l) [hd] tl
    and parent_dict : vertex list Vmap.t =
      Vmap.mapi (fun k _ -> Dag.succ g k) d
    in
    let parent_state_dict : data list Vmap.t =
      Vmap.map (fun ls -> parent_states ls) parent_dict
    in
    Vmap.merge (fun k pa v -> match pa, v with
      | Some [], Some v -> Some (Dist.Single v)
      (* | Some pa, Some v -> Some (Dist.Pear (List.combine pa v)) *)
      | _, _ -> None
    ) parent_state_dict d
    |> Vmap.map (fun states -> Dist.get_random_dist states)

    (* let sample (n : int) (dgp : t) : data list = *)


end

(* module type MDAG_MAKE = functor
  (XData : MISSINGDATA) (Indi : INDICATOR) (Mdag : module type of Mdag)
  -> ABSTRACT_MODEL

module Make : MAKE = functor
  (XData : MISSINGDATA) (Indi : INDICATOR) (Mdag : module type of Mdag)
  -> struct

  type r = Indi.t
  type x = XData.t
  type graph = Mdag.t
  
  module Param = Map.Make(String)
  (** [string] to [prob] is the parameterization *)
  type t = Cpmf.t Param.t

  let parameterization xs rs g =
  
  module Data = Data
  type data = Data.t
end *)

(** {2 Definition of `Model`} *)

(* 

(**
  [MAKEDF] is a functor that turn a module of X(1) variables and a module of R variables
  to the module of DAG model over {X(1), R}, with the PM factorization.
*)
module type MAKEDF = functor (Xx : COMPARABLE) (Rr : COMPARABLE) -> MODEL with
  type d = Com.t and
  type ngram = (Com.t list) * Com.t
  
end

module MakeDF : MAKEDF = functor (Com : COMPARABLE) -> struct
end
 *)
