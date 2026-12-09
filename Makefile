MPL = mpl
FLAGS = -default-type int64 -default-type word64
SRC = lz77.sml stage.sml connect.sml suffix-array/PrefixDoubling.sml suffix-array/SuffixArray.sml

# the timing program: ./build/main FILE [-impl fast|par|brute|sa] [-expect FACTORS] [-repeat N]
build/main: main.mlb main.sml $(SRC)
	mkdir -p build
	$(MPL) $(FLAGS) -output build/main main.mlb

build/demo: demo.mlb demo.sml lz77.sml
	mkdir -p build
	$(MPL) $(FLAGS) -output build/demo demo.mlb

demo: build/demo
	./build/demo

lib:
	smlpkg sync

.PHONY: lib demo
