open OUnit2
open Data
open Processing
open Mgraph
open Model

module DAG = Make_DAG(Vertex)
module MDAG = Make_DAG_Model(DAG)
module G = DAG.G
module Bridge = Processing.Bridge

(* X1 -> X2 *)
let g1 =
  let g = G.create () in
  let () =
    G.add_vertex g "X1"; G.add_vertex g "X2";
    G.add_edge g "X1" "X2"
  in g

(* X1 -> X2 -> X3 and X1 -> X3 *)
let g2 =
  let g = G.create () in
  let () =
    G.add_vertex g "X1"; G.add_vertex g "X2"; G.add_vertex g "X3";
    G.add_edge g "X1" "X2" ;
    G.add_edge g "X2" "X3" ;
    G.add_edge g "X1" "X3"
  in g

(* A Missing-At-Random (MAR) graph:
  C -> X1 -> X2 and C -> X2 and C -> R1 and C -> R2 <- R1 *)
let g3 =
  let g = G.create () in
  let () =
    G.add_vertex g "C"; G.add_vertex g "X1"; G.add_vertex g "X2";
    G.add_vertex g "R1"; G.add_vertex g "R2";
    G.add_edge g "C" "X1" ; G.add_edge g "C" "X2" ; G.add_edge g "X1" "X2" ;
    G.add_edge g "C" "R1" ;
    G.add_edge g "C" "R2" ;
    G.add_edge g "R1" "R2"
  in g

(* A Missing-Not-At-Random (MNAR) graph: The block sequential MAR graph (misleading name)
  X1 -> X2 -> X3 and X1 -> X3 and
  R1 -> R2 <- X1 and R1 -> R3 <- X1 and R2 -> R3 <- X2 *)
let g_bMAR =
  let g = G.create () in
  let () =
    G.add_vertex g "X1"; G.add_vertex g "X2"; G.add_vertex g "X3";
    G.add_vertex g "R1"; G.add_vertex g "R2"; G.add_vertex g "R3";
    G.add_edge g "X1" "X2" ; G.add_edge g "X2" "X3" ; G.add_edge g "X1" "X3" ;
    G.add_edge g "R1" "R2" ; G.add_edge g "X1" "R2" ;
    G.add_edge g "R1" "R3" ; G.add_edge g "X1" "R3" ;
    G.add_edge g "R2" "R3" ; G.add_edge g "X2" "R3"
  in g

(* A Missing-Not-At-Random (MNAR) graph: the no-self-censoring DAG *)
let g_nsc =
  let g = G.create () in
  let () =
    G.add_vertex g "X1"; G.add_vertex g "X2"; G.add_vertex g "X3";
    G.add_vertex g "R1"; G.add_vertex g "R2"; G.add_vertex g "R3";
    G.add_edge g "X1" "X2" ; G.add_edge g "X2" "X3" ; G.add_edge g "X1" "X3" ;
    G.add_edge g "X2" "R1" ;
    G.add_edge g "X3" "R1" ;
    G.add_edge g "R1" "R2" ;
    G.add_edge g "X3" "R2" ;
    G.add_edge g "X1" "R3" ;
    G.add_edge g "R2" "R3" 
  in g

let values_1 = Iarray.of_list [IntCell 0; IntCell 1; IntCell 2]
let values_2 = Iarray.of_list [StringCell "hi"; StringCell "hello"; StringCell "hola"]
let values_3 = Iarray.of_list [FloatCell 0.3; FloatCell 0.4; FloatCell 1.9]
let values_r = Iarray.of_list [BoolCell true; BoolCell false]

let statemap_g1 =
  Vmap.empty
  |> StatModel.assign_statemap "X1" values_1 |> StatModel.assign_statemap "X2" values_2

let statemap_g2 =
  Vmap.empty
  |> StatModel.assign_statemap "X1" values_1 |> StatModel.assign_statemap "X2" values_2
  |> StatModel.assign_statemap "X3" values_3

let statemap_g3 =
  Vmap.empty
  |> StatModel.assign_statemap "X1" values_1 |> StatModel.assign_statemap "X2" values_2
  |> StatModel.assign_statemap "C" values_3  |> StatModel.assign_statemap "R1" values_r
  |> StatModel.assign_statemap "R2" values_r

