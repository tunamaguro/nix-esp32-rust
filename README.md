# nix-esp32-rust

ESP32 系チップ向けに、[esp-hal](https://github.com/esp-rs/esp-hal) を使ったベアメタル（`no_std`）の Rust ファームウェアを開発するためのテンプレートである。ツールチェインと周辺ツールはすべて Nix で用意するので、`espup`、`rustup`、`export-esp.sh` は使わない。

このテンプレートには次のものが含まれる。

- Xtensa（ESP32 / ESP32-S2 / ESP32-S3）と RISC-V（ESP32-C2 / C3 / C5 / C6 / C61 / H2 / P4）向けのツールチェイン
- [crane](https://github.com/ipetkov/crane) によるファームウェアのビルドと、書き込み用イメージの生成
- [espflash](https://github.com/esp-rs/espflash) による書き込みとシリアルモニタ
- `nix flake check` で実行するビルド、clippy、cargo-audit、cargo-deny、フォーマットの検査

リポジトリ内のプロジェクトは、ESP32-PICO-V3-02（Flash 8MB）を載せたボード向けの **ESP32** 用プロジェクトで、500ms ごとにシリアルへ `Hello world!` を出力する。別のチップで使う場合は「[別のチップに切り替える手順](#%E5%88%A5%E3%81%AE%E3%83%81%E3%83%83%E3%83%97%E3%81%AB%E5%88%87%E3%82%8A%E6%9B%BF%E3%81%88%E3%82%8B%E6%89%8B%E9%A0%86)」に従う。

## 必要なもの

- flakes を有効にした [Nix](https://nixos.org/download/)
- [direnv](https://direnv.net/)（任意。`.envrc` が開発シェルを読み込む）

## 使い方

| 作業 | コマンド |
| --- | --- |
| 開発シェルに入る | `nix develop`（direnv を使う場合はリポジトリに `cd` するだけでよい） |
| 開発中にビルド・書き込み・モニタをまとめて行う | 開発シェル内で `cargo run --release` |
| ファームウェアをビルドする | `nix build` |
| `nix build` の成果物を書き込んでモニタする | `nix run .#flash`（ポートを指定する場合は `-- --port /dev/ttyACM0` を付ける） |
| すべての検査を実行する | `nix flake check` |
| すべてのファイルを整形する | `nix fmt` |

`nix build` は ELF とマージ済みイメージの二つを出力する。マージ済みイメージは、ブートローダ、パーティションテーブル、アプリケーションを一つにまとめたファイルで、Flash のオフセット `0x0` に書き込めばそのまま起動する。

- `result/bin/<名前>`：ELF。`espflash flash` やデバッガに渡す
- `result/<名前>.bin`：マージ済みイメージ。`espflash write-bin 0x0 result/<名前>.bin` のように書き込む

Flash のサイズなどの書き込み設定は `espflash.toml` に置いている。`cargo run`、`nix run .#flash`、`nix build` の三つがこのファイルを読むので、設定を変える場所は一か所で済む。ただし espflash は `espflash.toml` を実行したディレクトリ、その親ディレクトリの順に探し、どちらにもなければグローバルの設定（Linux では `~/.config/espflash/espflash.toml`）を使う。サブディレクトリなどから実行するとこのファイルが読まれないので、`cargo run` と `nix run .#flash` はリポジトリのルートで実行する。

> [!TIP]
> ボードに最初から書き込まれているファームウェアは、上書きすると元に戻せない。残しておく場合は、最初の書き込みの前にバックアップを取る。Flash が 4MB なら `espflash read-flash 0 0x400000 factory-backup.bin` で読み出し、`espflash write-bin 0x0 factory-backup.bin` で書き戻せる。

## flake の出力

| 出力 | 内容 |
| --- | --- |
| `packages.default` / `release` | release プロファイルでビルドしたファームウェア |
| `packages.debug` | dev プロファイルでビルドしたファームウェア |
| `devShells.default` | 現在のターゲット向けのツールチェイン、espflash、rust-analyzer、cargo-audit、cargo-deny |
| `devShells.llvm` | `default` に Espressif の LLVM（libclang）を加え、`LIBCLANG_PATH` を設定したシェル。bindgen を使うクレート向け |
| `apps.flash` | ファームウェアを `espflash flash --monitor` で書き込み、シリアル出力を表示する |
| `apps.update-esp-sources` | Xtensa 向けツールチェインのバージョンを更新する（「[更新の方法](#%E6%9B%B4%E6%96%B0%E3%81%AE%E6%96%B9%E6%B3%95)」を参照） |

## ツールチェインの選ばれ方

使うツールチェインは、`.cargo/config.toml` のターゲットで決まる。

| ターゲット | Rust | リンカ | `core` / `alloc` |
| --- | --- | --- | --- |
| `xtensa-*` | Espressif のフォーク | Espressif の GCC | `-Z build-std` でビルドする |
| `riscv32*` | `rust-toolchain.toml` が指定する公式の Rust（[rust-overlay](https://github.com/oxalica/rust-overlay) で取得） | rustc に同梱の rust-lld | ターゲット向けのビルド済みのものを使う |

一方、イメージの生成と書き込みで espflash に渡すチップ名は、`Cargo.toml` にある esp-hal のチップ feature（`esp32`、`esp32c6` など）から取る。チップ名をターゲットから取らないのは、RISC-V のターゲット名（`riscv32imac-unknown-none-elf` など）にチップ名が含まれないからである。

Xtensa 向けのツールチェインには、Espressif が GitHub で配布しているビルド済みのファイルを使う。`espup install` がダウンロードするものと同じファイルである。配布物のバイナリは `/lib64` の動的リンカなど一般的な Linux のパスを前提にしており、NixOS にはそのパスがない。そこで Linux では autoPatchelf でそれらの参照を Nix ストア内のライブラリに書き換え、NixOS でも動くようにしている。

## 別のチップに切り替える手順

このテンプレートは一度に一つのチップだけを対象にする。チップを変えるときに `.cargo/config.toml` のターゲットだけを書き換えても足りないのは、チップごとに `main.rs` で予約するピン、`build.rs`、rustflags、ツールチェインの指定が異なるからである。そのため、[esp-generate](https://github.com/esp-rs/esp-generate) が対象のチップ向けに生成したファイルで置き換える。

1. 対象のチップ向けにプロジェクトを生成する。ESP32-C6 なら次のようにする。

   ```sh
   nix run nixpkgs#esp-generate -- --headless -o esp32c6 -o alloc -o log my-app
   ```

   指定できるチップ、モジュール、その他のオプションは `nix run nixpkgs#esp-generate -- list-options` で確認できる。

1. このリポジトリの `Cargo.toml`、`rust-toolchain.toml`、`.cargo/config.toml`、`.cargo/esp-config.toml`、`build.rs`、`.clippy.toml`、`src/` を、生成されたものに置き換える。flake は git が追跡しているファイルしか読まないので、置き換えで新しく増えたファイルは `git add` しておく。

1. `Cargo.toml` の `[package]` に `license = "MIT OR Apache-2.0"`（または使うライセンス）を追加する。生成された `Cargo.toml` にはこの項目がなく、cargo-deny の検査はライセンスのないクレートをエラーにする。

1. `espflash.toml` の Flash サイズをボードに合わせる。

1. ロックファイルを作り直し、整形と検査を実行する。

   ```sh
   nix develop -c cargo generate-lockfile
   nix fmt
   nix flake check
   ```

   `Cargo.lock` を削除していると、flake の評価が `Cargo.lock` を読めずに失敗するので、`nix develop` も使えない。その場合は、評価に `Cargo.lock` を必要としない `nix shell .#rust-xtensa -c cargo generate-lockfile` でロックファイルを作る。

`nix/` 以下は変更しなくてよい。実機では ESP32（M5StickC Plus2）と ESP32-C6（Seeed Studio XIAO ESP32C6）で動作を確認した。ESP32-C3 はビルドまで確認した。

## 更新の方法

- クレート：`cargo update` で更新する。Dependabot も `Cargo.lock` の更新を PR として作成する。

- RISC-V 向けの Rust：`rust-toolchain.toml` を書き換えるか、`nix flake update rust-overlay` で、指定しているチャンネルの最新リリースに更新する。

- Xtensa 向けのツールチェイン（Rust のフォーク、GCC、LLVM）：`nix run .#update-esp-sources` が `nix/esp/sources.json` と `nix/esp/std-Cargo.lock` を書き換える。引数を省くと、最新の espup で `espup install` を実行したときと同じバージョンを選ぶ。別のバージョンに固定する場合は、Rust のフォーク、GCC、LLVM の順に引数で指定する。既定のままにする引数には空文字列を渡す。

  ```sh
  nix run .#update-esp-sources -- 1.100.0.0                  # Rust のフォーク
  nix run .#update-esp-sources -- "" 16.1.0_20260609         # GCC
  nix run .#update-esp-sources -- "" "" 21.1.3_20260408      # LLVM
  ```

  GitHub API の回数制限を避けるには、`GITHUB_TOKEN` を設定して実行する。

- nixpkgs から取得しているもの（espflash など）：`nix flake update` で更新する。
