test:
    zig build test --summary all

release:
    zig build -Doptimize=safe

install:
    install -m 755 ./zig-out/bin/lisph /usr/local/bin/
