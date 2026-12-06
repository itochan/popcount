# frozen_string_literal: true

RSpec.describe PopCount do
  popcnt_expected = !ENV.fetch('POPCOUNT_EXPECT_POPCNT', '').empty?
  popcnt_disabled = !ENV.fetch('POPCOUNT_DISABLE_POPCNT', '').empty?

  describe '::CPU_IMPLEMENTATION' do
    it 'is a frozen diagnostic name' do
      expect(described_class::CPU_IMPLEMENTATION).to be_a(String).and be_frozen
    end

    # This repository's CI sets POPCOUNT_EXPECT_POPCNT on x86_64, then runs the
    # whole suite again with POPCOUNT_DISABLE_POPCNT.
    it 'is "popcnt" when POPCOUNT_EXPECT_POPCNT is set', if: popcnt_expected && !popcnt_disabled do
      expect(described_class::CPU_IMPLEMENTATION).to eq 'popcnt'
    end

    it 'is the plain builtin when POPCOUNT_DISABLE_POPCNT is set', if: popcnt_disabled do
      expect(described_class::CPU_IMPLEMENTATION).to eq 'builtin'
    end
  end

  # RDoc's C parser only finds methods defined with a string literal, so
  # popcount.c lists them again in an `#if 0` block at the end of Init_popcount.
  describe 'the RDoc block in popcount.c' do
    let(:source) { File.read(File.expand_path('../ext/popcount/popcount.c', __dir__)) }
    # The last #if 0 in the file, which must close the last function in it
    # (Init_popcount). Matching from the first one would also take in any
    # earlier #if 0 and the code after it.
    let(:rdoc_block) do
      start = source.rindex(/^#if 0\n/)
      start && source[start..][/\A#if 0\n(.*?)^#endif\n\}\s*\z/m, 1]
    end
    # [class, method name, :method or :alias, C function or aliased name] for
    # every method that the define_popcounts calls define.
    let(:defined_methods) do
      source.scan(/^\s*define_popcounts\(\s*(\w+)\s*,[^;]*,\s*(\w+)\s*,\s*(\w+)\s*\);/).flat_map do |klass, cpu, table|
        rdoc_targets(cpu, table).map { |name, target| [klass, name, *target] }
      end
    end
    # The same for the lines in the block. A call RDoc would not read as
    # intended (an alias given a C function, a method given a quoted name or
    # another arity) matches neither pattern, so it shows up as missing.
    let(:documented_methods) do
      methods = rdoc_block.to_s.scan(/rb_define_method\(\s*(\w+),\s*"(\w+)",\s*(\w+),\s*0\s*\);/)
      aliases = rdoc_block.to_s.scan(/rb_define_alias\(\s*(\w+),\s*"(\w+)",\s*"(\w+)"\s*\);/)
      methods.map { |klass, name, func| [klass, name, :method, func] } +
        aliases.map { |klass, name, original| [klass, name, :alias, original] }
    end

    # define_popcounts(klass, receiver, builtin_bit_count, cpu, table) defines
    # popcount and popcount_cpu with cpu and popcount_table with table; the
    # block writes popcount_cpu as an alias of popcount.
    def rdoc_targets(cpu, table)
      { 'popcount' => [:method, cpu], 'popcount_cpu' => [:alias, 'popcount'], 'popcount_table' => [:method, table] }
    end

    it 'covers every name in popcount_method_names' do
      names = source[/popcount_method_names\[POPCOUNT_METHOD_COUNT\] = \{(.*?)\}/m, 1].scan(/"(\w+)"/).flatten
      expect(rdoc_targets(nil, nil).keys).to eq names
    end

    it 'is the last #if 0 and closes the last function in the file' do
      expect(rdoc_block).not_to be_nil
    end

    # RDoc knows rb_cString and rb_cInteger but not rb_cIOBuffer; without this
    # line it leaves out the IO::Buffer methods.
    it 'tells RDoc which class rb_cIOBuffer is' do
      expect(rdoc_block).to include('rb_cIOBuffer = rb_define_class_under(rb_cIO, "Buffer", rb_cObject);')
    end

    it 'lists every method that define_popcounts defines, with its C function', :aggregate_failures do
      expect(defined_methods).not_to be_empty
      expect(documented_methods).to match_array(defined_methods)
    end
  end

  # Ruby 4.1 adds a built-in bit_count. extconf.rb records which classes have
  # one when the extension is built, so the warnings need a Ruby that really has
  # it (ruby-head in CI); a bit_count defined in Ruby code never counts.
  describe 'deprecation when a class has a built-in bit_count' do
    string_builtin = String.method_defined?(:bit_count)

    let(:code) do
      <<~CODE
        require "popcount"
        Warning[:experimental] = false
        3.times { "Ruby".popcount; "Ruby".popcount_cpu; "Ruby".popcount_table; 255.popcount; IO::Buffer.for("a").popcount }
        p "Ruby".popcount
      CODE
    end

    def deprecation(klass, method)
      "-e:3: warning: #{klass}##{method} is deprecated; " \
        "use #{klass}#bit_count (built in since Ruby 4.1; the popcount gem is no longer needed)\n"
    end

    # Only this gem's warnings are compared: -W:deprecated (or RUBYOPT) can
    # also surface unrelated warnings, e.g. from bundler/setup on ruby-head.
    def popcount_warnings(stderr)
      stderr.lines.grep(/#popcount\w* is deprecated/)
    end

    it 'warns once per method with -W:deprecated, only for classes with a built-in bit_count', if: string_builtin do
      others = [Integer, IO::Buffer].select { |klass| klass.method_defined?(:bit_count) }
      expected = POPCOUNT_METHODS.map { |method| deprecation(String, method) } +
                 others.map { |klass| deprecation(klass, :popcount) }
      expect(popcount_warnings(run_ruby(code, '-W:deprecated')[1])).to eq expected
    end

    it "is silent by default and keeps counting with this gem's routines", :aggregate_failures do
      stdout, stderr = run_ruby(code)
      expect(popcount_warnings(stderr)).to be_empty
      expect(stdout).to eq "16\n"
    end

    context 'when one of the methods was already defined', if: string_builtin do
      let(:code) do
        <<~CODE
          class String; def popcount = :mine; end
          require "popcount"
          3.times { "Ruby".popcount; "Ruby".popcount_cpu; "Ruby".popcount_table }
        CODE
      end

      it 'warns only for the methods it defined' do
        expected = %i[popcount_cpu popcount_table].map { |method| deprecation(String, method) }
        expect(popcount_warnings(run_ruby(code, '-W:deprecated')[1])).to eq expected
      end
    end

    context 'when bit_count is defined in Ruby code (e.g. a backport on Ruby < 4.1)', unless: string_builtin do
      let(:code) do
        <<~CODE
          class String; def bit_count = 0; end
          class Integer; def bit_count = 0; end
          require "popcount"
          "Ruby".popcount; 255.popcount
        CODE
      end

      it 'does not warn' do
        expect(popcount_warnings(run_ruby(code, '-W:deprecated')[1])).to be_empty
      end
    end
  end
end
