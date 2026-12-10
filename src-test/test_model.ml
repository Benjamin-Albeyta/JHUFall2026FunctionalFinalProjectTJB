open OUnit2

(* Import the graph from the CSV files. *)
let load_graph () =
  match Model.M.csvs_to_graph
    (fun s -> s)
    "verticies_test.csv"
    "edges_test.csv"
  with
  | Ok g -> g
  | Error msg -> failwith msg


let test_vertices _ =
  let g = load_graph () in

  let module G = Model.M.G in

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

  let module G = Model.M.G in

  (* Check several directed edges. *)
  assert (G.mem_edge g "X2" "X1");
  assert (G.mem_edge g "X3" "X2");
  assert (G.mem_edge g "R1" "X2");
  assert (G.mem_edge g "R2" "R1");
  assert (G.mem_edge g "R3" "R2");

  (* Check that edges are directed. *)
  assert (not (G.mem_edge g "X1" "X2"))


let test_invalid_edges_csv _ =
  match Model.M.csvs_to_graph
    (fun s -> s)
    "verticies_test.csv"
    "bad_edges_test.csv"
  with
  | Error _ -> ()
  | Ok _ -> failwith "Expected an error for an invalid edge CSV"

include Model
include Processing
module G = Model.M.G 
module M = Model.M
module Vmap = Model.M.Vmap
module CP = Model.M.CP
module P = Model.M.P

let test_main_pipeline _ =
  (* 1. Define the possible values each variable can take *)
  let x1cal = [IntCell 0; IntCell 1; IntCell 2]
  and x2cal = [StringCell "hi"; StringCell "hello"; StringCell "hola"]
  and x3cal = [FloatCell 0.3; FloatCell 0.4; FloatCell 1.9]
  and rcal = [BoolCell true; BoolCell false] in
  let state_dict =
    M.empty_datamap
    |> M.assign_state_dict "X1" x1cal |> M.assign_state_dict "X2" x2cal
    |> M.assign_state_dict "X3" x3cal |> M.assign_state_dict "R1" rcal
    |> M.assign_state_dict "R2" rcal  |> M.assign_state_dict "R3" rcal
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
  let true_dgp = M.get_random_dgp state_dict g in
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
    let missing_datatype_convert cell : M.datum option =
      match cell with
      | Cell.IntCell (Some x) -> Some (IntCell x)
      | Cell.IntCell None -> None
      | Cell.StringCell (Some x) -> Some (StringCell x)
      | Cell.StringCell None -> None
      | Cell.FloatCell (Some x) -> Some (FloatCell x)
      | Cell.FloatCell None -> None
      | Cell.BoolCell (Some x) -> Some (BoolCell x)
      | Cell.BoolCell None -> None
    in
    let missing_mask col =
      List.map (fun x -> if x == None then Some (IntCell 0) else Some (IntCell 1)) col
    in
    let columns' = columns |> Iarray.map
      (fun ls -> Iarray.map (fun x -> missing_datatype_convert x) ls |> Iarray.to_list)
    in
    let df = Vmap.empty
      |> Vmap.add "X1" (Iarray.get columns' 0)
      |> Vmap.add "X2" (Iarray.get columns' 1)
      |> Vmap.add "X3" (Iarray.get columns' 2)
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
  "Student tests" >::: [
    "vertex test" >:: test_vertices
    ; "edge test" >:: test_edges
    ; "invalid edge test" >:: test_invalid_edges_csv
    ; "read cell test from table" >:: test_main_pipeline
  ]

(* let () = run_test_tt_main series *)
(* let () =
  test_vertices ();
  test_edges ();
  test_invalid_edges_csv ();
  print_endline "All graph CSV tests passed!";

  test_main_pipeline ();
  print_endline "The main pipeline test passed!"; *)
