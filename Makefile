MPL = mpl

build/main: main.mlb main.sml
		mkdir -p build
		$(MPL) -default-type int64 -default-type word64 -output build/main main.mlb

lib:
		smlpkg sync

.PHONY: lib