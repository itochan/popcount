# frozen_string_literal: true

require 'bundler/gem_tasks'
require 'rspec/core/rake_task'
require 'rake/extensiontask'

RSpec::Core::RakeTask.new(:spec)

Rake::Task['build'].enhance(['compile'])

GEMSPEC = Gem::Specification.load('popcount.gemspec')

Rake::ExtensionTask.new('popcount', GEMSPEC) do |ext|
  ext.lib_dir = 'lib/popcount'
end

desc 'Compare String#popcount with String#popcount_table (and String#bit_count on Ruby 4.1+)'
task bench: :compile do
  ruby '-Ilib', 'bench/popcount.rb'
end

task default: %i[clobber compile spec]
