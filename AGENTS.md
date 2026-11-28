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
bundle exec rspec spec/popcount_spec.rb:2           # single example by line
bundle exec rspec -e "string popcount"              # single example by name
```

The extension is built by rake-compiler under `tmp/` and copied to `lib/popcount/`; both are git-ignored. `rake clobber` removes them. `rake build` / `rake install` / `rake release` come from `bundler/gem_tasks`, and `build` depends on `compile`.

### History and roadmap

The two counting algorithms originate from code written in summer 2011 (Ruby 1.9.2 era), which monkey-patched `String#popcount` / `String#popcount_cpu` (see the initial commit `6df06cb`). It was restructured into the `PopCount` class and published as 0.0.1 on 2012-06-05/06 with the toolchain of that time (Ruby 1.9.3, Bundler 1.1, RSpec 2). The toolchain was modernized in #3 (current Bundler/RSpec 3/rake-compiler, `ext/popcount/` layout).

The remaining work is tracked in GitHub issues: C extension fixes (#4), CI (#5), the restored `String#popcount` / `Integer#popcount` API (#10) and `IO::Buffer#popcount` (#11), and deprecation in favor of the built-in `bit_count` on Ruby 4.1+ (#6). Check the issues before changing the public API.

## Architecture

- `ext/popcount/popcount.c` defines the `PopCount` class itself (`rb_define_class("PopCount", rb_cObject)` in `Init_popcount`). `initialize(str)` stores the argument in `@value`; both counting methods read `@value` and treat it as a raw byte string.
  - `count` — byte-wise lookup against a 256-entry table.
  - `count_cpu` — casts the string buffer to `long long *` and uses `__builtin_popcountll` 8 bytes at a time. It reads past the end of the string when the byte length is not a multiple of 8, so results are only reliable for lengths that are multiples of 8 (#4).
- `ext/popcount/extconf.rb` calls `create_makefile("popcount/popcount")`, so the extension is loaded as `popcount/popcount` from `lib/`. `lib/popcount.rb` requires `popcount/version` and `popcount/popcount`, then reopens the `PopCount` class (empty).
- `popcount.gemspec` registers `ext/popcount/extconf.rb` as the gem's extension and builds the file list from `git ls-files` (excluding specs and repo-only files such as `AGENTS.md`), so only committed files are packaged.
