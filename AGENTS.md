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
bundle exec rspec spec/pop_count_spec.rb:4          # single example by line
bundle exec rspec -e "string popcount"              # single example by name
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

The two counting algorithms originate from code written in summer 2011 (Ruby 1.9.2 era), which monkey-patched `String#popcount` / `String#popcount_cpu` (see the initial commit `6df06cb`). It was restructured into the `PopCount` class and published as 0.0.1 on 2012-06-05/06 with the toolchain of that time (Ruby 1.9.3, Bundler 1.1, RSpec 2). The toolchain was modernized in #3 (current Bundler/RSpec 3/rake-compiler, `ext/popcount/` layout).

The remaining work is tracked in GitHub issues: C extension fixes (#4), CI (#5), the restored `String#popcount` / `Integer#popcount` API (#10) and `IO::Buffer#popcount` (#11), and deprecation in favor of the built-in `bit_count` on Ruby 4.1+ (#6). Check the issues before changing the public API.

## Architecture

- `ext/popcount/popcount.c` defines the `PopCount` class itself (`rb_define_class("PopCount", rb_cObject)` in `Init_popcount`). `initialize(str)` stores the argument in `@value`; both counting methods read `@value` and treat it as a raw byte string.
  - `count` — byte-wise lookup against a 256-entry table.
  - `count_cpu` — casts the string buffer to `long long *` and uses `__builtin_popcountll` 8 bytes at a time. It reads past the end of the string when the byte length is not a multiple of 8, so results are only reliable for lengths that are multiples of 8 (#4).
- `ext/popcount/extconf.rb` calls `create_makefile("popcount/popcount")`, so the extension is loaded as `popcount/popcount` from `lib/`. `lib/popcount.rb` requires `popcount/version` and `popcount/popcount`, then reopens the `PopCount` class (empty).
- `popcount.gemspec` registers `ext/popcount/extconf.rb` as the gem's extension and builds the file list from `git ls-files` (excluding specs and repo-only files such as `AGENTS.md`), so only committed files are packaged.
