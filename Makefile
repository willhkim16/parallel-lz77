MPL = mpl
FLAGS = -default-type int64 -default-type word64

build/demo: demo.mlb demo.sml lz77.sml
	mkdir -p build
	$(MPL) $(FLAGS) -output build/demo demo.mlb

demo: build/demo
	./build/demo

lib:
	smlpkg sync

.PHONY: lib demo
