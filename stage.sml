(* Time one stage of a factorizer:
 *
 *   val sa = Stage.run "suffix array" (fn () => SuffixArray.make text)
 *
 * It returns what the function returns and prints one line, "stage <name> <seconds>s",
 * which the timing scripts read. The checks set `quiet` so that hundreds of small runs do not
 * each print their stages. *)
structure Stage =
struct
  val quiet = ref false

  fun run (name: string) (f: unit -> 'a) : 'a =
    let
      val (result, tm) = Util.getTime f
    in
      if !quiet then () else print ("stage " ^ name ^ " " ^ Time.fmt 4 tm ^ "s\n");
      result
    end
end
