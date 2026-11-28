# AGENTS.md

This file provides guidance to coding agents (Claude Code, Codex, etc.) when working with code in this repository.

## Overview

`popcount` is a Ruby gem wrapping a C extension that counts set bits (population count) in the bytes of a Ruby String. Nearly all logic lives in `ext/popcount/popcount.c`; the Ruby side is a thin loader. Supported Ruby: `>= 3.3`.

## Commands

```sh
bundle install
bundle exec rake                 # clobber, compile, spec (the default task)
bundle exec rake compile         # build the extension into lib/popcount/popcount.{bundle,so}
bundle exec rspec                                   # all specs (requires a prior `rake compile`)
bundle exec rspec spec/string/popcount_spec.rb:11   # single example by line
bundle exec rake bench           # compare popcount with popcount_table
bundle exec rspec -e "counts the bits of"          # examples by name
```

The extension is built by rake-compiler under `tmp/` and copied to `lib/popcount/`; both are git-ignored. `rake clobber` removes them. `rake build` / `rake install` / `rake release` come from `bundler/gem_tasks`, and `build` depends on `compile`.

Lint and formatting (run before committing; the hk pre-commit hook does this automatically once `hk install --mise` has been run):

```sh
mise install                     # Ruby, hk, jactionlint, clang-format, gitleaks, typos, pkl (versions pinned in mise.toml)
mise exec -- hk check --all      # all shared steps in hk.pkl (lint, format, secrets, spelling, file hygiene)
mise exec -- hk fix --all        # apply fixes
```

- RuboCop and its plugins are managed by Bundler (`Gemfile`), not mise; `hk.pkl` runs them with `bundle exec`. Config is in `.rubocop.yml` (RuboCop defaults plus `TargetRubyVersion: 3.3` and `NewCops: enable`).
- Hooks: `pre-commit` runs the shared steps on staged files, scans only the staged changes with gitleaks, and refuses commits on `master` (`no_commit_to_branch`). `commit-msg` enforces Conventional Commits. `no_commit_to_branch` is deliberately not a shared step, so `hk check --all` still passes on `master` in CI.
- `.editorconfig` sets UTF-8, LF, 2-space indentation, a final newline and no trailing whitespace for every file, matching RuboCop, clang-format (LLVM) and the hk file hygiene checks.
- C code is formatted with clang-format (`.clang-format`, LLVM style). clang-format comes from mise's conda backend, so no Python is needed.
- CI (`.github/workflows/ci.yml`) runs `bundle exec rake` on {ubuntu-latest, ubuntu-26.04-arm, macos-latest, windows-latest} × Ruby {3.3, 3.4, 4.0, head}, the same under AddressSanitizer (`asan-release`, `ruby-asan`), and `hk check --all` via mise. It also runs weekly. Actions are pinned to commit SHAs with a version comment; Renovate keeps them up to date (`config:best-practices` also pins newly added actions).
- Renovate (`renovate.json`, `config:best-practices` + `:semanticCommits`, 7-day `minimumReleaseAge`) updates `Gemfile`, `mise.toml` and GitHub Actions, and also the hk version in the `hk.pkl` package URLs via a regex manager. hk in `mise.toml` and `hk.pkl` is grouped into one PR, so keep them at the same version when editing by hand.

### History and roadmap

The two counting algorithms originate from code written in summer 2011 (Ruby 1.9.2 era), which monkey-patched `String#popcount` / `String#popcount_cpu` (see the initial commit `6df06cb`). It was restructured into a `PopCount` class (`PopCount.new(str).count`) and published as 0.0.1 on 2012-06-05/06 with the toolchain of that time (Ruby 1.9.3, Bundler 1.1, RSpec 2). The toolchain was modernized in #3 (current Bundler/RSpec 3/rake-compiler, `ext/popcount/` layout).

1.0.0 restores `String#popcount` and adds `Integer#popcount` (#10, which also fixed the C extension bugs in #4). The remaining work is tracked in GitHub issues: `IO::Buffer#popcount` (#11), hardware popcount dispatch on x86_64 (#7), and deprecation in favor of the built-in `bit_count` on Ruby 4.1+ plus the 1.0.0 release (#6). Check the issues before changing the public API.

## Architecture

- `ext/popcount/popcount.c` defines `String#popcount` / `#popcount_cpu` / `#popcount_table` and the same three on `Integer` (#10).
  - Two byte routines do the counting: `popcount_bytes_table` (256-entry table built with the `B2`/`B4`/`B6` macros) and `popcount_bytes_cpu` (`__builtin_popcountll` on 8-byte words loaded with `memcpy`, tail bytes via the table; falls back to the table without GCC/Clang). `popcount` and `popcount_cpu` share the CPU routine.
  - Strings are counted over their raw bytes. Integers: a Fixnum is copied into 8 bytes; a Bignum's absolute value is packed with `rb_absint_size` + `rb_integer_pack` (public API, no Bignum internals). Negative integers raise `ArgumentError`.
  - `define_popcount` skips (and `rb_warn`s about) methods that are already defined. `Init_popcount` is `RUBY_FUNC_EXPORTED` because the extension is built with `-fvisibility=hidden`, and it declares the extension Ractor-safe.
- `ext/popcount/extconf.rb` calls `create_makefile("popcount/popcount")`, so the extension is loaded as `popcount/popcount` from `lib/`. With `POPCOUNT_WERROR` set (CI does this), warnings are errors; Ruby's default `warnflags` already include `-Wall -Wextra`.
- `lib/popcount.rb` only requires `popcount/version` and the extension. `PopCount` is a module holding `VERSION`; the 0.0.1 `PopCount.new(str).count` API was removed in 1.0.0.
- Specs compare every method with a pure-Ruby reference (`unpack1("B*").count("1")`, `to_s(2).count("1")`). `spec/support/ruby_process.rb` runs code in a subprocess for once-per-process behavior (load-time warnings).
- `bench/popcount.rb` (`bundle exec rake bench`) compares `popcount` with `popcount_table` and prints a Markdown table.
- `popcount.gemspec` registers `ext/popcount/extconf.rb` as the gem's extension and builds the file list from `git ls-files` (excluding specs and repo-only files such as `AGENTS.md`), so only committed files are packaged.
