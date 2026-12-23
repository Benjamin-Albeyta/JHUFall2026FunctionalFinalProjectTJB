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

module StatModel : STAT_MODEL = struct

  type t = Joint.t

  let make_missing
    (pair_XR : (vertex * vertex) list) (df_in : datum Table.t) : datumopt Table.t =
    let make_miss_aux (xvec : datum iarray) (rvec : bool iarray) : datumopt iarray =
      Iarray.map2 (fun x r -> if r == true then Some x else None) xvec rvec
    in
    let xs = List.map (fun (x, r) -> x) pair_XR
    and rs = List.map (fun (x, r) -> r) pair_XR
    in
    let others = Iarray.fold_left
      (fun acc x -> if not @@ List.mem x (List.append xs rs) then x :: acc else acc)
      [] df_in.col_ids
    in
    let data_xs = Table.slice_col df_in xs
    and data_rs = Table.slice_col df_in rs
      |> Table.map (fun ell -> match ell with BoolCell false -> false | _ -> true)
    and data_others =
      Table.slice_col df_in others |> Table.map (fun x -> Some x) in
    let xs_values = Iarray.map2 (fun xvec rvec -> make_miss_aux xvec rvec)
      data_xs.values data_rs.values
    in
    let data_xs = { data_xs with values = xs_values }
    in
    List.fold_left (fun acc v -> Table.add_a_col v (Table.get_col data_others v) acc)
    data_xs others

  let assign_statemap (v : vertex) (states : data) (dict : data Vmap.t) : data Vmap.t =
     Vmap.add v states dict

  let data_to_statemap (df : datum Table.t) : data Vmap.t =
    let unique_vals = Table.map_col (fun vec -> iarray_unique Datum.compare vec) df
    in
    Iarray.fold_left (fun vmap v -> Vmap.add v (Table.get_col unique_vals v) vmap)
    Vmap.empty df.col_ids

  let statemap_to_jointstate (ls : vertex list) (statemap : data Vmap.t) : data list =
    if not @@ List.for_all (fun v -> Vmap.mem v statemap) ls then
      invalid_arg "All elements of [ls] must be in [statemap]"
    else
      match List.rev ls with
      | [] -> []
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
  val to_vmap : t -> dist Vmap.t
  (* val get_joint : G.t -> t -> Joint.t *)
  val get_random_params : data Vmap.t -> G.graph -> int -> t
  val fit_complete_case : datum Table.t -> G.graph -> t
  val fit_dag : datumopt Table.t -> G.graph -> t
  val impute_v : vertex -> G.graph -> t -> datumopt Table.t -> datumopt Table.t
  val impute_dag : G.graph -> t -> datumopt Table.t -> datumopt Table.t
  val sample : int -> G.graph -> t -> datum Table.t
  val make_reasonable_true_data :
    data Vmap.t -> G.graph -> vertex list -> float -> float -> int -> int -> datum Table.t
end

module type MAKE_DAG_MODEL = functor
  (Gee : module type of Make_DAG(Vertex))
  -> DAG_MODEL