let statemap_g_bMAR =
  Vmap.empty
  |> StatModel.assign_statemap "X1" values_1 |> StatModel.assign_statemap "X2" values_2
  |> StatModel.assign_statemap "X3" values_3 |> StatModel.assign_statemap "R1" values_r
  |> StatModel.assign_statemap "R2" values_r |> StatModel.assign_statemap "R3" values_r

let statemap_gnsc = statemap_g_bMAR

module GraphTests = struct

  (* Import the graph from the CSV files. *)
  let load_graph () =
    match Bridge.csvs_to_graph
      (fun s -> s)
      "verticies_test.csv"
      "edges_test.csv"
    with
    | Ok g -> g
    | Error msg -> failwith msg


  let test_vertices _ =
    let g = load_graph () in

    (* All explicitly listed vertices should exist. *)
    assert (G.mem_vertex g "X1");
    assert (G.mem_vertex g "X2");
    assert (G.mem_vertex g "X3");
    assert (G.mem_vertex g "R1");
    assert (G.mem_vertex g "R2");
    assert (G.mem_vertex g "R3");

    (* Isolated vertices should also be preserved. *)
    assert (G.mem_vertex g "ISOLATED")


  let test_edges _ =
    let g = load_graph () in

    (* Check several directed edges. *)
    assert (G.mem_edge g "X2" "X1");
    assert (G.mem_edge g "X3" "X2");
    assert (G.mem_edge g "R1" "X2");
    assert (G.mem_edge g "R2" "R1");
    assert (G.mem_edge g "R3" "R2");

    (* Check that edges are directed. *)
    assert (not (G.mem_edge g "X1" "X2"))


  let test_invalid_edges_csv _ =
    match Bridge.csvs_to_graph
      (fun s -> s)
      "verticies_test.csv"
      "bad_edges_test.csv"
    with
    | Error _ -> ()
    | Ok _ -> failwith "Expected an error for an invalid edge CSV"

  let series =
    "Graph tests" >::: [
      "vertex test" >:: test_vertices
      ; "edge test" >:: test_edges
      ; "invalid edge test" >:: test_invalid_edges_csv
    ]

  let test_topo _ =
    assert_equal ["X1" ; "X2"] (DAG.parent_of "X3" g2 |> List.sort Vertex.compare);
    assert_equal ["X2" ; "X3"] (DAG.parent_of "R1" g2 |> List.sort Vertex.compare);
    assert_equal ["R3"; "X2"; "X3"] (DAG.children_of "X1" g2 |> List.sort Vertex.compare);
    assert_equal ["X1"] @@ (DAG.children_of "X1" g1 |> List.hd |> DAG.parent_of) g1;

end

