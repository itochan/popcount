# PopCount

[![CI](https://github.com/itochan/popcount/actions/workflows/ci.yml/badge.svg)](https://github.com/itochan/popcount/actions/workflows/ci.yml)

This is library PopCount on Ruby.

## Installation

Add this line to your application's Gemfile:

    gem 'popcount'

And then execute:

    $ bundle

Or install it yourself as:

    $ gem install popcount

## Usage

TODO: Write usage instructions here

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
