# frozen_string_literal: true

require_relative 'lib/popcount/version'

Gem::Specification.new do |spec|
  spec.name = 'popcount'
  spec.version = PopCount::VERSION
  spec.authors = ['itochan']
  spec.email = ['itochan315@gmail.com']

  spec.summary = 'PopCount on Ruby.'
  spec.description = 'This is library PopCount on Ruby.'
  spec.homepage = 'https://github.com/itochan/popcount'
  spec.license = 'MIT'
  spec.required_ruby_version = '>= 3.3'

  spec.metadata['homepage_uri'] = spec.homepage
  spec.metadata['rubygems_mfa_required'] = 'true'

  gemspec = File.basename(__FILE__)
  spec.files = IO.popen(%w[git ls-files -z], chdir: __dir__, err: IO::NULL) do |ls|
    ls.readlines("\x0", chomp: true).reject do |f|
      (f == gemspec) ||
        f.start_with?(*%w[bin/ Gemfile .rspec spec/ .gitignore renovate.json AGENTS.md CLAUDE.md])
    end
  end
  spec.require_paths = ['lib']
  spec.extensions = ['ext/popcount/extconf.rb']
end
