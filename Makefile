CC = clang
CFLAGS = -dynamiclib -arch arm64 -framework Foundation -framework AppKit -framework WebKit -fno-objc-arc
SRC = src/typora_enhancer.m
OUT = dist/typora_enhancer.dylib

.PHONY: all clean install sign

all: $(OUT)

$(OUT): $(SRC)
	mkdir -p dist
	$(CC) $(CFLAGS) -o $(OUT) $(SRC)
	codesign --force --sign - $(OUT)
	@echo "✓ Built $(OUT)"
	@ls -lh $(OUT)

clean:
	rm -rf dist/

install: all
	@bash install.sh
