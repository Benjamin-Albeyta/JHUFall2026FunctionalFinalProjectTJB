open Data
open Processing
open Mgraph

exception Invalid_input

module Data = Make_Data(Datum)
module P = Pmf.Make(Datum)
module CP = Cpmf.Make(Data)(Datum)
module Joint = Pmf.Make(Data)

type dist = Prob of P.t | CondProb of CP.t

module type STAT_MODEL = sig
  type t

  val to_list_find : vertex list -> 'a Table.t -> 'a Table.t
  val make_missing : (vertex * vertex) list -> datum Table.t -> datumopt Table.t
  val assign_statemap : vertex -> data -> data Vmap.t -> data Vmap.t
  val data_to_statemap : datum Table.t -> data Vmap.t
  val statemap_to_jointstate : vertex list -> data Vmap.t -> data list

  (* val get_random_params : datamap -> t *)
  val fit_complete_case : datum Table.t -> t

  val get_joint : t -> Joint.t
  (* val marginalize : vertex -> Joint.t -> P.t
  val condition : vertex -> vertex list -> Joint.t -> CP.t *)
end

(* module type MAKE_STATMODEL =
  functor (Da : DATUM) (Ve : Graph.Sig.VERTEX) -> STAT_MODEL *)

module StatModel : STAT_MODEL = struct

  type t = Joint.t

  (* --------------------- Helper functions --------------------- *)

  let to_list_find (v_ls : vertex list) (df : 'a Table.t) : 'a Table.t =
    Table.slice_col df v_ls |> Table.transpose
    (* List.fold_right
      (fun v acc -> try (Vmap.find v df) :: acc with Not_found -> acc) v_ls []
    |> Iarray.of_list
    |> cols_to_rows *)

  (* --------------------- Main functions --------------------- *)

  let make_missing
    (pair_XR : (vertex * vertex) list) (df_in : datum Table.t) : datumopt Table.t =
    let make_miss_aux (xvec : datum iarray) (rvec : bool iarray) : datumopt iarray =
      Iarray.map2 (fun x r -> if r == true then Some x else None) xvec rvec
    in
    let xs = List.map (fun (x, r) -> x) pair_XR
    and rs = List.map (fun (x, r) -> r) pair_XR in
    let data_xs = Table.slice_col df_in xs
    and data_rs = Table.slice_col df_in rs
      |> Table.map (fun ell -> match ell with BoolCell false -> false | _ -> true)
    in
    let values = Iarray.map2 (fun xvec rvec -> make_miss_aux xvec rvec)
      data_xs.values data_rs.values
    (* let length = Iarray.length (Iarray.get values 0) in
    let kinds = Iarray.length (Iarray.get values 0) in *)
    in
      { data_xs with values = values }
    (* let df_only_xs =  in
    let make_missing ((x, r) : vertex * vertex) : dataopt =
      Iarray.combine (Vmap.find x din) (Vmap.find r din)
      |> Iarray.map (fun (x', r') -> match r' with BoolCell false -> None | _ -> Some x')
    in
    List.fold_left (fun acc (x, r) -> Vmap.add x (make_missing (x, r)) acc)
    Vmap.empty pair_XR *)

  let assign_statemap (v : vertex) (states : data) (dict : data Vmap.t) : data Vmap.t =
     Vmap.add v states dict

  let data_to_statemap (df : datum Table.t) : data Vmap.t =
    let unique_vals = Table.map_col (fun vec -> iarray_unique Datum.compare vec) df
    in
    Iarray.fold_left (fun vmap v -> Vmap.add v (Table.get_col unique_vals v) vmap)
    Vmap.empty df.col_ids
    (* df |> Vmap.map (fun values -> 
            Iarray.of_list (List.sort_uniq Datum.compare (Iarray.to_list values))) *)

  let statemap_to_jointstate (ls : vertex list) (statemap : datamap) : data list =
    if not @@ List.for_all (fun v -> Vmap.mem v statemap) ls then
      raise Invalid_input (* All elements of [ls] must be in [statemap] *)
    else
      match List.rev ls with
      | [] -> []
      | hd :: [] -> [Vmap.find hd statemap]
      (* We will recursively create cartesian products.
      Start with V(n-1) x Vn, then V(n-2) x V(v-1) x Vn, until V1 x V2 ... x Vn. *)
      | last_vertex :: others ->
        let last_vertex_states =
          Vmap.find last_vertex statemap
          |> Iarray.map (fun value -> Iarray.of_list [value]) 
        in
        List.fold_left (fun acc v -> Data.cartesian_prod (Vmap.find v statemap) acc)
          last_vertex_states others
        |> Iarray.to_list

  (* let get_random_params (statemap : datamap) : t =
    let vertex_list =
      Vmap.fold (fun v _ acc -> v :: acc) statemap [] |> List.sort V.compare
    in
    statemap |> statemap_to_jointstate vertex_list |> Joint.create_random *)

  let fit_complete_case (df : datum Table.t) : t =
    (Table.sort_col df).values |> Iarray.to_list |> Joint.fit
    (* let data_list =
      df |> Vmap.bindings
      |> List.sort (fun (vi, _) (vj, _) -> V.compare vi vj)
      |> List.map (fun (_, values) -> values)
      |> Iarray.of_list |> cols_to_rows |> Iarray.to_list
    in
    Joint.fit data_list *)

  let get_joint (params : t) : Joint.t = params

  (* let marginalize (v : vertex) (p : Joint.t) : P.t =
    if Joint.equal p Joint.zero then
      P.zero (* p(ABC) = 0 implies p(A) = 0 *)
    else
      (* TODO *)
      P.zero

  let condition (v : vertex) (tail : vertex list) (p : Joint.t) : CP.t =
    if Joint.equal p Joint.zero then
      CP.zero (* p(ABC) = 0 implies p(A | B) = 0. Should be not-defined, but this for now *)
    else
      (* TODO *)
      CP.zero
      *)

end

module type DAG_MODEL = sig

  module G : module type of Make_DAG(Vertex)
  type t
  (* val get_joint : G.t -> t -> Joint.t *)
  val get_random_params : data Vmap.t -> G.graph -> t
  val fit_complete_case : datum Table.t -> G.graph -> t
  val cond_sample : vertex -> G.graph -> t -> datum Table.t -> datum Table.t
  val impute_dag : datumopt Table.t -> G.graph -> t -> datum Table.t
  val sample : int -> G.graph -> t -> datum Table.t
end

(* module type MAKE_DAGMODEL =
  functor (Datum : DATUM) (V : Graph.Sig.VERTEX) -> GRAPHICAL_MODEL *)

module type MAKE_DAG_MODEL =
  functor (Gee : module type of Make_DAG(Vertex)) -> DAG_MODEL

module Make_DAG_Model : MAKE_DAG_MODEL =
  functor (Gee : module type of Make_DAG(Vertex)) -> struct

  module G = Gee

  type t = dist Vmap.t

  (* let get_joint (g : G.t) (params : t) : Joint.t = 
    Joint.zero  *)

  (* let get_zero_dgp (g : G.t) : t =
    let vertices = get_vertices g in
    let has_parents =
      List.fold_right (fun v acc -> (List.is_empty @@ G.succ g v) :: acc) vertices []
    in
    List.combine vertices has_parents
    |> List.map (fun (v, pa) -> (v, if pa then CondProb CP.zero else Prob P.zero))
    |> Vmap.of_list *)

  let get_random_params (statemap : data Vmap.t) (g : G.graph) : t =
    (* [get_parent_states pa_ls] returns the map from [vertex] to all possible values
    of its parents.
    Example, let d contain "X1" -> [1;2;3], "X2" -> ["a";"b";"c"], "X3" -> [4;5],
    and parents of "X1" is ["X2"; "X3"], then this function returns a mapping
    with binding "X1" -> [["a";4]; ["a";5]; ["b";4]; ["b";5]; ["c";4]; ["c";5]] *)
    let get_parent_states (pa_ls : vertex list) : data list =
      StatModel.statemap_to_jointstate pa_ls statemap
    and parent_dict : vertex list Vmap.t =
      Vmap.mapi (fun v _ -> G.G.succ g v) statemap
    in
    let pa_statemap : data list Vmap.t =
      Vmap.map (fun pa_ls -> get_parent_states pa_ls) parent_dict
    in
    Vmap.merge (fun v pa_states v_states ->
      match v_states, pa_states with
      | Some v_states, Some [] -> Some (Prob (P.create_random v_states))
      | Some v_states, Some pa_states -> Some (
          CondProb (CP.create_random pa_states v_states)
        )
      | _, _ -> None
    ) pa_statemap (Vmap.map Iarray.to_list statemap)

  let fit_complete_case (df : datum Table.t) (g : G.graph) : t =
    (* [fit_v v df g] returns a [dist] object by fitting the corresponding
    data in [df]. The returned [dist] is either a distribution p(v) if v has no parent,
    or p(v | pa(v)) where pa(v) is the non-empty set of parents of [v]. *)
    let fit_v (v : vertex) (df : datum Table.t) (g : G.graph) : dist =
      let data_v = Table.get_col df v
      and pa_v = G.parent_of v g
      in
      if List.is_empty pa_v then
        Prob (P.fit (Iarray.to_list data_v))
      else
        let data_pa_v = Table.slice_col df pa_v |> Table.values in
        let training_data = Iarray.map2 (fun a b -> (a, b)) data_pa_v data_v
        in CondProb (CP.fit (Iarray.to_list training_data))
    in
    List.fold_left (fun acc v -> Vmap.add v (fit_v v df g) acc)
    Vmap.empty (G.list_vertices g)

  let cond_sample (v : vertex) (g : G.graph) (params : t) (df : datum Table.t)
    : datum Table.t =
    let new_sample_v : datum list =
      match Vmap.find v params with
      | Prob f -> P.sample 1 f
      | CondProb f ->
        let pa_v = G.parent_of v g in
        if not @@ List.for_all (fun pa -> Iarray.mem pa df.col_ids) pa_v then
          raise Invalid_input
        else
          let data_pa_v = Table.slice_col df pa_v |> Table.values |> Iarray.to_list
          in
          List.map (fun row -> CP.sample row 1 f |> List.hd) data_pa_v
    in
    let new_sample_v : datumopt iarray =
      new_sample_v |> List.map (fun x -> Some x) |> Iarray.of_list
    in
    Table.add_a_col v new_sample_v (Table.map (fun x -> Some x) df)
    |> Table.unwrap_missing

  let impute_dag (df : datumopt Table.t) (g : G.graph) (params : t) : datum Table.t =
    (*
      [impute_dag df params] creates a new datamap retaining all non-missing values in [din],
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
        return the new data table without missing values
      ```
    *)
    let impute_v (v : vertex) (df : datumopt Table.t) (g : G.graph) (params : t)
      : datumopt Table.t =
      let pa_v = G.parent_of v g in
      let df_parents_v = Table.slice_col df pa_v |> Table.unwrap_missing in
      let new_sample_v = (cond_sample v g params df_parents_v |> Table.get_col) v in
        (* note that cond_sample requires [pa_v] exists in df_parents_v,
        which is true when we list vertices according to topological order *)
      let col_v = Table.get_col df v in
      let mask_missing_v = (* bool mask, true when missing, false when not missing *)
        if (Iarray.length col_v) == 0 then    (* df does not contain column for v ==> fully missing *)
          Data.arange (Table.nrows df) |> List.map (fun _ -> true) |> Iarray.of_list
        else
          Table.get_col df v |> Iarray.map (fun x -> not (Cell.is_present x))
      in
      Table.subtitute_a_col v mask_missing_v
        (Iarray.map (fun x -> Some x) new_sample_v) df
    in
    let vertices = G.list_vertices g (* Vertices are listed in topological order, hence parents of a vertex v always come first in the list *)
    in
    List.fold_left (fun acc v -> impute_v v acc g params) Table.empty vertices
    |> Table.unwrap_missing

    let sample (n : int) (g : G.graph) (params : t) : datum Table.t =
      let first_vertex = G.list_vertices g |> List.hd in
      let first_col = Data.arange n |> List.map (fun _ -> None) |> Iarray.of_list in
      let row_ids = Data.arange n |> List.map (fun x -> string_of_int x) |> Iarray.of_list
      in
      let prob = Vmap.find first_vertex params in
      let kind =
        match prob with
        | Prob f -> P.bindings f |> List.hd
                    |> fun (v_datum, _) -> Cell.what_kind v_datum
        | CondProb f -> CP.bindings f |> List.hd |> fun (_, g) -> List.hd g
                    |> fun (v_datum, _) -> Cell.what_kind v_datum
      in
      let init_df : datumopt Table.t=
        { values = Iarray.of_list [first_col] ; col_ids = Iarray.of_list [first_vertex]
        ; row_ids = row_ids ; kinds = Iarray.of_list [kind]}
      in
        impute_dag init_df g params

end

(*

module MakeDagModel : MAKEDAGMODEL = functor
  (Datum : DATUM) (V : Graph.Sig.VERTEX)
  -> struct

  module Datum = Datum
  module V = V
  module G = Graph.Imperative.Digraph.Concrete(V)
  module Vmap = Map.Make(V)
  module Topo = Graph.Topological.Make(G)

  type datum = Datum.t
  type data = datum iarray
  type datamap = data Vmap.t
  type dataopt = (datum option) iarray
  type dataopt_map = dataopt Vmap.t
  type vertex = V.t

  module DatumIarray = struct
    type t = data
    let compare a b = Iarray.compare Datum.compare a b
  end

  module P = Pmf.Make(Datum)
  module CP = Cpmf.Make(DatumIarray)(Datum)

  type dist = Prob of P.t | CondProb of CP.t
  type t = dist Vmap.t

  let empty_datamap = Vmap.empty

  (** {3 Helper functions} *)

  let datumopt_to_datum (x : datum option) : datum =
    match x with
    | Some x -> x
    | None -> StringCell "NA"

  let dataoptmap_to_datamap (df : dataopt_map) : datamap =
    Vmap.map (fun ls -> Iarray.map datumopt_to_datum ls) df

  (* List *)
  let get_vertices (g : G.t) = Topo.fold (fun v acc -> v :: acc) g []
  (* Given a DAG [g], return the vertex list of [g]. The list is ordered topologically. *)

  (* Given a list [a1;...;ai] and a list of lists [[b1;...;bj]; [c1;...;ck]; ...],
    return the list of their Cartesian products [lb x lla], i.e.,
    [[a1;b1;...;bj]; [a2;b1;...;bj]; ...; [ai;b1;...;bj];
     [a1;c1;...;ck]; [a2;c1;...;ck]; ...; [ai;c1;...;ck]; ...].
    The lists must be non-empty. *)
  let cartesian_prod (lb : 'a list) (lla : 'a list list)  =
    
    List.map (fun la -> List.map (fun b -> b :: la) lb) lla |> List.flatten

  (*
    A data table [tb] can be viewed in two ways
    1. A list of [column], where each [column] is itself a list of value, ['a list].
    2. A list of [row], where each [row] is itself a list of value, ['a list].
    Given a data table in the first form, e.g., [column_list],
    [cols_to_rows column_list] returns the same data table in the second form.
    The order is preserved.
    Example: if [tb] is [[1;2;3]; [4;5;6]] then
      [cols_to_rows tb] is [[1;4]; [2;5]; [3;6]].
  *)
  let cols_to_rows (column_iarr : 'a iarray iarray) : 'a iarray iarray =
    let nrows =
      if Iarray.length column_iarr = 0 then 0
      else Iarray.length (Iarray.get column_iarr 0)
    in
    Iarray.init nrows 
      (fun i -> Iarray.map 
        (fun col -> Iarray.get col i) column_iarr)

  let to_list_find (v_ls : vertex list) (df : 'a iarray Vmap.t) : 'a iarray iarray =
    (** Given a map [df] from keys to columns of values, a list of keys [v_ls],
    [to_list_find [v1;v4;v3] df] first finds the columns of values bound to those keys,
    e.g., [col1;col4;col3]. Then, with the assumption that these columns have equal
    length, turn the list of columns to the list of rows.
    *)
    List.fold_right
      (fun v acc -> try (Vmap.find v df) :: acc with Not_found -> acc) v_ls []
    |> Iarray.of_list
    |> cols_to_rows

  let binary_filter (mask : bool iarray) (iarr : 'a iarray) : 'a iarray =
    (** Given a list [ls] and a boolean list [mask] of equal length, return a new
    list by picking elements of [ls] associated with [true] value in [mask] *)
    if Iarray.length iarr <> Iarray.length mask then Iarray.of_list []   (* error *)
    else
      Iarray.combine iarr mask
      |> Iarray.to_list
      |> List.filter (fun (_, boo) -> boo) |> List.map (fun (a, boo) -> a)
      |> Iarray.of_list

  let substitute (mask : bool iarray) (iarr : 'a iarray) (sub : 'a iarray) : 'a iarray =
    (** Filtering elements of [ls] corresponding to [mask] being true,
    then replace these elements with elements of [sub] *)
    if (Iarray.length iarr) <> (Iarray.length mask) then Iarray.of_list []   (* error *)
    else
      let module SecretIntMap = Map.Make(Int) in
      let ls_map = SecretIntMap.of_seq (Iarray.to_seqi iarr) 
      and mask_map = SecretIntMap.of_seq (Iarray.to_seqi mask) in
      let replaced_ids = mask_map |> SecretIntMap.filter (fun id boo -> boo)
        |> SecretIntMap.to_seq |> Seq.map fst |> Iarray.of_seq in
      let sub_map = SecretIntMap.of_seq (Iarray.to_seq(Iarray.combine replaced_ids sub)) in
      SecretIntMap.union (fun _ _ s -> Some s) ls_map sub_map
      |> SecretIntMap.to_seq |> Seq.map snd |> Iarray.of_seq
  
  let unwrap_opt_2darray (error : 'a) (lls : ('a option) iarray iarray) : 'a iarray iarray =
    lls 
    |> Iarray.map 
        (fun r -> r 
                  |> Iarray.map (fun a_opt ->
                                  match a_opt with 
                                  | Some a -> a 
                                  | None -> error
                                )
        )
  
  let make_missing (pair_XR : (vertex * vertex) list) (din : datamap) : dataopt_map =
    (** Given *)
    let make_missing ((x, r) : vertex * vertex) : dataopt =
      Iarray.combine (Vmap.find x din) (Vmap.find r din)
      |> Iarray.map (fun (x', r') -> match r' with BoolCell false -> None | _ -> Some x')
    in
    List.fold_left (fun acc (x, r) -> Vmap.add x (make_missing (x, r)) acc)
    Vmap.empty pair_XR

  (** {3 Creating Data Generating Process (DGP) and Fitting Data} *)

  let assign_statemap v states dict =
     Vmap.add v states dict

  let get_binary_statemap (g : G.t) : datamap =
    let mathcal = Iarray.of_list [IntCell 0; IntCell 1] in
    G.fold_vertex (fun v acc -> Vmap.add v mathcal acc) g Vmap.empty

  let get_statemap (df : datamap) : datamap =
    df |> Vmap.map (fun values -> 
        Iarray.of_list (List.sort_uniq Datum.compare (Iarray.to_list values)))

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
      let s = List.map (fun pa -> Iarray.to_list (Vmap.find pa sdict)) pa_ls in
      begin
        match List.rev s with
        | [] -> []
        | hd :: [] -> List.map (fun value -> [value]) hd
        | hd :: tl ->
          List.fold_left (fun acc l -> cartesian_prod l acc)
            (List.map (fun value -> [value]) hd) tl
      end
      |> List.map Iarray.of_list
      
    in
    let pa_statemap : data list Vmap.t =
      Vmap.map (fun pa_ls -> get_parent_states pa_ls) parent_dict
    in
    Vmap.merge (fun v pa_states v_states ->
      match v_states, pa_states with
      | Some v_states, Some [] -> Some (Prob (P.create_random v_states))
      | Some v_states, Some pa_states -> Some (
          CondProb (CP.create_random pa_states v_states)
        )
      | _, _ -> None
    ) pa_statemap (Vmap.map Iarray.to_list sdict)

  let fit_complete_case (df : datamap) (g : G.t) : t =
    (* df is a map from vertex to column *)
    let vertices = get_vertices g in
    let fit_v (v : vertex) : dist =
      let pa = G.succ g v in
      if List.is_empty pa then
        let df_v = Vmap.find v df in
        Prob (P.fit (Iarray.to_list df_v))
      else
        let df_v = Vmap.find v df
        and df_pa = to_list_find pa df in
        CondProb (CP.fit (List.combine (Iarray.to_list df_pa) (Iarray.to_list df_v)))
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
        List.map (fun row -> CP.sample row 1 f' |> List.hd) (Iarray.to_list ls_of_data_rows)   
    in
    Vmap.add v (Iarray.of_list new_col) datamap_in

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
        let mmask = Iarray.map mfilter col_v in
          (** a binary column where 1 means V is missing and 0 means V has value *)
        let f = Vmap.find v dgp in
        let imputed_values =
          begin
            match f with
            | Prob f' ->
              Iarray.of_list(
                P.sample 
                  (Iarray.fold_left 
                    (fun acc missing -> if missing then acc + 1 else acc) 0 mmask) f'
              )
                  (* V does not have a parent -> Sample [n] sample fron p(V),
            where [n] is the number of cell in column of V with missing values *)
            | CondProb f' ->
              let pa_ls = G.succ g v in
              let r_iarr =
                to_list_find pa_ls df |> binary_filter mmask
                |> unwrap_opt_2darray (StringCell "Unwrap error with impute_V")
              in
             Iarray.map (fun r -> CP.sample r 1 f' |> List.hd) r_iarr
          end
          |> Iarray.map (fun r -> Some r)   (* Return to option *)
        in
        let new_col = substitute mmask col_v imputed_values in
        Vmap.add v new_col df
      end
    in
    let to_impute_vertices =
      get_vertices g
      |> List.filter (fun v -> Vmap.mem v din)    (* variable must be in [din] *)
      |> List.filter (fun v -> Iarray.to_list (Vmap.find v din) |> List.exists (fun a -> a == None))
      (* variable must have missing value *)
    in
    List.fold_left (fun acc v -> impute_V v acc) din to_impute_vertices
    |> Vmap.map 
      (fun dopt -> dopt |> Iarray.map (fun d ->
        match d with 
        | Some d -> d 
        | None -> (StringCell "Unwrap error with impute")
      ))

end

module G = Graph.Imperative.Digraph.Concrete(Vertex)
module M = MakeDagModel(Datum)(G.V)
*)