module StatModelTests = struct

  (*
  | C   | X1  | X2  | R1    | R2    |      | C   | X1   | X2   | R1    | R2    |
  | --- | --- | --- | ----- | ----- |  =>  | --- | ---- | ---- | ----- | ----- |
  | "a" | 1   | 3   | true  | false |  =>  | "a" | 1    | None | true  | false |
  | "b" | 2   | 4   | false | true  |      | "b" | None | 4    | false | true  |
  *)
  let test_make_missing _ =
    let true_data = Table.empty
      |> Table.add_a_col "C" (Iarray.of_list [Some (StringCell "a"); Some (StringCell "b")])
      |> Table.add_a_col "X1" (Iarray.of_list [Some (IntCell 1); Some (IntCell 2)])
      |> Table.add_a_col "X2" (Iarray.of_list [Some (IntCell 3); Some (IntCell 4)])
      |> Table.add_a_col "R1" (Iarray.of_list [Some (BoolCell true); Some (BoolCell false)])
      |> Table.add_a_col "R2" (Iarray.of_list [Some (BoolCell false); Some (BoolCell true)])
      |> Table.unwrap_missing
    in
    let pair_XR = [("X1", "R1"); ("X2", "R2")] in
    let missing_data = StatModel.make_missing pair_XR true_data
    in
    assert_equal (Some (StringCell "a")) (Table.find missing_data 0 "C") ;
    assert_equal (Some (StringCell "b")) (Table.find missing_data 1 "C") ;
    assert_equal (Some (IntCell 1)) (Table.find missing_data 0 "X1") ;
    assert_equal None (Table.find missing_data 1 "X1") ;
    assert_equal None (Table.find missing_data 0 "X2") ;
    assert_equal (Some (IntCell 4)) (Table.find missing_data 1 "X2")

  let test_statemap _ =
    let joint_x1x2 = StatModel.statemap_to_jointstate ["X1";"X2"] statemap_g1 in
    assert_equal 9 @@ List.length joint_x1x2;
    assert_equal
      (Iarray.of_list [Iarray.get values_1 0; Iarray.get values_2 0]) (List.nth joint_x1x2 0);
    assert_equal
      (Iarray.of_list [Iarray.get values_1 1; Iarray.get values_2 0]) (List.nth joint_x1x2 1);
    assert_equal
      (Iarray.of_list [Iarray.get values_1 2; Iarray.get values_2 0]) (List.nth joint_x1x2 2);
    assert_equal
      (Iarray.of_list [Iarray.get values_1 0; Iarray.get values_2 1]) (List.nth joint_x1x2 3);
    assert_equal
      (Iarray.of_list [Iarray.get values_1 1; Iarray.get values_2 1]) (List.nth joint_x1x2 4);
    assert_equal
      (Iarray.of_list [Iarray.get values_1 2; Iarray.get values_2 1]) (List.nth joint_x1x2 5);
    assert_equal
      (Iarray.of_list [Iarray.get values_1 0; Iarray.get values_2 2]) (List.nth joint_x1x2 6);
    assert_equal
      (Iarray.of_list [Iarray.get values_1 1; Iarray.get values_2 2]) (List.nth joint_x1x2 7);
    assert_equal
      (Iarray.of_list [Iarray.get values_1 2; Iarray.get values_2 2]) (List.nth joint_x1x2 8)

  (* Invariance test: when input data table contains no duplicates, the input data
  table (vertex -> columns) and the statemap (vertex -> list of possible states) equal. *)
  let test_data_to_statemap _ =
    let values =
      Iarray.of_list [
        Iarray.of_list [IntCell 3; IntCell 4]
        ; Iarray.of_list [StringCell "3"; StringCell "b"]
      ]
    in
    let complete_data : datum Table.t =
      {
        values = values
        ; col_ids = Iarray.of_list ["X1"; "X2"]
        ; row_ids = Iarray.of_list ["1"; "2"]
        ; kinds = Iarray.of_list [Cell.Int; Cell.String]
      }
      |> Table.sort_col |> Table.sort_row
    in
    let statemap = StatModel.data_to_statemap complete_data in
    let statemap_as_table =
      statemap |> Vmap.map (fun vec -> Iarray.map (fun x -> Some x) vec) |> Vmap.bindings
      |> List.fold_left (fun acc (v, c) -> Table.add_a_col v c acc) Table.empty
      |> Table.unwrap_missing
    in
    let statemap_as_table = {statemap_as_table with row_ids = Iarray.of_list ["1"; "2"]}
      |> Table.sort_col |> Table.sort_row
    in
    assert_equal complete_data statemap_as_table;
    assert_equal (Iarray.of_list [IntCell 3; IntCell 4]) (Vmap.find "X1" statemap);
    assert_equal (Iarray.of_list [StringCell "3"; StringCell "b"])
                 (Vmap.find "X2" statemap)

  let series =
    "Stat Model tests" >::: [
      "make missing" >:: test_make_missing
      ; "state map" >:: test_statemap
      ; "data to statemap" >:: test_data_to_statemap
    ]
    
end

