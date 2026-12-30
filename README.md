<div align="center">
  <img src="assets/foundation-icon.svg" width="96" alt="Foundation Lang logo">
  <h1>Setup Foundation</h1>
  <p><strong>Build Foundation projects in GitHub Actions with one step.</strong></p>
</div>

This action installs a [Foundation Lang](https://github.com/mirkobrombin/foundation-lang) SDK on
the runner, checks it against the SHA-256 file published with the release, and puts `foundationc`,
`foundationc-selfhost`, and `foundation-ls` on the `PATH`.

## Usage

```yaml
steps:
  - uses: actions/checkout@v5
  - uses: mirkobrombin/setup-foundation@db0da62f6f1736dac2d40b9d7933f2c608da8cb6
    with:
      foundation-version: 1.x
  - run: foundationc build . -o app
```

The same workflow runs on Linux, macOS, and Windows. On Windows the action also loads the MSVC
developer environment, because `foundationc` links native programs with `cl`.

## Inputs

| Input | Default | Description |
| --- | --- | --- |
| `foundation-version` | `1.x` | An exact version such as `1.0.0`, a release line such as `1.x` or `1.2.x`, or `latest`. |
| `download-base-url` | Foundation Lang releases | Base URL that serves `v<version>/<archive>` and its `.sha256` file, for mirrors. |
| `token` | `github.token` | Token used to list releases when the version is a release line or `latest`. |

## Outputs

| Output | Description |
| --- | --- |
| `foundation-version` | The installed SDK version. |
| `foundation-root` | The SDK directory, also exported as `FOUNDATION_SDK_ROOT`. |
| `cache-hit` | `true` when the SDK was already in the runner tool cache. |

## Runners

| Runner | Archive |
| --- | --- |
| Linux x86_64 | `foundation-<version>-linux-x86_64.tar.gz` |
| Linux arm64 | `foundation-<version>-linux-aarch64.tar.gz` |
| macOS arm64 | `foundation-<version>-macos-aarch64.tar.gz` |
| macOS x86_64 | `foundation-<version>-macos-x86_64.tar.gz` |
| Windows x86_64 | `foundation-<version>-windows-x86_64.zip` |
| Windows arm64 | `foundation-<version>-windows-aarch64.zip` |

Other runners stop with an explicit error. A Windows runner without Visual Studio build tools still
receives the SDK and a warning, because checking and formatting code do not need a linker.

## Guarantees

The archive is installed only when its SHA-256 matches the file published next to it, and the
installed `foundationc version` must report the requested version. Each version is kept in the
runner tool cache, so a self-hosted runner downloads it once.

## License

Setup Foundation is distributed under either the [MIT License](LICENSE-MIT) or the
[Apache License 2.0](LICENSE-APACHE), at your option.
