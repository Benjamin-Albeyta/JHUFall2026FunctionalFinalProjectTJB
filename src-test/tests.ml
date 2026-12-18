open OUnit2

let series =
  "Tests" >::: [
    Processing_tests.series
    ; Test_cpmf.series
    ; Test_model.series
  ]

(* let () = run_test_tt_main Processing_tests.series
let () = run_test_tt_main Test_cpmf.series *)
let () = run_test_tt_main series