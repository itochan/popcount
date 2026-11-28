# AGENTS.md

This file provides guidance to coding agents (Claude Code, Codex, etc.) when working with code in this repository.

## Overview

`popcount` is a Ruby gem (circa 2012) wrapping a C extension that counts set bits (population count) in the bytes of a Ruby String. Nearly all logic lives in `ext/popcount.c`; the Ruby side is a thin loader.

## Commands

The C extension must be compiled in place before anything (including specs) can load the library:

```sh
cd ext && ruby extconf.rb && make      # produces ext/popcount.bundle (macOS) / popcount.so
ruby -Ilib -e 'require "popcount"; p PopCount.new("Ruby").count'   # => 16
```

Build artifacts (`ext/Makefile`, `*.o`, `*.bundle`, `*.bundle.dSYM`) are written into `ext/`; `ext/Makefile` and `*.dSYM` are not in `.gitignore`, so don't commit them. Use `make clean` in `ext/` to remove them.

Tests (RSpec, configured via `.rspec`):

```sh
bundle exec rspec                                   # all specs
bundle exec rspec spec/popcount_spec.rb:4           # single example by line
bundle exec rspec -e "string popcount"              # single example by name
```

The `Rakefile` only loads `bundler/gem_tasks` (`rake build`, `rake install`, `rake release`); there is no `rake spec` task.

### Target environment: written for 2012 Ruby, being modernized

The current code was written on 2012-06-05/06 and assumes the toolchain of that time: Ruby 1.9.3 (latest stable then was 1.9.3-p194), Bundler 1.1.x, RSpec 2.10+ and SimpleCov 0.6.x. The two counting algorithms themselves originate from code written in summer 2011 (Ruby 1.9.2 era), which monkey-patched `String#popcount` / `String#popcount_cpu` (see the initial commit `6df06cb`); it was restructured into the `PopCount` class and packaged as a gem on 2012-06-05/06, so the 2012 toolchain is the baseline. Several things that look broken today are just era-appropriate for that toolchain:

- `source :rubygems` in `Gemfile` (valid in Bundler 1.x; modern Bundler rejects it, so `bundle install` fails on current Ruby).
- `config.treat_symbols_as_metadata_keys_with_true_values` in `spec/spec_helper.rb` and the `.should` syntax in specs (RSpec 2; removed/deprecated in RSpec 3).
- `simplecov` is required in `spec_helper.rb` but `SimpleCov.start` is never called, so no coverage is collected.

The project goal is to modernize it to run on current Ruby/Bundler/RSpec. When changing the toolchain, treat the items above as the migration checklist rather than leaving them for compatibility, and verify the C extension still builds against the current Ruby headers (e.g. it currently warns about `char *` → `unsigned char *` in `count_m`, and `initialize_m` falls off the end without a `return`).

## Architecture

- `ext/popcount.c` defines the `PopCount` class itself (`rb_define_class("PopCount", rb_cObject)` in `Init_popcount`). `initialize(str)` stores the argument in `@value`; both counting methods read `@value` and treat it as a raw byte string.
  - `count` — byte-wise lookup against a 256-entry table.
  - `count_cpu` — casts the string buffer to `long long *` and uses `__builtin_popcountll` 8 bytes at a time. It reads past the end of the string when the byte length is not a multiple of 8, so results are only reliable for lengths that are multiples of 8.
- `lib/popcount.rb` loads the compiled extension via a relative path (`require File.join(File.dirname(__FILE__), "..", "ext", "popcount")`), not via `$LOAD_PATH`. This is why the extension must be built inside `ext/` for both specs and local use. It then reopens the `PopCount` class (empty), and `lib/popcount/version.rb` also opens `PopCount` to define `VERSION`.
- `popcount.gemspec` registers `ext/extconf.rb` as the gem's extension and builds the file list from `git ls-files`, so only committed files are packaged.
