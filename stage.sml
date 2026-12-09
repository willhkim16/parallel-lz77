(* Time one stage of a factorizer:
 *
 *   val sa = Stage.run "suffix array" (fn () => SuffixArray.make text)
 *
 * It returns what the function returns and prints one line, "stage <name> <seconds>s",
 * which the timing scripts read. *)
structure Stage =
struct
  fun run (name: string) (f: unit -> 'a) : 'a =
    let val (result, tm) = Util.getTime f
    in print ("stage " ^ name ^ " " ^ Time.fmt 4 tm ^ "s\n"); result
    end
end
