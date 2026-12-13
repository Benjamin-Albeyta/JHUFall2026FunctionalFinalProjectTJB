(** {2 Example of data} *)

type datum = Processing.Cell.datum =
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
  type dataopt = (datum option) list
  type dataopt_map = dataopt Vmap.t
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

  val dataoptmap_to_datamap : dataopt_map -> datamap
  val make_missing : (vertex * vertex) list -> datamap -> dataopt_map

  val assign_state_dict : vertex -> data -> datamap -> datamap
  val get_state_dict : datamap -> datamap
  val get_random_dgp : datamap -> G.t -> t
  val fit_complete_case : datamap -> G.t -> t

  val sample_a_var : int -> G.t -> t -> vertex -> datamap -> datamap
  val sample : int -> G.t -> t -> datamap
  val impute : dataopt_map -> G.t -> t -> datamap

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
  type dataopt = (datum option) list
  type dataopt_map = dataopt Vmap.t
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

  (** {3 Helper functions} *)

  let datumopt_to_datum (x : datum option) : datum =
    match x with
    | Some x -> x
    | None -> StringCell "NA"

  let dataoptmap_to_datamap (df : dataopt_map) : datamap =
    Vmap.map (fun ls -> List.map datumopt_to_datum ls) df

  let get_vertices (g : G.t) = Topo.fold (fun v acc -> v :: acc) g []
  (* Given a DAG [g], return the vertex list of [g]. The list is ordered topologically. *)

  let cartesian_prod (lb : 'a list) (lla : 'a list list)  =
    (** Given a list [a1;...;ai] and a list of lists [[b1;...;bj]; [c1;...;ck]; ...],
    return the list of their Cartesian products [lb x lla], i.e.,
    [[a1;b1;...;bj]; [a2;b1;...;bj]; ...; [ai;b1;...;bj];
     [a1;c1;...;ck]; [a2;c1;...;ck]; ...; [ai;c1;...;ck]; ...].
    The lists must be non-empty.
    *)
    List.map (fun la -> List.map (fun b -> b :: la) lb) lla |> List.flatten

  let cols_to_rows (column_list : 'a list list) : 'a list list =
    (**
      A data table [tb] can be viewed in two ways
      1. A list of [column], where each [column] is itself a list of value, ['a list].
      2. A list of [row], where each [row] is itself a list of value, ['a list].
      Given a data table in the first form, e.g., [column_list],
      [cols_to_rows column_list] returns the same data table in the second form.
      The order is preserved.
      Example: if [tb] is [[1;2;3]; [4;5;6]] then
        [cols_to_rows tb] is [[1;4]; [2;5]; [3;6]].
    *)
    match List.rev column_list with
    | [] -> []
    | hd :: [] -> List.map (fun a -> [a]) hd
    | hd :: tl ->
      List.fold_left (fun acc_rows next_col ->
        List.map2 (fun a b -> a :: b) next_col acc_rows
      ) (List.map (fun a -> [a]) hd) tl

  let to_list_find (v_ls : vertex list) (df : 'a list Vmap.t) : 'a list list =
    (** Given a map [df] from keys to columns of values, a list of keys [v_ls],
    [to_list_find [v1;v4;v3] df] first finds the columns of values bound to those keys,
    e.g., [col1;col4;col3]. Then, with the assumption that these columns have equal
    length, turn the list of columns to the list of rows.
    *)
    List.fold_right
      (fun v acc -> try (Vmap.find v df) :: acc with Not_found -> acc) v_ls []
    |> cols_to_rows

  let binary_filter (mask : bool list) (ls : 'a list) : 'a list =
    (** Given a list [ls] and a boolean list [mask] of equal length, return a new
    list by picking elements of [ls] associated with [true] value in [mask] *)
    if (List.length ls) != (List.length mask) then []   (* error *)
    else
      List.combine ls mask
      |> List.filter (fun (_, boo) -> boo) |> List.map (fun (a, boo) -> a)

  let substitute (mask : bool list) (ls : 'a list) (sub : 'a list) : 'a list =
    (** Filtering elements of [ls] corresponding to [mask] being true,
    then replace these elements with elements of [sub] *)
    if (List.length ls) != (List.length mask) then []   (* error *)
    else
      let module SecretIntMap = Map.Make(Int) in
      let ids = List.mapi (fun id _ -> id) ls in
      let ls_map = SecretIntMap.of_list (List.combine ids ls)
      and mask_map = SecretIntMap.of_list (List.combine ids mask) in
      let replaced_ids = mask_map |> SecretIntMap.filter (fun id boo -> boo)
        |> SecretIntMap.to_list |> List.map (fun (id, _) -> id) in
      let sub_map = SecretIntMap.of_list (List.combine replaced_ids sub) in
      SecretIntMap.union (fun id l s -> Some s) ls_map sub_map
      |> SecretIntMap.to_list |> List.map (fun (_, a) -> a)
  
  let unwrap_opt_2darray (error : 'a) (lls : ('a option) list list) : 'a list list =
    lls |> List.map (fun r -> r |> List.map (fun a_opt ->
      match a_opt with Some a -> a | None -> error
    ))
  
  let make_missing (pair_XR : (vertex * vertex) list) (din : datamap) : dataopt_map =
    (** Given *)
    let make_missing ((x, r) : vertex * vertex) : dataopt =
      List.combine (Vmap.find x din) (Vmap.find r din)
      |> List.map (fun (x', r') -> match r' with BoolCell false -> None | _ -> Some x')
    in
    List.fold_left (fun acc (x, r) -> Vmap.add x (make_missing (x, r)) acc)
    Vmap.empty pair_XR

  (** {3 Creating Data Generating Process (DGP) and Fitting Data} *)

  let assign_state_dict v states dict =
     Vmap.add v states dict

  let get_binary_state_dict (g : G.t) : datamap =
    let mathcal = [IntCell 0; IntCell 1] in
    G.fold_vertex (fun v acc -> Vmap.add v mathcal acc) g Vmap.empty

  let get_state_dict (df : datamap) : datamap =
    df |> Vmap.map (fun values -> List.sort_uniq Datum.compare values)

  let get_zero_dgp (g : G.t) : t =
    let vertices = get_vertices g in
    let has_parents =
      List.fold_right (fun v acc -> (List.is_empty @@ G.succ g v) :: acc) vertices []
    in
    List.combine vertices has_parents
    |> List.map (fun (v, pa) -> (v, if pa then CondProb CP.zero else Prob P.zero))
    |> Vmap.of_list
  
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
      match List.rev s with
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

  let fit_complete_case (df : datamap) (g : G.t) : t =
    (* df is a map from vertex to column *)
    let vertices = get_vertices g in
    let fit_v (v : vertex) : dist =
      let pa = G.succ g v in
      if List.is_empty pa then
        let df_v = Vmap.find v df in
        Prob (P.fit df_v)
      else
        let df_v = Vmap.find v df
        and df_pa = to_list_find pa df in
        CondProb (CP.fit (List.combine df_pa df_v))
    in
    List.fold_left (fun acc v -> Vmap.add v (fit_v v) acc) Vmap.empty vertices

  (** {3 Creating Data Generating Process (DGP) and Fitting Data} *)
  
  let sample_a_var
    (n : int) (g : G.t) (dgp : t) (v : vertex) (datamap_in : datamap) : datamap =
    (**
      Let [n] be a number of values to sample, [dgp] is the distribution map
      associated to the DAG [g], [v] is a vertex subjected to sampling, and
      [datamap_in] is the "data table obtained so far", usually by sampling over
      other vertices before [v] in the graph.

      [sample_a_var n g dgp v datamap_in] returns a new [datamap],
      which is exactly like [datamap_in] but with one additional bindings [(v, new_col)].
      [new_col] is a list of [datum] (value) that [v] can take, obtained by sampling
      from the probability/conditional probability associated to [v] as given in [dgp].

      Mathematically, let $p(V | PA)$ be the probability/conditional probability
      associated to [v] in the DAG [g], where $PA$ denotes the parents of [v] in [g],
      this function sample [n] values
      \[
        v_i ~ p(V | PA = pa_i),    i = 1, ..., n
      \]
      The [pa_i] is the ith-value for [PA] taken from [datamap_in].
    *)
    let f = Vmap.find v dgp in
    let new_col =
      match f with
      | Prob f' -> P.sample n f'
      | CondProb f' ->
        let pa = G.succ g v in
        let ls_of_data_rows = to_list_find pa datamap_in in
        List.map (fun row -> CP.sample row 1 f' |> List.hd) ls_of_data_rows
    in
    Vmap.add v new_col datamap_in

  let sample (n : int) (g : G.t) (dgp : t) : datamap =
    (** sample involves folding according to the topological order of the graph *)
    get_vertices g
    |> List.fold_left (fun acc v -> sample_a_var n g dgp v acc) Vmap.empty

  let impute (din : dataopt_map) (g : G.t) (dgp : t) : datamap =
    (**
      [impute din g dgp] creates a new datamap retaining all non-missing values in [din],
      and substituting all missing values with values.
      Basically sampling with conditioning. Pseudo-code
      ```
        for ([V] in [vertex_order]) {
          let [f] = the Prob/CondProb p(V | PA) of [V] given its parents [PA]
          let [r_list] = the rows of [din] inwhich the values of [V] are missing
          for ([r] in [r_list]) {
            let [pa] be the value of [PA] in [r]
            sample 1 value [y] from [f] with [PA] is set at [pa]
            replace the missing value of [V] in [r] with [y]
          }
        }
        return the datamap [din] without missing values
      ```
    *)
    let impute_V (v : vertex) (df : dataopt_map) : dataopt_map =
      begin
        let col_v = Vmap.find v df in
        let mfilter (cell : datum option) =
          match cell with Some _ -> false | None -> true in
        let mmask = List.map mfilter col_v in
          (** a binary column where 1 means V is missing and 0 means V has value *)
        let f = Vmap.find v dgp in
        let imputed_values =
          begin
            match f with
            | Prob f' ->
              P.sample (List.length @@ List.filter (fun boo -> boo) mmask) f'
            (* V does not have a parent -> Sample [n] sample fron p(V),
            where [n] is the number of cell in column of V with missing values *)
            | CondProb f' ->
              let pa_ls = G.succ g v in
              let r_list =
                to_list_find pa_ls df |> binary_filter mmask
                |> unwrap_opt_2darray (StringCell "Unwrap error with impute_V")
              in
              List.map (fun r -> CP.sample r 1 f' |> List.hd) r_list
          end
          |> List.map (fun r -> Some r)   (* Return to option *)
        in
        let new_col = substitute mmask col_v imputed_values in
        Vmap.add v new_col df
      end
    in
    let to_impute_vertices =
      get_vertices g
      |> List.filter (fun v -> Vmap.mem v din)    (* variable must be in [din] *)
      |> List.filter (fun v -> Vmap.find v din |> List.exists (fun a -> a == None))
      (* variable must have missing value *)
    in
    List.fold_left (fun acc v -> impute_V v acc) din to_impute_vertices
    |> Vmap.map (fun dopt -> dopt |> List.map (fun d ->
      match d with Some d -> d | None -> (StringCell "Unwrap error with impute")
    ))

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
