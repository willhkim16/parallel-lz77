(* The interface between the factorizer in lz77.sml and the programs that use it: the checks
 * (make check-...) and the timing program (build/main). Both refer only to the names here.
 *
 * Each value is one stage of the pipeline, with a fixed type. A stage that is not implemented
 * is bound to `not_yet`, which raises NotConnected when called, so every program builds before
 * the pipeline is complete. Where a function in lz77.sml has a different shape from the type
 * given here, the conversion belongs in this file.
 *
 * "None" is ~1 throughout. *)
structure Connect =
struct
  exception NotConnected of string
  fun not_yet what _ = raise NotConnected what

  (* The text -> its positions, ordered by the suffixes that start there. Reused code. *)
  val suffix_array: string -> int Seq.t = SuffixArray.make

  (* values -> (above, below): for every row, the nearest smaller value above it and the
   * nearest smaller value below it. One pass down and one pass up. *)
  val nearest_smaller: int Seq.t -> int Seq.t * int Seq.t =
    nearest_smaller_values

  (* The sequential factorizer: the text -> its greedy factors. *)
  val factorize_seq: Word8Vector.vector -> factor Seq.t = factorize_seq

  (* The same answers as nearest_smaller, computed without the chain. *)
  val nearest_smaller_par: int Seq.t -> int Seq.t * int Seq.t =
    nearest_smaller_values_par

  (* The text -> (lengths, starts): for every position, the length of its longest earlier
   * match and a position where that match starts. The start means nothing when the
   * length is 0. *)
  val longest_match: Word8Vector.vector -> int Seq.t * int Seq.t =
    longest_match_par

  (* The same answers, measured block by block. The block size comes first. *)
  val longest_match_blocks: int -> Word8Vector.vector -> int Seq.t * int Seq.t =
    longest_match_blocks_par

  (* (text, lengths, starts) -> the greedy factors, by walking from position 0. *)
  val parse_walk: Word8Vector.vector * int Seq.t * int Seq.t -> factor Seq.t =
    fn (text, lengths, starts) => parse_walk text (lengths, starts)

  (* The same factors, by pointer jumping. *)
  val parse_jump: Word8Vector.vector * int Seq.t * int Seq.t -> factor Seq.t =
    fn (text, lengths, starts) => parse_jump text (lengths, starts)

  (* The same factors, by pointer jumping over samples. The sample spacing comes first. *)
  val
    parse_sample: int
                  -> Word8Vector.vector * int Seq.t * int Seq.t
                  -> factor Seq.t = fn spacing => fn (text, lengths, starts) =>
                    parse_sample spacing text (lengths, starts)

  (* The whole parallel factorizer, for build/main -impl par. *)
  val factorize_par: Word8Vector.vector -> factor Seq.t = factorize_par

  (* The parallel factorizer with its tunable parts chosen by the caller, for build/main
   * -impl par-walk, par-jump and par-sample-K. First the block size of the longest match
   * stage, then the name the timing output gives the last stage, then the parse to run
   * there: one of the three above. *)
  val
    factorize_par_with: int
                        -> string
                        -> (Word8Vector.vector * int Seq.t * int Seq.t -> factor Seq.t)
                        -> Word8Vector.vector
                        -> factor Seq.t =
    fn block_size => fn name => fn parse =>
      factorize_par_with block_size name (fn text => fn (lengths, starts) =>
        parse (text, lengths, starts))
end
