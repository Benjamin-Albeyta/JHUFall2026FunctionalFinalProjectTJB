open OUnit2
open Data
open Processing
open Mgraph
open Model

module DAG = Make_DAG(Vertex)
module MDAG = Make_DAG_Model(DAG)
module G = DAG.G

let g1 =
  let g = G.create () in
  let () =
    G.add_vertex g "X1"; G.add_vertex g "X2";
    G.add_edge g "X1" "X2"
  in g

let g2 =
  let g = G.create () in
  let () =
    G.add_vertex g "X1"; G.add_vertex g "X2"; G.add_vertex g "X3";
    G.add_vertex g "R1"; G.add_vertex g "R2"; G.add_vertex g "R3";
    G.add_edge g "X1" "X2" ;
    G.add_edge g "X2" "X3" ;
    G.add_edge g "X1" "X3" ;
    G.add_edge g "X2" "R1" ;
    G.add_edge g "X3" "R1" ;
    G.add_edge g "R1" "R2" ;
    G.add_edge g "X3" "R2" ;
    G.add_edge g "X1" "R3" ;
    G.add_edge g "R2" "R3" 
  in g

let x1cal = Iarray.of_list [IntCell 0; IntCell 1; IntCell 2]
let x2cal = Iarray.of_list [StringCell "hi"; StringCell "hello"; StringCell "hola"]
let x3cal = Iarray.of_list [FloatCell 0.3; FloatCell 0.4; FloatCell 1.9]
let rcal = Iarray.of_list [BoolCell true; BoolCell false]

let statemap =
  Vmap.empty
  |> StatModel.assign_statemap "X1" x1cal |> StatModel.assign_statemap "X2" x2cal
  |> StatModel.assign_statemap "X3" x3cal |> StatModel.assign_statemap "R1" rcal
  |> StatModel.assign_statemap "R2" rcal  |> StatModel.assign_statemap "R3" rcal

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

