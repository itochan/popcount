# PopCount

[![CI](https://github.com/itochan/popcount/actions/workflows/ci.yml/badge.svg)](https://github.com/itochan/popcount/actions/workflows/ci.yml)

Population count (the number of set bits) for Ruby's `String`, `Integer` and `IO::Buffer`, implemented as a C extension.

## Installation

Add this line to your application's Gemfile:

    gem 'popcount'

And then execute:

    $ bundle

Or install it yourself as:

    $ gem install popcount

## Usage

```ruby
require "popcount"

"Ruby".popcount       # => 16 (set bits in the bytes of the string)
"あ".popcount         # => 9  (counts bytes, not characters)
255.popcount          # => 8
(2**100 - 1).popcount # => 100 (Bignum works too)
-1.popcount           # ArgumentError: popcount is undefined for negative integers

IO::Buffer.for("Ruby").popcount # => 16 (counts binary data without copying it into a String)
```

Each of these classes gets three methods that always return the same result:

| Method | Implementation |
|---|---|
| `popcount` | 8 bytes at a time with the fastest routine available, chosen at load time (default; see below) |
| `popcount_cpu` | Alias of `popcount` (the 2011 name) |
| `popcount_table` | A 256-entry lookup table, byte by byte |

If another library already defines one of these methods, it is left untouched and a warning is printed when the gem is loaded.

The extension needs GCC or Clang (including RubyInstaller on Windows); with other compilers `popcount` falls back to the lookup table.

On x86, `popcount` uses the POPCNT instruction when the CPU has it; the choice is made when the gem is loaded, so it still runs on CPUs without POPCNT. `PopCount::CPU_IMPLEMENTATION` is a diagnostic name for the routine in use (currently `"popcnt"`, `"builtin"` or `"table"`; more may be added). Setting `POPCOUNT_DISABLE_POPCNT=1` before loading forces the plain builtin.

### Ruby 4.1 and later

Ruby 4.1 adds `String#bit_count`, `Integer#bit_count` and `IO::Buffer#bit_count`, which count the same bits. On those Rubies this gem's methods are deprecated: each one warns once with category `:deprecated` (shown with `-W:deprecated` or `-w`) and still returns its own result. Switch to `bit_count` and drop the gem when you no longer support older Rubies.

```
String#popcount is deprecated; use String#bit_count (built in since Ruby 4.1; the popcount gem is no longer needed)
```

Whether Ruby itself has `bit_count` is checked when the gem is built (installed), so a `bit_count` that another library adds on an older Ruby does not trigger the warning.

```ruby
"Ruby".popcount   # Ruby 3.3 - 4.0 with this gem
"Ruby".bit_count  # Ruby 4.1+, built in
```

### Migrating from 0.0.1

The `PopCount` class API has been removed. `PopCount` is now only a namespace for constants (`PopCount::VERSION` and `PopCount::CPU_IMPLEMENTATION`).

```ruby
PopCount.new("Ruby").count     # 0.0.1; now raises NoMethodError
"Ruby".popcount                # use this instead
```

### Verifying a release

Releases from 1.0.0 on are published by GitHub Actions ([`release.yml`](.github/workflows/release.yml)) and carry three attestations:

- **RubyGems.org:** the gem is pushed with [Trusted Publishing](https://guides.rubygems.org/trusted-publishing/) and has a Sigstore attestation.
- **The `.gem` file:** GitHub build provenance links it to the commit and workflow run that built it.

      $ gem fetch popcount --version 1.0.0
      $ gh attestation verify popcount-1.0.0.gem --repo itochan/popcount

- **The GitHub Release:** releases are immutable, and GitHub signs each release and its `.gem` asset when they are published.

      $ gh release verify v1.0.0 --repo itochan/popcount
      $ gh release verify-asset v1.0.0 popcount-1.0.0.gem --repo itochan/popcount

## Development

Tools are managed with [mise](https://mise.jdx.dev/) (`mise.toml`), and Git hooks and lint with [hk](https://hk.jdx.dev/) (`hk.pkl`).

    $ mise install            # Ruby, hk and the linters (see mise.toml)
    $ bundle install          # rake-compiler, RSpec, RuboCop
    $ hk install --mise       # pre-commit and commit-msg hooks (or `hk install --global --mise` on Git 2.54+)
    $ bundle exec rake        # compile the extension and run the specs
    $ hk check --all          # RuboCop, clang-format, gitleaks, typos, jactionlint, file hygiene checks
    $ hk fix --all            # apply the fixes

## Contributing

1. Fork it
2. Create your feature branch (`git checkout -b my-new-feature`)
3. Commit your changes using [Conventional Commits](https://www.conventionalcommits.org/) (`git commit -am 'feat: add some feature'`)
4. Push to the branch (`git push origin my-new-feature`)
5. Create new Pull Request
