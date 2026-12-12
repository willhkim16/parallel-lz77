fun build_min_tree_helper (current_level: int Seq.t) (acc: int Seq.t Seq.t) :
  int Seq.t Seq.t =
  if Seq.length current_level > 1 then
    let
      val n = (Seq.length current_level) div 2
      val next_level =
        Seq.tabulate
          (fn i =>
             let
               val a = Seq.nth current_level (i * 2)
               val b = Seq.nth current_level (i * 2 + 1)
             in
               Int.min (a, b)
             end) n
    in
      build_min_tree_helper next_level
        (Seq.append (acc, Seq.singleton next_level))
    end
  else
    acc

fun build_min_tree (rows: int Seq.t) : int Seq.t Seq.t =
  let
    val rlen = Seq.length rows
    val padded_length = Util.boundPow2 rlen
    val current_level =
      Seq.tabulate
        (fn i => if i < rlen then Seq.nth rows i else valOf Int.maxInt)
        padded_length
  in
    build_min_tree_helper current_level (Seq.singleton current_level)
  end
