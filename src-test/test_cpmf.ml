open OUnit2

(**
  {2 The Underlying Distributions (PMF and CPMF)}
*)

module IntPmf = Pmf.Make(Int)
module IntCpmf = Cpmf.Make(Int)(Int)

let pmf_tests _ =
  let f = IntPmf.(zero |> assign 1 (-1.0))
  in
  (* INVARIANT: normalize turns all negative bindings to zero *)
  assert_equal [] IntPmf.(zero |> bindings);
  assert_equal true (f |> IntPmf.normalize |> IntPmf.equal IntPmf.zero);
  assert_equal [(1, -1.0)] (f |> IntPmf.bindings);
  assert_equal true (f |> IntPmf.assign 1 0.0 |> IntPmf.equal IntPmf.zero);
  assert_equal (-1.0) (f |> IntPmf.eval 1);
  assert_equal (0.0) (f |> IntPmf.eval 10);
  assert_equal [None; None] IntPmf.(sample 2 zero);
  assert_equal [] IntPmf.(create_random [] |> bindings);
  assert_equal [] IntPmf.(sample 0 (fit[1]))

let cpmf_tests _ =
  let f = IntCpmf.(zero |> assign 1 1 (-1.0))
  (* and g = IntCpmf.(
    zero |> assign 1 1 (0.3) |> assign 1 2 (0.1) |> assign 1 3 (0.1)
    |> assign 2 1 (0.1) |> assign 2 2 (0.2) |> assign 2 3 (0.2)
  ) *)
  in
  (* INVARIANT: normalize turns all negative bindings to zero *)
  assert_equal [] IntCpmf.(zero |> bindings);
  assert_equal true (
    f |> IntCpmf.normalize |> IntCpmf.evalx 1
    |> IntCpmf.equalx IntCpmf.zero_on_y
  );
  assert_equal [1, [(1, -1.0)]] (f |> IntCpmf.bindings);
  assert_equal true (
    f |> IntCpmf.assign 1 1 0.0 |> IntCpmf.evalx 1
    |> IntCpmf.equalx IntCpmf.zero_on_y);
  assert_equal (-1.0) (f |> IntCpmf.evalxy 1 1);
  assert_equal (0.0) (f |> IntCpmf.evalxy 1 10);
  assert_equal (0.0) (f |> IntCpmf.evalxy 0 10);
  assert_equal [] IntCpmf.(create_random [] [1] 0 |> bindings);
  assert_equal [] IntCpmf.(create_random [1] [] 0 |> bindings);
  assert_equal [] IntCpmf.(fit [] |> bindings)

let series =
  "CPMF and PMF tests" >::: [
      "pmf tests" >:: pmf_tests
    ; "cpmf tests" >:: cpmf_tests
  ]