(*
module StatModelTests = struct

  let test_statemap _ =
    let joint_x1x2 = StatModel.statemap_to_jointstate ["X1";"X2"] statemap in
    assert_equal 9 @@ List.length joint_x1x2;
    assert_equal
      (Iarray.of_list [Iarray.get x1cal 0; Iarray.get x2cal 1]) (List.nth joint_x1x2 1);
    assert_equal
      (Iarray.of_list [Iarray.get x1cal 1; Iarray.get x2cal 0])
      (List.nth joint_x1x2 (Iarray.length x2cal))

  (* Invariance test: when input data table contains no duplicates, the input data
  table (vertex -> columns) and the statemap (vertex -> list of possible states) equal. *)
  let test_data_to_statemap _ =
    let values =
      Iarray.of_list [
        Iarray.of_list [IntCell 3; IntCell 4]
        ; Iarray.of_list [StringCell "3"; StringCell "b"]
      ]
      (* Vmap.empty
      |> Vmap.add "X1" (Iarray.of_list [IntCell 3; IntCell 4])
      |> Vmap.add "X2" (Iarray.of_list [StringCell "3"; StringCell "b"]) *)
    in
    let complete_data : datum Table.t =
      {
        values = values
        ; col_ids = Iarray.of_list ["X1"; "X2"]
        ; row_ids = Iarray.of_list ["X1"; "X2"]
        ; kinds = Iarray.of_list [Cell.Int; Cell.String]
      }
    in
    let statemap = M.data_to_statemap complete_data in
    assert_equal complete_data statemap;
    assert_equal (Iarray.of_list [IntCell 3; IntCell 4]) (Vmap.find "X1" statemap);
    assert_equal (Iarray.of_list [StringCell "3"; StringCell "b"])
                 (Vmap.find "X2" statemap)

  let test_makemissing _ =
    let true_data = Vmap.empty
      |> Vmap.add "X1" (Iarray.of_list [IntCell 3; IntCell 4])
      |> Vmap.add "R1" (Iarray.of_list [BoolCell true; BoolCell false])
      |> Vmap.add "X2" (Iarray.of_list [StringCell "3"; StringCell "b"])
      |> Vmap.add "R2" (Iarray.of_list [BoolCell false; BoolCell true])
    in
    let missing_data = M.make_missing [("X1", "R1") ; ("X2", "R2")] true_data in
    assert_equal (Iarray.of_list [Some (IntCell 3); None]) (Vmap.find "X1" missing_data);
    assert_equal (Iarray.of_list [None; Some (StringCell "b")]) (Vmap.find "X2" missing_data)

  let test_fit _ =
    let true_data =
      Vmap.empty
      |> Vmap.add "X1"
        ([1; 1; 0; 0] |> List.map (fun x -> IntCell x) |> Iarray.of_list)
      |> Vmap.add "X2"
        ([1; 1; 1; 0] |> List.map (fun x -> StringCell (string_of_int x)) |> Iarray.of_list)
    in
    let dgp = true_data |> M.fit_complete_case |> M.get_joint in
    (* let p_X2 = M.marginalize "X2" dgp in
    let cp_X1_given_X2 = M.condition "X1" ["X2"] dgp in *)

    assert_equal 0.50 (Joint.eval (Iarray.of_list [IntCell 1; StringCell "1"]) dgp)
    ; assert_equal 0.25 (Joint.eval (Iarray.of_list [IntCell 1; StringCell "0"]) dgp)
    ; assert_equal 0.25 (Joint.eval (Iarray.of_list [IntCell 0; StringCell "0"]) dgp)
    ; assert_equal 0.00 (Joint.eval (Iarray.of_list [IntCell 0; StringCell "1"]) dgp)
    ; assert_equal 0.00 (Joint.eval (Iarray.of_list [IntCell 999; StringCell "999"]) dgp)

    (* ; assert_equal 0.75 (P.eval (StringCell "1") p_X2)
    ; assert_equal 0.25 (P.eval (StringCell "0") p_X2)
    ; assert_equal (2.0 /. 3.0)
      (CP.evalxy (Iarray.of_list [StringCell "1"]) (IntCell 1) cp_X1_given_X2) *)

  let series =
    "Stat Model tests" >::: [
      "statemap" >:: test_data_to_statemap
      ; "make missing " >:: test_makemissing
      ; "fit" >:: test_fit
    ]
    
end *)
(*

module DAGModelTests = struct

  
  let test_create_dgp _ =
    let true_dgp = MDAG.get_random_params statemap g1 42 in
    let true_dgp = M.get_random_params statemap g in
    (* 3. Random distribution map / Data Generating Process (DGP) *)
    let sample_true_data (n : int) = M.sample n g true_dgp in
      (* 4. Sampling (Bayesian Network sampling) according to the topological order.
      Which, in this case, is the same as:
      ```
        let datamap_in = M.sample_a_var n g dgp "X1" M.Vmap.empty in
        let datamap_in = M.sample_a_var n g dgp "X2" datamap_in in
        let datamap_in = M.sample_a_var n g dgp "X3" datamap_in in
        let datamap_in = M.sample_a_var n g dgp "X3" datamap_in in
        let datamap_in = M.sample_a_var n g dgp "X3" datamap_in in
        let datamap_in = M.sample_a_var n g dgp "X3" datamap_in in
        datamap_in
      ```
      *)
    let true_data = sample_true_data 10000 in
    (* 4. Save true data to file *)
    let true_data_csv = Bridge.datamap_to_csv (Iarray.of_list ["X1";"X2";"X3"]) true_data in
    let _ = Table.save_csv_string "example1-true_data.csv" true_data_csv in
    (* 5. Make missing data from the true data *)
    let missing_data = M.make_missing pair_XR true_data in
    (* 6. Save missing data to file *)
    let missing_data_csv = missing_data |> M.dataoptmap_to_datamap
      |> Bridge.datamap_to_csv (Iarray.of_list ["X1";"X2";"X3"]) in
    let _ = Table.save_csv_string "example1-missing_data.csv" missing_data_csv in
    (* 8. Read the missing data file *)
    let missing_data = Table.extract_table @@ Table.load "example1-missing_data.csv" in
    let complete_data = Table.complete_rows_table missing_data in
    let convert columns =
      let missing_mask col =
        Iarray.map (fun x -> if x == None then Some (IntCell 0) else Some (IntCell 1)) col
      in
      let df = Vmap.empty
        |> Vmap.add "X1" (Iarray.get columns 0)
        |> Vmap.add "X2" (Iarray.get columns 1)
        |> Vmap.add "X3" (Iarray.get columns 2)
      in
        df |> Vmap.add "R1" (Vmap.find "X1" df |> missing_mask)
          |> Vmap.add "R2" (Vmap.find "X2" df |> missing_mask)
          |> Vmap.add "R3" (Vmap.find "X3" df |> missing_mask)
    in
    let missing_data = convert missing_data.columns


  (* Invariance test: when input data table contains no duplicates, the input data
  table (vertex -> columns) and the statemap (vertex -> list of possible states) equal. *)
  let test_data_to_statemap _ =
    let values =
      Iarray.of_list [
        Iarray.of_list [IntCell 3; IntCell 4]
        ; Iarray.of_list [StringCell "3"; StringCell "b"]
      ]
      (* Vmap.empty
      |> Vmap.add "X1" (Iarray.of_list [IntCell 3; IntCell 4])
      |> Vmap.add "X2" (Iarray.of_list [StringCell "3"; StringCell "b"]) *)
    in
    let complete_data : datum Table.t =
      {
        values = values
        ; col_ids = Iarray.of_list ["X1"; "X2"]
        ; row_ids = Iarray.of_list ["X1"; "X2"]
        ; kinds = Iarray.of_list [Cell.Int; Cell.String]
      }
    in
    let statemap = M.data_to_statemap complete_data in
    assert_equal complete_data statemap;
    assert_equal (Iarray.of_list [IntCell 3; IntCell 4]) (Vmap.find "X1" statemap);
    assert_equal (Iarray.of_list [StringCell "3"; StringCell "b"])
                 (Vmap.find "X2" statemap)

  let test_makemissing _ =
    let true_data = Vmap.empty
      |> Vmap.add "X1" (Iarray.of_list [IntCell 3; IntCell 4])
      |> Vmap.add "R1" (Iarray.of_list [BoolCell true; BoolCell false])
      |> Vmap.add "X2" (Iarray.of_list [StringCell "3"; StringCell "b"])
      |> Vmap.add "R2" (Iarray.of_list [BoolCell false; BoolCell true])
    in
    let missing_data = M.make_missing [("X1", "R1") ; ("X2", "R2")] true_data in
    assert_equal (Iarray.of_list [Some (IntCell 3); None]) (Vmap.find "X1" missing_data);
    assert_equal (Iarray.of_list [None; Some (StringCell "b")]) (Vmap.find "X2" missing_data)

  let test_fit _ =
    let true_data =
      Vmap.empty
      |> Vmap.add "X1"
        ([1; 1; 0; 0] |> List.map (fun x -> IntCell x) |> Iarray.of_list)
      |> Vmap.add "X2"
        ([1; 1; 1; 0] |> List.map (fun x -> StringCell (string_of_int x)) |> Iarray.of_list)
    in
    let dgp = true_data |> M.fit_complete_case |> M.get_joint in
    (* let p_X2 = M.marginalize "X2" dgp in
    let cp_X1_given_X2 = M.condition "X1" ["X2"] dgp in *)

    assert_equal 0.50 (Joint.eval (Iarray.of_list [IntCell 1; StringCell "1"]) dgp)
    ; assert_equal 0.25 (Joint.eval (Iarray.of_list [IntCell 1; StringCell "0"]) dgp)
    ; assert_equal 0.25 (Joint.eval (Iarray.of_list [IntCell 0; StringCell "0"]) dgp)
    ; assert_equal 0.00 (Joint.eval (Iarray.of_list [IntCell 0; StringCell "1"]) dgp)
    ; assert_equal 0.00 (Joint.eval (Iarray.of_list [IntCell 999; StringCell "999"]) dgp)

    (* ; assert_equal 0.75 (P.eval (StringCell "1") p_X2)
    ; assert_equal 0.25 (P.eval (StringCell "0") p_X2)
    ; assert_equal (2.0 /. 3.0)
      (CP.evalxy (Iarray.of_list [StringCell "1"]) (IntCell 1) cp_X1_given_X2) *)

  let series =
    "Stat Model tests" >::: [
      "statemap" >:: test_data_to_statemap
      ; "make missing " >:: test_makemissing
      ; "fit" >:: test_fit
    ]
    
end
*)