module Make_DAG_Model : MAKE_DAG_MODEL = functor
  (Gee : module type of Make_DAG(Vertex))
  -> struct

  module G = Gee

  type t = dist Vmap.t

  let to_vmap (params : t) : 'a Vmap.t = params

  (* let get_joint (g : G.t) (params : t) : Joint.t = 
    Joint.zero  *)

  let get_random_params (statemap : data Vmap.t) (g : G.graph) (seed : int) : t =
    (* [get_parent_states pa_ls] returns the map from [vertex] to all possible values
    of its parents.
    Example, let d contain "X1" -> [1;2;3], "X2" -> ["a";"b";"c"], "X3" -> [4;5],
    and parents of "X1" is ["X2"; "X3"], then this function returns a mapping
    with binding "X1" -> [["a";4]; ["a";5]; ["b";4]; ["b";5]; ["c";4]; ["c";5]] *)
    let get_parent_states (pa_ls : vertex list) : data list =
      StatModel.statemap_to_jointstate pa_ls statemap
    and parent_dict : vertex list Vmap.t =
      Vmap.mapi (fun v _ -> G.parent_of v g) statemap
    in
    let pa_statemap : data list Vmap.t =
      Vmap.map (fun pa_ls -> get_parent_states pa_ls) parent_dict
    in
    Vmap.merge (fun v pa_states v_states ->
      match v_states, pa_states with
      | Some v_states, Some [] -> Some (Prob (P.create_random v_states seed))
      | Some v_states, Some pa_states ->
          Some (CondProb (CP.create_random pa_states v_states seed))
      | _, _ -> None
    ) pa_statemap (Vmap.map Iarray.to_list statemap)

  (* [fit_v v df g] returns a [dist] object by fitting the corresponding
  data in [df]. The returned [dist] is either a distribution p(v) if v has no parent,
  or p(v | pa(v)) where pa(v) is the non-empty set of parents of [v]. *)
  let fit_v (v : vertex) (df : datumopt Table.t) (g : G.graph) : dist =
    let data_v = Table.get_col df v
    and pa_v = G.parent_of v g
    in
    if List.is_empty pa_v then
      let training_data =   (* filter out only the non-missing data to fit *)
        data_v |> Iarray.to_list
        |> List.fold_left (fun acc x -> match x with None -> acc | Some x -> x :: acc) []
      in
      Prob (P.fit training_data)
    else
      let data_pa_and_v = Table.slice_col df (v :: pa_v) |> Table.rows in
      let complete_data_mask = (* Select rows in which pa and v are not missing *)
        data_pa_and_v
        |> Iarray.map (fun arow -> Iarray.for_all Cell.is_present arow)
        |> Iarray.to_list
      in
      let complete_data_pa =
        (Table.slice_col df pa_v |> Table.booslice_row) complete_data_mask
        |> Table.unwrap_missing |> Table.rows (* unwrap *)
      and complete_data_v =
        Data.booslice data_v complete_data_mask
        |> Iarray.map (fun x -> datumopt_to_datum x) (* unwrap *)
      in
      let training_data =
        Iarray.map2 (fun a b -> (a, b)) complete_data_pa complete_data_v
        |> Iarray.to_list
        (* Data.booslice training_data complete_data_mask *)
      (* let training_data = Iarray.map2 (fun a b -> (a, b)) data_pa_v data_v *)
      in CondProb (CP.fit training_data)

  let fit_complete_case (df : datum Table.t) (g : G.graph) : t =
    let df_opt = Table.map (fun x -> Some x) df
    in
    List.fold_left (fun acc v -> Vmap.add v (fit_v v df_opt g) acc)
    Vmap.empty (G.list_vertices g)

  let fit_dag (df : datumopt Table.t) (g : G.graph) : t =
    List.fold_left (fun acc v -> Vmap.add v (fit_v v df g) acc)
    Vmap.empty (G.list_vertices g)

  let impute_v (v : vertex) (g : G.graph) (params : t) (df : datumopt Table.t)
    : datumopt Table.t =
    let v_is_in_df = Iarray.mem v df.col_ids
    and col_v = Table.get_col df v
    in
    (* only impute when: (i) there isnt a column v, or (ii) there is a column v with missing data *)
    if v_is_in_df && Iarray.for_all (fun x -> Cell.is_present x) col_v then
      df    (* skip when there is a column v with no missing data *)
    else
    let f' = try Vmap.find v params with Not_found -> Prob P.zero in
    let new_sample_v : datumopt list =
      match f' with
      | Prob f -> P.sample (Table.nrows df) f
      | CondProb f ->
        let pa_v = G.parent_of v g in
        if not @@ List.for_all (fun pa -> Iarray.mem pa df.col_ids) pa_v then
          raise Invalid_input
          (* note that this requires [pa_v] exists in df_parents_v,
          which is true when we list vertices according to topological order *)
        else
        let data_pa_v =
          Table.slice_col df pa_v
          |> Table.map datumopt_to_datum
          |> Table.rows |> Iarray.to_list
        in
        List.map (fun row -> CP.sample row 1 f |> List.hd) data_pa_v
    in
    if not v_is_in_df then (* (i) there isnt a column v ==> fully missing *)
      Table.add_a_col v (Iarray.of_list new_sample_v) df
    else    (* (ii) there is a column v with missing data *)
      let mask_missing_v = (* bool mask, true when missing, false when not missing *)
          Table.get_col df v |> Iarray.map (fun x -> not (Cell.is_present x))
      in
      Table.subtitute_a_col v mask_missing_v (Iarray.of_list new_sample_v) df

  let impute_dag (g : G.graph) (params : t) (df : datumopt Table.t) : datumopt Table.t =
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
    let vertices = G.list_vertices g in (* Vertices are listed in topological order, hence parents of a vertex v always come first in the list *)
    if (List.length vertices) == 0 then df else
    let first_vertex = List.hd vertices in
    if not (Iarray.mem first_vertex df.col_ids) then df else
    List.fold_left (fun acc v -> impute_v v g params acc) df vertices

  let sample (n : int) (g : G.graph) (params : t) : datum Table.t =
    let first_vertex = G.list_vertices g |> List.hd in
    let f' = try Vmap.find first_vertex params with Not_found -> Prob P.zero in
    match f' with
    | CondProb _ -> Table.empty
    | Prob f ->
      if P.equal f P.zero then Table.empty else
      let first_col = P.sample n f |> Iarray.of_list in
      let row_ids = Iarray.init n (fun x -> string_of_int x)
      in
      let kind =
        P.bindings f |> List.hd |> fun (v_datum, _) -> Cell.what_kind v_datum
      in
      let init_df : datumopt Table.t =
        { values = Iarray.of_list [first_col] ; col_ids = Iarray.of_list [first_vertex]
        ; row_ids = row_ids ; kinds = Iarray.of_list [kind]}
      in
      impute_dag g params init_df |> Table.unwrap_missing

  let make_reasonable_true_data
    (statemap : data Vmap.t) (g : G.graph) (indicator_Rs : vertex list)
    (p_total: float) (p_indi : float) (seed : int) (n_rows : int)
    : datum Table.t =
    let rec aux (seed : int) (n_loop : int) : datum Table.t =
      let true_dgp = get_random_params statemap g seed in
      let true_data = sample n_rows g true_dgp in
      let indi_df = 
        Table.slice_col true_data indicator_Rs
        |> Table.map (fun x -> if Datum.equal x (BoolCell false) then 1.0 else 0.0)
      in
      let p_missing =
        indi_df
        |> Table.fold_down_row (fun acc row -> acc +. row)
          (Iarray.init (List.length indicator_Rs) (fun _ -> 0.0))
        |> Iarray.map (fun x -> x /. float_of_int (Iarray.length true_data.row_ids))
      in
      let total_p_missing =
        indi_df.values
        |> Iarray.map (fun vec -> Iarray.fold_left (fun acc x -> x +. acc) 0.0 vec)
        |> Iarray.fold_left (fun acc x -> x +. acc) 0.0
        |> fun x -> x /. (float_of_int ((List.length indicator_Rs) * n_rows))
      in
      if
        n_loop < 5000 (* Dont loop forever *)
        || (
          (total_p_missing < p_total)    (* Control the total number of missing data *)
          && (Iarray.for_all (fun p -> p < p_indi) p_missing) (* Control the prob of missing for each variable *)
        )
      then
        true_data
      else
        aux (seed + 1) (n_loop + 1)
    in
    aux seed 0

end