(**
  [compare_data df1 df2 threshold] compares 2 data table [df1] and [df2] and
  returns a Boolean, where [true] means the following:
    the percentage difference [ratio(v) = |p1(v) - p2(v)| / p1(v)] between
      - the joint distribution p1(V) fitted using df1 and
      - the joint distribution p2(V) fitted using df2
    is no more than threshold, element-wise (for every v)

  For example: [true] is returned for the following 2 tables
  | X1 | X2 |
  | 1  | 0  |
  | 1  | 1  |
  and
  | X1 | X2 |
  | 1  | 1  |
  | 1  | 0  |
  | 1  | 0  |
  | 1  | 1  |
  because
  - the probabilities of {X1 = 1 and X2 = 0} are both 0.5
  - the probabilities of {X1 = 1 and X2 = 1} are both 0.5
*)
let compare_data (df_1: datum Table.t) (df_2: datum Table.t) (threshold : float) : bool =
  let joint_1 =
    Model.Joint.fit (Table.rows df_1 |> Iarray.to_list)
    |> Model.Joint.bindings |> List.sort (fun (x1, f1) (x2, f2) -> Data.compare x1 x2)
    |> List.map (fun (x, f) -> f)
  and joint_2 =
    Model.Joint.fit (Table.rows df_2 |> Iarray.to_list)
    |> Model.Joint.bindings |> List.sort (fun (x1, f1) (x2, f2) -> Data.compare x1 x2)
    |> List.map (fun (x, f) -> f)
  in
  (* let delta = (* absolute difference of two vectors *)
    List.map2 (fun a b -> abs_float (a -. b) ) joint_1 joint_2
    |> List.sort Float.compare in *)
  (* turn the ratio off because:
  - sometime there are really small numbers like 0.003 and 0.004 to be compared.
  - This comes from rare data, because some random distributions picked has too small value.
  (because the create_random function still sucks).
  - then both true_data and sampled_data has some really small number of rare rows.
  - and when fitted the estimation of this probability varies a lot. *)
  let ratio = (* absolute percentage difference of two vectors *)
    List.map2 (fun a b -> abs_float ((a -. b) /. a) ) joint_1 joint_2
    |> List.sort Float.compare in
  (List.hd ratio < threshold) && (List.hd (List.rev ratio) < threshold)

