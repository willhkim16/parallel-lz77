(* The project's entry point to the suffix array.
 *
 * The sorting is Parallel ML Bench's prefix-doubling suffix array (PrefixDoubling.sml in this
 * folder, reused). This wrapper only covers two cases that code gets wrong. Both were found by
 * testing it against a brute-force sort; see README.md in this folder.
 *
 *   1. Inputs shorter than 4 bytes: it raises Div. They are sorted directly here.
 *   2. Inputs that end in two or more zero bytes: it pads the end of the input with zero bytes, so
 *      the suffixes inside that final run of zeros tie and come out in the wrong order. Those
 *      suffixes are the smallest ones, shortest first, so their rows are rewritten here.
 *
 * make s  returns the positions 0 .. n-1 of s, ordered by the suffixes that start there.
 *)
structure SuffixArray :>
sig
  val make: string -> int Seq.t
end =
struct

  (* Is the suffix at i smaller than the suffix at j? Direct comparison, used only for tiny inputs. *)
  fun suffix_less s (i, j) =
    String.compare (String.extract (s, i, NONE), String.extract (s, j, NONE))
    = LESS

  (* Insertion sort of the positions, for inputs shorter than 4 bytes. *)
  fun tiny s =
    let
      fun insert (x, []) = [x]
        | insert (x, y :: ys) =
            if suffix_less s (x, y) then x :: y :: ys else y :: insert (x, ys)
    in
      Seq.fromList (List.foldl insert []
        (List.tabulate (String.size s, fn i => i)))
    end

  (* How many zero bytes the input ends with. *)
  fun trailing_zeros s =
    let
      val n = String.size s
      fun count k =
        if k < n andalso String.sub (s, n - 1 - k) = Char.minChar then
          count (k + 1)
        else
          k
    in
      count 0
    end

  fun make s =
    let
      val n = String.size s
    in
      if n < 4 then
        tiny s
      else
        let
          val sa = PrefixDoublingSuffixArray.makeSuffixArray s
          val z = trailing_zeros s
        in
          if z < 2 then
            sa
          else
            let
              (* The z suffixes inside the final run of zeros must already hold rows 0 .. z-1, in
               * some order. Check that before rewriting, so a surprise fails loudly. *)
              val in_run =
                SeqBasis.reduce 4096 (fn (a, b) => a andalso b) true (0, z)
                  (fn r => Seq.nth sa r >= n - z)
              val () =
                if in_run then
                  ()
                else
                  raise Fail
                    "SuffixArray.make: unexpected order in the final run of zero bytes"
              (* Shortest first: row r holds position n - 1 - r. *)
              val () = ForkJoin.parfor 4096 (0, z) (fn r =>
                ArraySlice.update (sa, r, n - 1 - r))
            in
              sa
            end
        end
    end

end
