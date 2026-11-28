# frozen_string_literal: true

require_relative 'lib/popcount/version'

Gem::Specification.new do |spec|
  spec.name = 'popcount'
  spec.version = PopCount::VERSION
  spec.authors = ['itochan']
  spec.email = ['itochan315@gmail.com']

  spec.summary = 'Population count (number of set bits) for String, Integer and IO::Buffer.'
  spec.description = 'Adds String#popcount, Integer#popcount and IO::Buffer#popcount ' \
                     '(plus #popcount_cpu and #popcount_table), implemented as a C extension ' \
                     'using the compiler popcount builtin or a lookup table.'
  spec.homepage = 'https://github.com/itochan/popcount'
  spec.license = 'MIT'
  spec.required_ruby_version = '>= 3.3'

  spec.metadata['homepage_uri'] = spec.homepage
  spec.metadata['rubygems_mfa_required'] = 'true'

  gemspec = File.basename(__FILE__)
  spec.files = IO.popen(%w[git ls-files -z], chdir: __dir__, err: IO::NULL) do |ls|
    ls.readlines("\x0", chomp: true).reject do |f|
      (f == gemspec) ||
        # Dotfiles (.rubocop.yml, .clang-format, ...) and repo-only tooling are not packaged.
        f.start_with?(*%w[. bench/ bin/ spec/ Gemfile AGENTS.md CLAUDE.md hk.pkl mise.toml renovate.json])
    end
  end
  spec.require_paths = ['lib']
  spec.extensions = ['ext/popcount/extconf.rb']
end
