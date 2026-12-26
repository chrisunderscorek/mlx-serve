This Apple Silicon CLI preview makes it easier to trace benchmark results to the code that ran them. The startup log and `--version` show the source revision. Tools reading `/props.server_version` receive the numeric release, `26.12.6`.

Built from [1690298a660f](https://github.com/chrisunderscorek/mlx-serve/commit/1690298a660f308dc7c4262dea7f2389138863f6) for macOS 26.2 or later. This fork preview ships the CLI, MLX and llama libraries, Metal shaders, and licenses. It uses ad hoc signing and has no Apple notarization.

### Try the CLI

Download the ARM64 archive and `SHA256SUMS` into the same directory, then run the following commands there.

```sh
grep '  mlx-serve-chris-26.12.6-chris.20261226.1-arm64.tar.gz$' SHA256SUMS | shasum -a 256 -c -
tar -xzf mlx-serve-chris-26.12.6-chris.20261226.1-arm64.tar.gz
./mlx-serve-chris/mlx-serve --version
```

The expected first line is `mlx-serve 26.12.6 (source 1690298a660f) (fast)`. Keep the adjacent `lib` directory with the executable.

### Homebrew

The attached `mlx-serve-chris.rb` is a formula for a local tap. It installs `mlx-serve-chris` alongside the regular `mlx-serve` command.

### Checks

Tested on Apple M5 Max and M4 Max with macOS 27.3.1. On M4 Max the local Homebrew installation loaded its own libraries, detected Metal, and passed three rounds of `/health`, `/props` and `/v1/models` with an empty model directory.