(*

module PipelineTests = struct

  include Model
  include Processing

  module Gee = Graph.Imperative.Digraph.Concrete(Model.Vertex)
  module M = Make_DAGModel(Model.Datum)(Gee.V)
  module G = M.G
  module Vmap = M.Vmap
  module CP = M.CP
  module P = M.P

  let test_main_pipeline _ =
    (* 1. Define the possible values each variable can take *)
    let x1cal = Iarray.of_list [IntCell 0; IntCell 1; IntCell 2]
    and x2cal = Iarray.of_list [StringCell "hi"; StringCell "hello"; StringCell "hola"]
    and x3cal = Iarray.of_list [FloatCell 0.3; FloatCell 0.4; FloatCell 1.9]
    and rcal = Iarray.of_list [BoolCell true; BoolCell false] in
    let statemap =
      M.empty_datamap
      |> M.assign_statemap "X1" x1cal |> M.assign_statemap "X2" x2cal
      |> M.assign_statemap "X3" x3cal |> M.assign_statemap "R1" rcal
      |> M.assign_statemap "R2" rcal  |> M.assign_statemap "R3" rcal
    in
    (* 2. Define the DAG *)
    let pair_XR = [("X1", "R1") ; ("X2", "R2") ; ("X3", "R3")] in
    let g = G.create () in
    let () =
      G.add_vertex g "X1"; G.add_vertex g "X2"; G.add_vertex g "X3";
      G.add_vertex g "R1"; G.add_vertex g "R2"; G.add_vertex g "R3";
      G.add_edge g "X2" "X1";
      G.add_edge g "X3" "X2";
      G.add_edge g "X3" "X1";
      G.add_edge g "R1" "X2";
      G.add_edge g "R1" "X3";
      G.add_edge g "R2" "R1";
      G.add_edge g "R2" "X3";
      G.add_edge g "R3" "X1";
      G.add_edge g "R3" "R2"
    in
    let true_dgp = M.get_random_params statemap g in
    (* 3. Random distribution map / Data Generating Process (DGP) *)
    let sample_true_data (n : int) = M.sample n g true_dgp in
      (* 4. Sampling (Bayesian Network sampling) according to the topological order.
      Which, in this case, is the same as:
      ```
        let datamap_in = M.sample_a_var n g dgp "X1" M.Vmap.empty in
        let datamap_in = M.sample_a_var n g dgp "X2" datamap_in in
        let datamap_in = M.sample_a_var n g dgp "X3" datamap_in in
        let datamap_in = M.sample_a_var n g dgp "X3" datamap_in in
        let datamap_in = M.sample_a_var n g dgp "X3" datamap_in in
        let datamap_in = M.sample_a_var n g dgp "X3" datamap_in in
        datamap_in
      ```
      *)
    let true_data = sample_true_data 10000 in
    (* 4. Save true data to file *)
    let true_data_csv = Bridge.datamap_to_csv (Iarray.of_list ["X1";"X2";"X3"]) true_data in
    let _ = Table.save_csv_string "example1-true_data.csv" true_data_csv in
    (* 5. Make missing data from the true data *)
    let missing_data = M.make_missing pair_XR true_data in
    (* 6. Save missing data to file *)
    let missing_data_csv = missing_data |> M.dataoptmap_to_datamap
      |> Bridge.datamap_to_csv (Iarray.of_list ["X1";"X2";"X3"]) in
    let _ = Table.save_csv_string "example1-missing_data.csv" missing_data_csv in
    (* 8. Read the missing data file *)
    let missing_data = Table.extract_table @@ Table.load "example1-missing_data.csv" in
    let complete_data = Table.complete_rows_table missing_data in
    let convert columns =
      let missing_mask col =
        Iarray.map (fun x -> if x == None then Some (IntCell 0) else Some (IntCell 1)) col
      in
      let df = Vmap.empty
        |> Vmap.add "X1" (Iarray.get columns 0)
        |> Vmap.add "X2" (Iarray.get columns 1)
        |> Vmap.add "X3" (Iarray.get columns 2)
      in
        df |> Vmap.add "R1" (Vmap.find "X1" df |> missing_mask)
          |> Vmap.add "R2" (Vmap.find "X2" df |> missing_mask)
          |> Vmap.add "R3" (Vmap.find "X3" df |> missing_mask)
    in
    let missing_data = convert missing_data.columns
    and complete_data = convert complete_data.columns |> M.dataoptmap_to_datamap in
    (* 9. Fit data using only complete data *)
    let fitted_dgp = M.fit_complete_case complete_data g in
    (* 10. Impute the missing data *)
    let imputed_data = M.impute missing_data g fitted_dgp in
    (* 11. Save imputed data to file *)
    let impute_data_csv = Bridge.datamap_to_csv (Iarray.of_list ["X1";"X2";"X3"]) imputed_data in
    let _ = Table.save_csv_string "example1-impute_data.csv" impute_data_csv in
    assert true
    (* 12. Verification
    let impute_fitted_dgp = M.fit_complete_case imputed_data g in
    (* use the impute data to fit another dgp, this dgp should be close to the true dgp *)
    let max_diff (la : float list) (lb : float list) =
      (** Compute the maximum of abs(a - b) / max { abs(a), abs(b) }
      for all a in la and b in lb *)
      let ratio (a : float) (b : float) =
        abs_float(a -. b) /. (if (abs_float a) > (abs_float b) then abs_float b else abs_float a)
      in
      List.map2 (fun a b -> ratio a b) la lb
      |> List.fold_left (fun acc x -> if x > acc then x else acc ) 0.0
    in
      Vmap.mapi (fun v true_p -> max_diff (Vmap.find v impute_fitted_dgp) true_p) true_dgp *)

  let series =
    "Pipeline tests" >::: [
      "main pipeline test" >:: test_main_pipeline
    ]

end
*)

let series =
  "Model tests" >::: [
    GraphTests.series
    (* ; "stat model tests" >:: StatModelTests.series *)
    (* ; "dag model tests" >:: DagModelTests.series *)
    (* ; "pipeline tests" >:: PipelineTests.series *)
  ]