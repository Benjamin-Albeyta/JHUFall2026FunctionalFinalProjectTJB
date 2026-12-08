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


let () =
  test_vertices ();
  test_edges ();
  test_invalid_edges_csv ();

  print_endline "All graph CSV tests passed!"
