open OUnit2

let series =
  "Processing tests" >::: [ Processing_tests.series ; Test_model.series ]
  (* "Model tests" >::: [  ]; *)

let () = run_test_tt_main series