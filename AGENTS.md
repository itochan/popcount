# AGENTS.md

This file provides guidance to coding agents (Claude Code, Codex, etc.) when working with code in this repository.

## Overview

`popcount` is a Ruby gem wrapping a C extension that adds population count (number of set bits) to `String` (raw bytes), `Integer` and `IO::Buffer`. Nearly all logic lives in `ext/popcount/popcount.c`; the Ruby side is a thin loader. Supported Ruby: `>= 3.3`.

## Commands

```sh
bundle install
bundle exec rake                 # clobber, compile, spec (the default task)
bundle exec rake compile         # build the extension into lib/popcount/popcount.{bundle,so}
bundle exec rspec                                   # all specs (requires a prior `rake compile`)
bundle exec rspec spec/string_spec.rb:14           # examples defined at a line (one per method)
bundle exec rspec -e "counts the bits of"          # examples by name
bundle exec rake bench           # compare popcount with popcount_table
bundle exec rake clobber compile spec -- --enable-werror   # what CI runs: compiler warnings are errors
```

The extension is built by rake-compiler under `tmp/` and copied to `lib/popcount/`; both are git-ignored. `rake clobber` removes them. `rake compile` reruns `extconf.rb` only when it changes, so after updating ruby-head run `rake clobber` first, or the build keeps the old `BUILTIN_<CLASS>_BIT_COUNT` values. `rake build` / `rake install` / `rake release` come from `bundler/gem_tasks`, and `build` depends on `compile`.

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
- CI (`.github/workflows/ci.yml`) runs `bundle exec rake clobber compile spec -- --enable-werror` (without `--enable-werror` on ruby-head and `ruby-asan`) on {ubuntu-latest, ubuntu-26.04-arm, macos-latest, windows-latest} × Ruby {3.3, 3.4, 4.0, head}, the same under AddressSanitizer (`asan-release`, `ruby-asan`), and `hk check --all` via mise. On x86_64 runners (test and ASan jobs) the specs run a second time with `POPCOUNT_DISABLE_POPCNT=1`; the first run sets `POPCOUNT_EXPECT_POPCNT=1` so `spec/pop_count_spec.rb` checks that POPCNT is chosen. The Ruby 4.0 test jobs (except macOS) write `bench/popcount.rb` results to the job summary. It also runs weekly. Actions are pinned to commit SHAs with a version comment; Renovate keeps them up to date (`config:best-practices` also pins newly added actions).
- Releases (#30): `.github/workflows/release.yml` runs when `lib/popcount/version.rb` changes on `master` (or by `workflow_dispatch` on `master`). Versions before 1.0.0 (0.0.1 was pushed by hand) are skipped. In the `release` environment it creates the annotated `vX.Y.Z` tag ("Version X.Y.Z", like `rake release`) through the API, so that `rubygems/release-gem` (`rake release`) skips its git push (which also pushes `master` and fails once `master` has moved on) and only pushes to RubyGems.org via Trusted Publishing with a Sigstore attestation. It then attests `pkg/popcount-X.Y.Z.gem` with `actions/attest`, creates the GitHub Release as a draft, attaches the `.gem` and publishes it (immutable releases accept no assets after publication), and on every run checks all attestations with `gh attestation verify` / `gh release verify` / `gh release verify-asset`. Steps already done (gem on RubyGems.org, published Release) are skipped, so a failed run can be re-run; once the gem is pushed, the published `.gem` is fetched instead of rebuilt. While anything is left to publish, an existing tag must point to the run's commit (and a published gem must have a tag), so finish a release by re-running its original run, not by `workflow_dispatch` from a later `master`; otherwise the provenance would name the wrong commit. A failed status check (other than "not found") stops the run. It depends on one-time settings outside the repository: the Trusted Publisher on RubyGems.org (workflow `release.yml`, environment `release`), the `release` environment, and immutable releases. Do not release with `rake release` by hand.
- Renovate (`renovate.json`, `config:best-practices` + `:semanticCommits`, 7-day `minimumReleaseAge`) updates `Gemfile`, `mise.toml` and GitHub Actions, and also the hk version in the `hk.pkl` package URLs via a regex manager. hk in `mise.toml` and `hk.pkl` is grouped into one PR, so keep them at the same version when editing by hand.

### History and roadmap

The two counting algorithms originate from code written in summer 2011 (Ruby 1.9.2 era), which monkey-patched `String#popcount` / `String#popcount_cpu` (see the initial commit `6df06cb`). It was restructured into a `PopCount` class (`PopCount.new(str).count`) and published as 0.0.1 on 2012-06-05/06 with the toolchain of that time (Ruby 1.9.3, Bundler 1.1, RSpec 2). The toolchain was modernized in #3 (current Bundler/RSpec 3/rake-compiler, `ext/popcount/` layout).

#10 restored `String#popcount` and added `Integer#popcount` (also fixing the C extension bugs in #4); #11 added `IO::Buffer#popcount`; #7 added POPCNT dispatch on x86; #6 deprecates the methods on Ruby 4.1+, where the built-in `bit_count` replaces them. The version is bumped only in the release PR. Check the issues before changing the public API.

## Architecture

- `ext/popcount/popcount.c` defines `String#popcount` / `#popcount_cpu` / `#popcount_table` and the same three on `Integer` (#10) and `IO::Buffer` (#11), registered per class with `define_popcounts`. RDoc cannot see methods defined that way, so an `#if 0` block at the end of `Init_popcount` lists them with literal `rb_define_method` / `rb_define_alias` calls for it (#37); `spec/pop_count_spec.rb` checks that it matches, so update it with any new method or receiver class. On Ruby 4.1+ (built-in `bit_count`) they are deprecated (#6, `warn_if_superseded`); see README. `extconf.rb` checks per class whether the Ruby being built for has `bit_count` and passes `BUILTIN_<CLASS>_BIT_COUNT`, so a `bit_count` added by application code never counts (#22). Everything funnels into two byte-counting routines (lookup table and compiler builtin), so a new receiver type only needs to produce bytes. On x86 the builtin routine also has a POPCNT variant chosen at load time (#7); see README and the source comments. Use only the public C API (no Bignum internals); existing methods of the same name are left alone with a warning. Implementation details are commented in the source.
- `ext/popcount/extconf.rb` calls `create_makefile("popcount/popcount")`, so the extension is loaded as `popcount/popcount` from `lib/`. `--enable-werror` (passed after `--` to rake or `gem install`) makes warnings errors; Ruby's default `warnflags` already include `-Wall -Wextra`.
- `lib/popcount.rb` only requires `popcount/version` and the extension. `PopCount` is a module holding `VERSION` and the extension's `CPU_IMPLEMENTATION` (#7); the 0.0.1 `PopCount.new(str).count` API was removed (#10).
- Specs compare every method with a pure-Ruby reference (`unpack1("B*").count("1")`, `to_s(2).count("1")`). `spec/pop_count_use_cases_spec.rb` covers real-world uses (Hamming distance, bitmaps, netmasks, mapped files, Ractors) against answers known without counting bits. Load-time behavior (already-defined methods, deprecation) is checked in a subprocess via `run_ruby` in `spec_helper.rb`; the deprecation warnings themselves can only be checked on a Ruby with a real `bit_count` (ruby-head in CI). Where a real `bit_count` exists (ruby-head in CI), each class's spec also checks that `popcount` agrees with it.
- `bench/popcount.rb` (`bundle exec rake bench`) compares `popcount` with `popcount_table` and prints a Markdown table.
- `popcount.gemspec` registers `ext/popcount/extconf.rb` as the gem's extension and builds the file list from `git ls-files` (excluding specs and repo-only files such as `AGENTS.md`), so only committed files are packaged.
