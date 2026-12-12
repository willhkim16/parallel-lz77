(* The small runs that used to sit at the bottom of main.sml: `make demo`. *)

val test_input = Byte.stringToBytes "abracadabra"
(*
val _ = print (Byte.bytesToString (decode (Seq.fromList abracadabra)) ^ "\n")
val _ = print
  (Byte.bytesToString (decode (Seq.fromList [Lit 0wx61, Copy (3, 1)])) ^ "\n")


val _ = print (Int.toString (match_length test_input 3 0) ^ "\n")
val _ = print (Int.toString (match_length test_input 7 0) ^ "\n")
*)

val _ = print_factors (Benchmark.run "factorize" (fn _ => factorize_brute test_input))

val _ = roundtrip "abracadabra"
val _ = roundtrip "aaaa"
val _ = roundtrip ""

val suff_array = Seq.fromList [10, 7, 0, 3, 5, 8, 1, 4, 6, 9, 2]
val (above, below) = nearest_smaller_values suff_array
val _ = print ("above: " ^ Seq.toString Int.toString above ^ "\n")
val _ = print ("below: " ^ Seq.toString Int.toString below ^ "\n")

val by_pos = sort_candidates_by_position suff_array (above, below)
val _ = print ("above by position: " ^ Seq.toString Int.toString (Seq.map #1 by_pos) ^ "\n")
val _ = print ("below by position: " ^ Seq.toString Int.toString (Seq.map #2 by_pos) ^ "\n")

val _ = print_factors (Seq.toList (factorize_seq test_input))

(* Print a tree of minimums with the top level first and every node centered over the
 * rows it covers. Level 0 is the rows themselves, and padding prints as "-". *)
fun print_min_tree (tree: int Seq.t Seq.t) : unit =
  let
    val inf = valOf Int.maxInt
    fun show x = if x = inf then "-" else Int.toString x
    val levels = List.map Seq.toList (Seq.toList tree)
    val widest =
      List.foldl Int.max 1 (List.map (String.size o show) (List.concat levels))
    val cell = widest + 1
    fun center width s =
      let val left = (width - String.size s) div 2
      in StringCvt.padRight #" " width (StringCvt.padLeft #" " (left + String.size s) s)
      end
    fun line (k, level) =
      "level " ^ Int.toString k ^ " |"
      ^ String.concat (List.map (center (cell * Util.pow2 k) o show) level) ^ "\n"
    val numbered =
      ListPair.zip (List.tabulate (List.length levels, fn k => k), levels)
  in
    List.app (print o line) (List.rev numbered)
  end

val tree = build_min_tree suff_array
val _ = print_min_tree tree

val (above, below) = nearest_smaller_values_par suff_array
val _ = print ("below: " ^ Seq.toString Int.toString below ^ "\n")
