MPL = mpl
FLAGS = -default-type int64 -default-type word64
SRC = lz77.sml lz77_par.sml stage.sml connect.sml suffix-array/PrefixDoubling.sml suffix-array/SuffixArray.sml
CHECKS = sa nsv seq nsv-par match match-blocks walk jump sample all

# the timing program: ./build/main FILE [-impl IMPL] [-expect FACTORS] [-repeat N]
# IMPL is seq, par, par-walk, par-jump, par-sample-K, brute or sa; see the top of main.sml
build/main: main.mlb main.sml $(SRC)
	mkdir -p build
	$(MPL) $(FLAGS) -output build/main main.mlb

# the checks: make check-nsv, make check-seq, ... or make check-all
build/check: check.mlb test/expected.sml test/check.sml test/run.sml $(SRC)
	mkdir -p build
	$(MPL) $(FLAGS) -output build/check check.mlb

$(addprefix check-,$(CHECKS)): build/check
	./build/check $(@:check-%=%)

# the sequential factorizer on a real file, against the expected factors
# (needs data/cit-100kb.txt, which git ignores; INPUTS.md says how it is made)
check-file: build/main
	./build/main data/cit-100kb.txt -impl seq -expect test/cit-100kb.factors

build/demo: demo.mlb demo.sml lz77.sml lz77_par.sml
	mkdir -p build
	$(MPL) $(FLAGS) -output build/demo demo.mlb

demo: build/demo
	./build/demo

lib:
	smlpkg sync

.PHONY: lib demo check-file $(addprefix check-,$(CHECKS))
