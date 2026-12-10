(* Import the graph from the CSV files. *)
let load_graph () =
  match Model.M.csvs_to_graph
    (fun s -> s)
    "verticies_test.csv"
    "edges_test.csv"
  with
  | Ok g -> g
  | Error msg -> failwith msg


let test_vertices () =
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


let test_edges () =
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


let test_invalid_edges_csv () =
  match Model.M.csvs_to_graph
    (fun s -> s)
    "verticies_test.csv"
    "bad_edges_test.csv"
  with
  | Error _ -> ()
  | Ok _ -> failwith "Expected an error for an invalid edge CSV"

include Model
module G = Model.M.G 
module M = Model.M
module Vmap = Model.M.Vmap
module CP = Model.M.CP
module P = Model.M.P

let test_sample_true_data () =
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
  let true_data = sample_true_data 10 in
  let missing_data = M.make_missing pair_XR true_data in
  let fitted_dgp = M.fit_complete_case true_data g in
  (* TODO: change to a fit function *)
  let imputed_data = M.impute missing_data g fitted_dgp in
  imputed_data

let () =
  test_vertices ();
  test_edges ();
  test_invalid_edges_csv ();

  print_endline "All graph CSV tests passed!"
