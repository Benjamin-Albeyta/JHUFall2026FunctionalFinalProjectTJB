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

module Datum : DATUM = struct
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

(*
module Vertex = struct
  type t = string
  let compare = String.compare
  let hash = Hashtbl.hash
  let equal = String.equal
end *)

module Vertex = struct
  type t = string
  type label = string

  let create (value : label) : t =
    value

  let label (vertex : t) : label =
    vertex

  let compare = String.compare
  let hash = Hashtbl.hash
  let equal = String.equal
end

(** {2 Definition of `Model`} *)

module type GRAPHICAL_MODEL = sig

  module Datum : DATUM
  module V : Graph.Sig.VERTEX
  module G : module type of Graph.Imperative.Digraph.Concrete(V)
  module Vmap : module type of Map.Make(V)
  module Topo : module type of Graph.Topological.Make(G)

  type datum = Datum.t
  type data = datum list
  type datamap = data Vmap.t
  (* type graph = G.t *)
  type vertex = V.t

  val csvs_to_graph :
    (string -> vertex) ->
    string ->
    string ->
    (G.t, string) result
            
  module DatumList : sig
    type t = data
    val compare : t -> t -> int
  end

  module P : module type of Pmf.Make(Datum)
  module CP : module type of Cpmf.Make(DatumList)(Datum)

  type dist = Prob of P.t | CondProb of CP.t
  type t = dist Vmap.t

  val empty_datamap : datamap
  val assign_state_dict : vertex -> data -> datamap -> datamap
  val get_state_dict : G.t -> datamap

  val get_random_dgp : datamap -> G.t -> t

  val sample_a_var : int -> G.t -> t -> vertex -> datamap -> datamap
  val sample : int -> G.t -> t -> datamap

end

module type MAKEDAGMODEL = functor
  (Datum : DATUM) (V : Graph.Sig.VERTEX)
  -> GRAPHICAL_MODEL
  with module Datum = Datum and module V = V