(* This module contains tests for Model.DAD_Model *)
module DAGModelTests = struct

  (* get_random_param should output distribution p(v | parent(v)) for each v in graph g *)
  let test_random_params _ =
    let params = MDAG.(get_random_params statemap_g3 g3 42 |> to_vmap) in
    let p_c =
        match Vmap.find "C" params with
        | Prob f -> P.bindings f |> List.length
        | CondProb f -> min_int
    and p_x1 =
        match Vmap.find "X1" params with
        | Prob f -> min_int
        | CondProb f -> CP.bindings f |> List.length
    and p_x2 =
        match Vmap.find "X2" params with
        | Prob f -> min_int
        | CondProb f -> CP.bindings f |> List.length
    in
    assert_equal 3 p_c ;
    assert_equal 3 p_x1 ;
    assert_equal 9 p_x2

  (* Use all possible combination as training data, then the fitted distribution is uniform *)
  let test_fit_dag _ =
    let joint_states = StatModel.statemap_to_jointstate ["X1";"X2";"X3"] statemap_g2 in
    let n = List.length joint_states in
    let true_data : datumopt Table.t =
      { values = Iarray.of_list joint_states |> Table.transpose_grid
      ; col_ids = Iarray.of_list ["X1";"X2";"X3"]
      ; row_ids = Iarray.init n (fun x -> string_of_int x)
      ; kinds = Iarray.of_list [Cell.Int ; Cell.String; Cell.Float] }
      |> Table.map (fun x -> Some x)
    in
    let fitted_dgp = MDAG.fit_dag true_data g2 in
    let sampled_data = MDAG.sample 50000 g2 fitted_dgp in
    let joint_dist = Model.Joint.fit (Table.rows sampled_data |> Iarray.to_list) in
    let one_over_n = 1.0 /. (float_of_int n) in
    let is_uniform =
      Model.Joint.bindings joint_dist
      |> List.for_all
        (fun (_, pr) -> ((one_over_n *. 0.9) < pr) && ((one_over_n *. 1.1) > pr))
    in
    assert_equal true is_uniform

  let test_fit_complete_case _ =
    let joint_states = StatModel.statemap_to_jointstate ["X1";"X2";"X3"] statemap_g2 in
    let n = List.length joint_states in
    let true_data : datum Table.t =
      { values = Iarray.of_list joint_states |> Table.transpose_grid
      ; col_ids = Iarray.of_list ["X1";"X2";"X3"]
      ; row_ids = Iarray.init n (fun x -> string_of_int x)
      ; kinds = Iarray.of_list [Cell.Int ; Cell.String; Cell.Float] }
    in
    let fitted_dgp = MDAG.fit_complete_case true_data g2 in
    let sampled_data = MDAG.sample 50000 g2 fitted_dgp in
    let joint_dist = Model.Joint.fit (Table.rows sampled_data |> Iarray.to_list) in
    let one_over_n = 1.0 /. (float_of_int n) in
    let is_uniform =
      Model.Joint.bindings joint_dist
      |> List.for_all
        (fun (_, pr) -> ((one_over_n *. 0.9) < pr) && ((one_over_n *. 1.1) > pr))
    in
    assert_equal true is_uniform

  let test_statemap_3 _ =
    let true_dgp = MDAG.get_random_params statemap_g2 g2 42 in
    let true_data = MDAG.sample 1000 g2 true_dgp in
    let statemap = StatModel.data_to_statemap true_data in
    let bin_1 = Vmap.bindings statemap_g2
      |> List.sort (fun (a, b) (c, d) -> Vertex.compare a c)
      |> List.map (fun (a, b) -> Iarray.sort Datum.compare b)
    and bin_2 = Vmap.bindings statemap
      |> List.sort (fun (a, b) (c, d) -> Vertex.compare a c)
      |> List.map (fun (a, b) -> Iarray.sort Datum.compare b)
    in
    assert_equal bin_1 bin_2

  (* Sample data table df1 -> fit -> sample data table df2.
  Then the statistics in both tables are similar *)
  let fit_g2 (seed : int) =
    let true_dgp = MDAG.get_random_params statemap_g2 g2 seed in
    (* in general, should sample enough data because some probability in the joint of true_dgp may be small
    a general rule of thump is to take total sample = 100 / the smallest number in the joint *)
    let true_data = MDAG.sample 10000 g2 true_dgp
    in
    let fitted_dgp = MDAG.fit_dag (Table.map (fun x -> Some x) true_data) g2 in
    let sampled_data = MDAG.sample 50000 g2 fitted_dgp in
    compare_data true_data sampled_data 0.2

  let test_fit_g2 _ =
    let n = 10 in
    let res = Iarray.init n (fun seed -> fit_g2 seed) in
    let pass_percentage =
      Iarray.fold_left (fun acc x -> if x == true then acc +. 1.0 else acc) 0.0 res
      |> fun x -> x /. (float_of_int n)
    in
    assert_equal true (pass_percentage > 0.5)

  (* For the DAG g3
    + generate random true distribution
    + sample true data
    + make data missing
    + fit model using missing data
    + impute missing data
    + compare imputed missing data with true data
  *)
  let impute_g3 (seed : int) =
    let true_data = (* true data is generated using input random seed *)
      MDAG.make_reasonable_true_data statemap_g3 g3 ["R1";"R2"] 0.6 0.4 seed 5000
    in
    let pair_XR = [("X1", "R1") ; ("X2", "R2")] in
    let missing_data_X = StatModel.make_missing pair_XR true_data in
    let missing_data_XR =
      missing_data_X
      |> Table.add_a_col "R1" ((Table.get_col true_data "R1") |> Iarray.map (fun x -> Some x))
      |> Table.add_a_col "R2" ((Table.get_col true_data "R2") |> Iarray.map (fun x -> Some x))
    in
    let fitted_dgp = MDAG.fit_dag missing_data_XR g3 in
    let impute () = MDAG.impute_dag g3 fitted_dgp missing_data_XR in
    let imputed_data = (* impute involve sampling. impute multiple dataset making sure that the statistics of the data is correctly reflected *)
      Iarray.fold_left (fun acc new_data -> Table.append acc new_data)
      (impute()) (Iarray.init 10 (fun x -> impute()))
    in
    let true_data = Table.slice_col true_data ["C";"X1";"X2"] in
    let imputed_data = Table.slice_col imputed_data ["C";"X1";"X2"] in
    (* it's possible that the imputed_data still contain un-imputable missing values
    so we extract the complete case from that *)
    let complete_row_mask = Table.map_row (
        fun row -> Iarray.of_list [Iarray.for_all (fun x -> x <> None) row]
      ) imputed_data
      |> Table.values |> fun arr -> Iarray.get arr 0 |> Iarray.to_list
    in
    let imputed_data =
      Table.(booslice_row imputed_data complete_row_mask |> unwrap_missing)
    in
    compare_data true_data imputed_data 0.6

  (* Try many testing the DAG g3 using many different random seed *)
  let test_impute_g3 _ =
    let n = 10 in
    let res = Iarray.init n (fun seed -> impute_g3 seed) in
    let pass_percentage =
      Iarray.fold_left (fun acc x -> if x == true then acc +. 1.0 else acc) 0.0 res
      |> fun x -> x /. (float_of_int n)
    in
    assert_equal true (pass_percentage > 0.4)

  (* For the DAG bMAR
    + generate random true distribution
    + sample true data
    + make data missing
    + fit model using missing data
    + impute missing data
    + compare imputed missing data with true data
  *)
  let impute_bMAR (seed : int) =
    let true_data =
      MDAG.make_reasonable_true_data statemap_g_bMAR g_bMAR ["R1";"R2";"R3"] 0.6 0.3 seed 5000
    in
    let pair_XR = [("X1", "R1") ; ("X2", "R2") ; ("X3", "R3")] in
    let missing_data_X = StatModel.make_missing pair_XR true_data in
    let missing_data_XR =
      missing_data_X
      |> Table.add_a_col "R1" ((Table.get_col true_data "R1") |> Iarray.map (fun x -> Some x))
      |> Table.add_a_col "R2" ((Table.get_col true_data "R2") |> Iarray.map (fun x -> Some x))
      |> Table.add_a_col "R3" ((Table.get_col true_data "R3") |> Iarray.map (fun x -> Some x))
    in
    let fitted_dgp = MDAG.fit_dag missing_data_XR g_bMAR in
    let impute () = MDAG.impute_dag g_bMAR fitted_dgp missing_data_XR in
    let imputed_data = (* impute involve sampling. impute multiple dataset making sure that the statistics of the data is correctly reflected *)
      Iarray.fold_left (fun acc new_data -> Table.append acc new_data)
      (impute()) (Iarray.init 10 (fun x -> impute()))
    in
    let true_data = Table.slice_col true_data ["X1";"X2";"X3"] in
    let imputed_data = Table.slice_col imputed_data ["X1";"X2";"X3"] in
    (* it's possible that the imputed_data still contain un-imputable missing values
    so we extract the complete case from that *)
    let complete_row_mask = Table.map_row (
        fun row -> Iarray.of_list [Iarray.for_all (fun x -> x <> None) row]
      ) imputed_data
      |> Table.values |> fun arr -> Iarray.get arr 0 |> Iarray.to_list
    in
    let imputed_data =
      Table.(booslice_row imputed_data complete_row_mask |> unwrap_missing)
    in
    compare_data true_data imputed_data 0.6

  let test_impute_bMAR _ =
    let n = 10 in
    let res = Iarray.init n (fun seed -> impute_bMAR seed) in
    let pass_percentage =
      Iarray.fold_left (fun acc x -> if x == true then acc +. 1.0 else acc) 0.0 res
      |> fun x -> x /. (float_of_int n)
    in
    assert_equal true (pass_percentage > 0.4)
    
  let test_edge_cases _ =
    assert_raises (Invalid_argument "All elements of [ls] must be in [statemap]") 
    (fun () -> StatModel.statemap_to_jointstate ["Z"] statemap_g2)

  let series =
    "DAG Model tests" >::: [
      "Get random params" >:: test_random_params
      ; "Fit dag" >:: test_fit_dag
      ; "Fit complete case" >:: test_fit_complete_case
      ; "State map 3" >:: test_statemap_3
      ; "Test fit" >:: test_fit_g2
      ; "Test data gen > missing > imputation: MAR" >:: test_impute_g3
      ; "Test data gen > missing > imputation: block MAR" >:: test_impute_bMAR
      ; "Edge cases" >:: test_edge_cases
    ]
end

let series =
  "Model tests" >::: [
    GraphTests.series
    ; StatModelTests.series
    ; DAGModelTests.series
  ]