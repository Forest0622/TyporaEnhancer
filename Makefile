CC = clang
CFLAGS = -dynamiclib -arch arm64 -framework Foundation -framework AppKit -framework WebKit -fno-objc-arc
SRC = src/hook.m
OUT = dist/hook.dylib

.PHONY: all clean

all: $(OUT)

$(OUT): $(SRC)
	mkdir -p dist
	$(CC) $(CFLAGS) -o $(OUT) $(SRC)
	codesign --force --sign - $(OUT)
	@echo "✓ Built $(OUT)"
	@ls -lh $(OUT)

clean:
	rm -rf dist/