module MakeDagModel : MAKEDAGMODEL = functor
  (Datum : DATUM) (V : Graph.Sig.VERTEX)
  -> struct

  module Datum = Datum
  module V = V
  module G = Graph.Imperative.Digraph.Concrete(V)
  module Vmap = Map.Make(V)
  module Topo = Graph.Topological.Make(G)

  type datum = Datum.t
  type data = datum list
  type datamap = data Vmap.t
  type vertex = V.t

  (*New Addition*)
  
  let csvs_to_graph vertex_of_string vertex_path edge_path =

    (* Read the first column of the vertex CSV. *)
    let read_vertices path =
      match Processing.Csv.read_columns path with
      | Error msg -> Error msg
      | Ok (_, vertices :: _) ->
          Ok (
            List.filter_map (fun v ->
              if Processing.Cell.is_missing v then
                None
              else
                Some (vertex_of_string v)
            ) vertices
          )
      | Ok _ -> Error "Vertex CSV must contain at least one column"
    in

    (* Read the first two columns of the edge CSV. *)
    let read_edges path =
      match Processing.Csv.read_columns path with
      | Error msg -> Error msg
      | Ok (_, src :: dst :: _) ->
          if List.length src <> List.length dst then
            Error "Edge CSV columns have different lengths"
          else
            Ok (
              List.filter_map (fun (a, b) ->
                if Processing.Cell.is_missing a ||
                   Processing.Cell.is_missing b then
                  None
                else
                  Some (vertex_of_string a, vertex_of_string b)
              ) (List.combine src dst)
            )
      | Ok _ -> Error "Edge CSV must contain at least two columns"
    in

    (* Read both files and construct the graph. *)
    match read_vertices vertex_path with
    | Error msg -> Error msg
    | Ok vertices ->
        match read_edges edge_path with
        | Error msg -> Error msg
        | Ok edges ->
            let g = G.create () in

            (* Add all explicitly listed vertices. *)
            List.iter (G.add_vertex g) vertices;

            (* Add the directed edges. *)
            List.iter (fun (src, dst) ->

              (* Ensure both endpoints exist. *)
              if not (G.mem_vertex g src) then
                G.add_vertex g src;

              if not (G.mem_vertex g dst) then
                G.add_vertex g dst;

              G.add_edge g src dst
            ) edges;

            Ok g


  module DatumList = struct
    type t = data
    let compare a b = List.compare Datum.compare a b
  end

  module P = Pmf.Make(Datum)
  module CP = Cpmf.Make(DatumList)(Datum)

  type dist = Prob of P.t | CondProb of CP.t
  type t = dist Vmap.t

  let empty_datamap = Vmap.empty

  let assign_state_dict v states dict =
     Vmap.add v states dict

  let get_state_dict (g : G.t) : datamap =
    let mathcal = [IntCell 0; IntCell 1] in
    G.fold_vertex (fun v acc -> Vmap.add v mathcal acc) g Vmap.empty

  let cartesian_prod (lb : 'a list) (lla : 'a list list)  =
    (** Must be non-empty *)
    (** return list of 'B x A'*)
    List.map (
      fun la -> List.map (fun b -> b :: la) lb
    ) lla |> List.flatten

  let get_random_dgp (sdict : datamap) (g : G.t) : t =
    let parent_dict : vertex list Vmap.t =
      Vmap.mapi (fun v _ -> G.succ g v) sdict
    and get_parent_states (pa_ls : vertex list) : data list =
      (** Return the map from [vertex] to all possible values of its parents.
      Example, let d contain "X1" -> [1;2;3], "X2" -> ["a";"b";"c"], "X3" -> [4;5],
      and parents of "X1" is ["X2"; "X3"], then this function returns a mapping
      with binding "X1" -> [["a";4]; ["a";5]; ["b";4]; ["b";5]; ["c";4]; ["c";5]]
      *)
      let s = List.map (fun pa -> Vmap.find pa sdict) pa_ls in
      match s with
      | [] -> []
      | hd :: [] -> (List.map (fun value -> [value]) hd)
      | hd :: tl ->
        List.fold_left (fun acc l -> cartesian_prod l acc)
          (List.map (fun value -> [value]) hd) tl
    in
    let pa_state_dict : data list Vmap.t =
      Vmap.map (fun pa_ls -> get_parent_states pa_ls) parent_dict
    in
    Vmap.merge (fun v pa_states v_states ->
      match v_states, pa_states with
      | Some v_states, Some [] -> Some (Prob (P.create_random v_states))
      | Some v_states, Some pa_states -> Some (
          CondProb (CP.create_random pa_states v_states)
        )
      | _, _ -> None
    ) pa_state_dict sdict

  let cols_to_rows (column_list : 'a list list) : 'a list list=
    match column_list with
    | [] -> []
    | hd :: [] -> List.map (fun a -> [a]) hd
    | hd :: tl ->
      List.fold_left (fun acc_rows next_col ->
        List.map2 (fun a b -> a :: b) next_col acc_rows
      ) (List.map (fun a -> [a]) hd) tl

  let sample_a_var (n : int) (g : G.t) (dgp : t) (v : vertex) (datamap_in : datamap) : datamap =
    let f = Vmap.find v dgp in
    let new_col =
      match f with
      | Prob f' -> P.sample n f'
      | CondProb f' ->
        let pa_ls = G.succ g v in
        let ls_of_data_columns = List.fold_left (
          fun acc pa ->
            try (Vmap.find pa datamap_in) :: acc with Not_found -> acc
          ) [] pa_ls
        in
        let ls_of_data_rows = cols_to_rows ls_of_data_columns in
          (* cols_to_rows ls_of_data_columns *)
        List.map (fun row -> CP.sample row 1 f' |> List.hd) ls_of_data_rows
    in
    Vmap.add v new_col datamap_in

  let sample (n : int) (g : G.t) (dgp : t) : datamap =
    (** sample involves folding according to the topological order of the graph *)
    Topo.fold (fun v acc -> v :: acc) g []
    |> List.fold_left (fun acc v -> sample_a_var n g dgp v acc) Vmap.empty

end

module G = Graph.Imperative.Digraph.Concrete(Vertex)
module M = MakeDagModel(Datum)(G.V)

(*
let g =
  match M.csvs_to_graph
    (fun s -> s)
    "path/to/vertices.csv" (*Completely random locations for hypothetical where file paths should be*)
    "path/to/edges.csv"
  with
  | Ok graph -> graph
  | Error message ->
      failwith ("Failed to load graph: " ^ message) 

let sdict = M.get_state_dict g

let dgp = M.get_random_dgp sdict g

let output_data = M.sample 10 g dgp *)

(*module M = MakeDagModel(Datum)(G.V)
let g = M.G.create ()

let () =
  M.G.add_vertex g "X1";
  M.G.add_vertex g "X2";
  M.G.add_vertex g "X3";
  M.G.add_vertex g "R1";
  M.G.add_vertex g "R2";
  M.G.add_vertex g "R3";
  M.G.add_edge g "X2" "X1";
  M.G.add_edge g "X3" "X2";
  M.G.add_edge g "X3" "X1";
  M.G.add_edge g "R1" "X2";
  M.G.add_edge g "R1" "X3";
  M.G.add_edge g "R2" "R1";
  M.G.add_edge g "R2" "X3";
  M.G.add_edge g "R3" "X1";
  M.G.add_edge g "R3" "R2"

let sdict = M.get_state_dict g

let dgp = M.get_random_dgp sdict g

let output_data = M.sample 10 g dgp *)

(**
  1. dune utop
  2. paste everything above into utop, enter
  3. type this into utop
  M.Vmap.bindings output_data
*)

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
