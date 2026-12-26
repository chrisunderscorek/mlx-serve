class MlxServeChris < Formula
  desc "Apple Silicon preview of MLX-Serve with source revision in the CLI"
  homepage "https://github.com/chrisunderscorek/mlx-serve"
  url "https://github.com/chrisunderscorek/mlx-serve/releases/download/chris-26.12.6-20261226.1/mlx-serve-chris-26.12.6-chris.20261226.1-arm64.tar.gz"
  version "26.12.6-chris.20261226.1"
  sha256 "ea692732c6251f46e4057d662be36cb0ebb7b6c51ff9cb30230469fa862ce8e7"
  license "MIT"

  depends_on arch: :arm64
  depends_on macos: :tahoe

  def install
    # The CLI resolves its MLX and llama libraries relative to the executable.
    libexec.install "mlx-serve", "lib"
    bin.install_symlink libexec/"mlx-serve" => "mlx-serve-chris"
    doc.install "LICENSE", "LICENSE-APACHE-2.0", "NOTICE"
  end

  test do
    assert_path_exists libexec/"lib/mlx.metallib"
    assert_match "mlx-serve 26.12.6 (source 1690298a660f) (fast)",
                 shell_output("#{bin}/mlx-serve-chris --version")
  end
end
