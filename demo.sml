(* The small runs that used to sit at the bottom of main.sml: `make demo`. *)

val test_input = Byte.stringToBytes "abracadabra"
(*
val _ = print (Byte.bytesToString (decode (Seq.fromList abracadabra)) ^ "\n")
val _ = print
  (Byte.bytesToString (decode (Seq.fromList [Lit 0wx61, Copy (3, 1)])) ^ "\n")


val _ = print (Int.toString (match_length test_input 3 0) ^ "\n")
val _ = print (Int.toString (match_length test_input 7 0) ^ "\n")
*)

val _ = print_factors (Benchmark.run "factorize" (fn _ => factorize test_input))

val _ = roundtrip "abracadabra"
val _ = roundtrip "aaaa"
val _ = roundtrip ""
