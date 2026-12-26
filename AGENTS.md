# Vigilia

Level: Installed by others

Read [CONTRIBUTING.md](CONTRIBUTING.md) before changing this repository.

Use `KofTwentyTwo/standards` on `main` at `~/.local/share/standards`. For a fresh copy, run `git clone --depth 1 --branch main git@git.kof22.com:KofTwentyTwo/standards.git ../kof-standards` in bash.
Read `CORE.md`, `practice/agents.md`, `code/README.md` and `practice/changes.md`. For the files you change, see `code/cpp.md`, `code/csharp.md`, `code/rust.md`, `code/shell.md`, `code/swift.md`.

## Commands

Run the .NET command on Windows.

```bash
(cd daemon && cargo fmt --check && cargo test)
dotnet build windows/Vigilia.slnx -c Release -p:Platform=x64
```

## Map

`daemon/` serves the fleet data. `protocol/` defines the contract used by `windows/` and `macos/`.

## Traps

Keep both renderers compatible with the daemon. Use sample data and test HDR behavior on the target display.

## Differences

None.
