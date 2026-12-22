# frozen_string_literal: true

require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'rbconfig'
require 'rake/testtask'
require 'rubocop/rake_task'
require 'steep/rake_task'
require 'tmpdir'
require_relative 'lib/dprint_ruby/version'

RuboCop::RakeTask.new(:rubocop)

Steep::RakeTask.new(:steep) do |task|
  task.check.severity_level = :error
end

Rake::TestTask.new(:test) do |task|
  task.libs << 'lib' << 'test'
  task.pattern = 'test/**/*_test.rb'
  task.verbose = false
end

# Messages RDoc prints for unresolved references, unparsable files and undocumented items.
# Ruby's own load-time warnings are not matched, so only RDoc's output counts.
RDOC_WARNING = /can't|Failed to|error loading|not documented/

def rdoc_output(*)
  output, status = Open3.capture2e('rdoc', *)
  puts output
  abort "rdoc exited with status #{status.exitstatus}" unless status.success?

  output
end

desc 'Generate API docs into build/docs, failing on any RDoc warning or undocumented item'
task :docs do
  FileUtils.rm_rf('build/docs')
  output = rdoc_output('--op', 'build/docs', '--main', 'README.md', '--warn-missing-rdoc-ref', 'README.md', 'lib')
  output += rdoc_output('--coverage-report=1', 'README.md', 'lib')
  abort 'RDoc reported warnings or undocumented items' if output.match?(RDOC_WARNING)
end

# Pinned downloads, by platform where the file differs. They are kept in the user cache.
GITHUB = 'https://github.com'
BINARYEN = "#{GITHUB}/WebAssembly/binaryen/releases/download/version_134.a/binaryen-version_134.a".freeze
PLATFORM = "#{RbConfig::CONFIG['host_cpu'].sub('aarch64', 'arm64')}-#{RbConfig::CONFIG['host_os'][/darwin|linux/]}".freeze
DOWNLOADS = {
  'ruby' => ['https://cache.ruby-lang.org/pub/ruby/4.0/ruby-4.0.0.tar.xz',
             'a72bacee9de07283ebc19baa4ac243b193129f21aa4e168c7186fb1fe7d07fe1'],
  'ruby-wasm' => ["#{GITHUB}/ruby/ruby.wasm/releases/download/2.10.1/ruby-4.0-wasm32-unknown-wasip1-full.tar.gz",
                  '6c24914c201019e8b39ee132d02dd96ff79e50a515621a6927b44cbcde5d9766'],
  'libyaml' => ["#{GITHUB}/yaml/libyaml/releases/download/0.2.5/yaml-0.2.5.tar.gz",
                'c642ae9b75fee120b2d96c712538bd2cf283228d2337df2cf2988e3c02678ef4'],
  'zlib' => ["#{GITHUB}/madler/zlib/releases/download/v1.3.1/zlib-1.3.1.tar.gz",
             '9a93b2b7dfdac77ceba5a558a580e74667dd6fede4585b91eefb60f03b72df23'],
  'wasi-sdk' => {
    'arm64-darwin' => ["#{GITHUB}/WebAssembly/wasi-sdk/releases/download/wasi-sdk-35/wasi-sdk-35.0-arm64-macos.tar.gz",
                       '257b6c4cf1fa06006418c59e7c53a5ccf7d7020a8f18698ddef5550c17db3109'],
    'x86_64-linux' => ["#{GITHUB}/WebAssembly/wasi-sdk/releases/download/wasi-sdk-35/wasi-sdk-35.0-x86_64-linux.tar.gz",
                       '92848e3c1e3ba924d88489232ab916af7e7ff143ae9dd5f0e437ee0ba4e88d72']
  },
  'binaryen' => {
    'arm64-darwin' => ["#{BINARYEN}-arm64-macos.tar.gz",
                       '59b85a599916ea2956cf2cd83d7daf26911b3aa695c2102bb1daf39b818d732c'],
    'x86_64-linux' => ["#{BINARYEN}-x86_64-linux.tar.gz",
                       '1d36402f83ccef82f7d53ed5cc4a1f55b73b4e9e141e469397cdcdc33d46f6dd']
  },
  'wasmtime' => {
    'arm64-darwin' => ["#{GITHUB}/bytecodealliance/wasmtime/releases/download/v52.0.0/wasmtime-v52.0.0-aarch64-macos.tar.xz",
                       'a637cd90a4fcdf320d24665045d1e41f328260da3d694b3656b4bb9d5f0fa8ca'],
    'x86_64-linux' => ["#{GITHUB}/bytecodealliance/wasmtime/releases/download/v52.0.0/wasmtime-v52.0.0-x86_64-linux.tar.xz",
                       '40b9eea23f28010d0de957433dd90bb55e00f985a130b96eb4c4255c8328dab7']
  },
  'dprint' => {
    'arm64-darwin' => ["#{GITHUB}/dprint/dprint/releases/download/0.67.2/dprint-aarch64-apple-darwin.zip",
                       '81af5adc3d9e5a18a039946b5f2e8ae2f3f429e91b908a7c42b9ef7a962d653e'],
    'x86_64-linux' => ["#{GITHUB}/dprint/dprint/releases/download/0.67.2/dprint-x86_64-unknown-linux-gnu.zip",
                       'ad35291c4ebbb00541464f74ad47691e265e8d096f17d6a47ad32f853a75ab2b']
  }
}.freeze

CACHE = File.join(ENV.fetch('XDG_CACHE_HOME', File.expand_path('~/.cache')), 'dprint-ruby')
OBJECTS = File.expand_path('build/objects', __dir__)

# The folder of an unpacked download. A new version gets a new folder.
def tool(name) = "#{CACHE}/#{name}-#{pinned(name).last[0, 12]}"

# The URL and the checksum of a download for this computer.
def pinned(name)
  DOWNLOADS[name].is_a?(Hash) ? DOWNLOADS[name].fetch(PLATFORM) : DOWNLOADS[name]
end

# Downloads a file into +dir+ and makes sure that it is the pinned one.
def download(name, dir)
  url, checksum = pinned(name)
  archive = "#{dir}/#{File.basename(url)}"
  sh 'curl', '-fsSL', '--retry', '3', '-o', archive, url
  abort "The checksum of #{url} is wrong" unless Digest::SHA256.file(archive).hexdigest == checksum
  archive
end

# Puts one of the DOWNLOADS in the folder that #tool returns.
def unpack(name)
  return if File.directory?(tool(name))

  FileUtils.mkdir_p(CACHE)
  Dir.mktmpdir(name, CACHE) do |dir|
    extract(download(name, dir), FileUtils.mkdir("#{dir}/content").first)
    File.rename("#{dir}/content", tool(name))
  end
end

# Unpacks an archive without its top folder.
def extract(archive, target)
  return sh('unzip', '-qo', archive, '-d', target) if archive.end_with?('.zip')

  sh 'tar', '-xf', archive, '-C', target, '--strip-components', '1'
end

DOWNLOADS.each_key do |name|
  desc "Download #{name}"
  task("unpack:#{name}") { unpack(name) }
end

# The gems that Bundler resolved and that are part of the plugin.
def plugin_gems
  names = File.read('Gemfile')[/\A.*?(?=^group)/m].scan(/^gem '([^']+)'/).flatten
  names.map { |name| Gem.loaded_specs.fetch(name) { Gem::Specification.find_by_name(name) } }
end

# The C files of the libraries and extensions that need their own compiler flags.
def library_sources
  ruby, yaml, zlib = %w[ruby libyaml zlib].map { |name| tool(name) }
  version = ['-DYAML_VERSION_MAJOR=0', '-DYAML_VERSION_MINOR=2', '-DYAML_VERSION_PATCH=5', '-DYAML_VERSION_STRING="0.2.5"']
  { "#{yaml}/src/*.c" => ["-I#{yaml}/include", *version],
    "#{ruby}/ext/psych/*.c" => ["-I#{ruby}/ext/psych", "-I#{yaml}/include"],
    "#{zlib}/*.c" => ['-DHAVE_UNISTD_H'],
    "#{ruby}/ext/zlib/zlib.c" => ["-I#{zlib}", '-DHAVE_TYPE_Z_CRC_T'],
    "#{ruby}/ext/digest/{digest,sha1/sha1,sha1/sha1init}.c" => ["-I#{ruby}/ext/digest"],
    "#{ruby}/ext/json/generator/generator.c" => ['-DJSON_GENERATOR'] }
end

# The C files of the encodings of Ruby that the prebuilt library does not have.
def encoding_sources
  enc = "#{tool('ruby')}/enc"
  names = %w[encdb utf_16be utf_16le utf_32be utf_32le iso_8859_1 windows_1252 shift_jis euc_jp windows_31j]
  { "#{enc}/{#{names.join(',')}}.c" => ['-DONIG_ENC_REGISTER=rb_enc_register', "-I#{enc}", "-I#{Dir["#{enc}/unicode/1*"].first}"],
    "#{enc}/trans/{transdb,utf_16_32,single_byte}.c" => ["-I#{enc}"] }
end

# Every C file of the plugin with its extra compiler flags.
def c_sources
  extensions = %w[stringio/stringio strscan/strscan json/parser/parser monitor/monitor date/date_core date/date_parse
                  date/date_strftime date/date_strptime]
  racc = plugin_gems.find { |spec| spec.name == 'racc' }.full_gem_path
  { 'ext/dprint_ruby/plugin.c' => [], "#{racc}/ext/racc/cparse/cparse.c" => [],
    "#{tool('ruby')}/ext/{#{extensions.join(',')}}.c" => [], **library_sources, **encoding_sources }
    .flat_map { |pattern, flags| Dir[pattern].map { |file| [file, flags] } }
end

EMULATED = %w[mman signal getpid process-clocks].freeze
FEATURES = %w[RB_IO_MODE_T TYPE_RB_IO_MODE_T ONIG_REGION_MEMSIZE RB_REG_ONIG_MATCH RB_DEPRECATE_CONSTANT
              RB_ENC_INTERNED_STR RB_STR_TO_INTERNED_STR RB_HASH_NEW_CAPA RB_HASH_BULK_INSERT].freeze

# Writes the headers that the build of Ruby would generate.
def write_headers
  FileUtils.mkdir_p(OBJECTS)
  File.write("#{OBJECTS}/extconf.h", "#pragma once\n#{FEATURES.map { |name| "#define HAVE_#{name} 1\n" }.join}")
  File.write("#{OBJECTS}/config.h", %(#include "ruby/config.h"\n))
  File.write("#{OBJECTS}/onigmo.h", %(#include <stdint.h>\n#include <stddef.h>\n#include "ruby/onigmo.h"\n))
  Dir.chdir(tool('ruby')) do
    { 'encdb' => 'enc', 'transdb' => 'enc/trans' }.each do |name, dir|
      sh RbConfig.ruby, 'tool/generic_erb.rb', '-c', '-o', "#{name}.h", "template/#{name}.h.tmpl", dir, dir
    end
  end
end

desc 'Compile and link Ruby with the plugin interface'
file 'build/ruby-core.wasm' => ['ext/dprint_ruby/plugin.c', 'Gemfile', 'Rakefile',
                                *%w[ruby ruby-wasm libyaml zlib wasi-sdk binaryen].map { |name| "unpack:#{name}" }] do |task|
  next if File.exist?(task.name) && task.sources.none? { |path| File.exist?(path) && File.mtime(path) > File.mtime(task.name) }

  write_headers
  include_dir = "#{tool('ruby-wasm')}/usr/local/include/ruby-4.0.0"
  clang = ["#{tool('wasi-sdk')}/bin/clang", '--target=wasm32-wasip1', '-O2']
  flags = ['-w', '-std=gnu17', *EMULATED.map { |name| "-D_WASI_EMULATED_#{name.upcase.tr('-', '_')}" },
           "-I#{include_dir}", "-I#{include_dir}/wasm32-wasi", "-I#{tool('ruby')}", "-I#{OBJECTS}",
           '-include', "#{OBJECTS}/extconf.h", %(-DRUBY_EXTCONF_H="extconf.h")]
  objects = c_sources.each_with_index.map do |(source, extra), index|
    object = "#{OBJECTS}/#{index}-#{File.basename(source, '.c')}.o"
    Thread.new { sh(*clang, *flags, *extra, '-c', source, '-o', object, verbose: false) && object }
  end.map(&:value)
  sh(*clang, '-mexec-model=reactor', *objects, "#{tool('ruby-wasm')}/usr/local/lib/libruby-static.a", '-o', 'build/linked.wasm',
     '-Wl,--stack-first,-z,stack-size=16777216,--strip-debug', '-lm', *EMULATED.map { |name| "-lwasi-emulated-#{name}" })
  # Ruby saves its stack with Asyncify, a rewrite of the module that Binaryen does.
  enabled = %w[bulk-memory bulk-memory-opt sign-ext nontrapping-float-to-int mutable-globals multivalue reference-types
               call-indirect-overlong].map { |name| "--enable-#{name}" }
  sh "#{tool('binaryen')}/bin/wasm-opt", 'build/linked.wasm', *enabled, '--asyncify',
     '--pass-arg=asyncify-ignore-imports', ENV.fetch('WASM_OPT_LEVEL', '-O2'), '-o', task.name
end

# Collects the license texts of everything in the plugin.
def licenses
  files = ['LICENSE', *%w[COPYING BSDL LEGAL].map { |name| "#{tool('ruby')}/#{name}" },
           "#{tool('libyaml')}/License", "#{tool('zlib')}/LICENSE"]
  gems = plugin_gems.flat_map { |spec| Dir["#{spec.full_gem_path}/{LICENSE,MIT-LICENSE,COPYING}*"].first(1) }
  (files + gems).map { |file| "#{file.sub(%r{\A(#{CACHE}|.*/gems)/}, '').sub(/-\h{12}/, '')}\n\n#{File.read(file)}" }.join("\n\n")
end

# Copies everything that the plugin loads during the build into +root+.
def fill_root(root)
  FileUtils.mkdir_p(["#{root}/usr/local/lib", "#{root}/tmp"])
  FileUtils.cp_r("#{tool('ruby-wasm')}/usr/local/lib/ruby", "#{root}/usr/local/lib/ruby")
  FileUtils.cp_r('lib', "#{root}/plugin")
  File.write("#{root}/plugin/LICENSES", licenses)
  plugin_gems.each { |spec| install_gem(spec, "#{root}/usr/local/lib/ruby/gems/4.0.0") }
end

# Copies a gem without its compiled files, because the module has its own extensions.
def install_gem(spec, home)
  FileUtils.cp_r(spec.full_gem_path, "#{home}/gems/#{spec.full_name}")
  FileUtils.rm_f(Dir["#{home}/gems/#{spec.full_name}/**/*.{so,bundle}"])
  copy = spec.dup.tap { |gem| gem.extensions = [] }
  File.write("#{home}/specifications/#{spec.full_name}.gemspec", copy.to_ruby)
end

desc 'Build build/ruby.wasm, the dprint plugin'
task wasm: ['build/ruby-core.wasm', 'unpack:wasmtime'] do
  Dir.mktmpdir do |root|
    fill_root(root)
    # Runs the start of the plugin once and keeps the memory, so dprint does not repeat it.
    sh "#{tool('wasmtime')}/wasmtime", 'wizer', '-S', 'cli=y,inherit-env=n', '-W', 'max-wasm-stack=8388608',
       '--dir', "#{root}::/", 'build/ruby-core.wasm', '-o', 'build/ruby.wasm'
  end
  FileUtils.cp('schema.json', 'build/schema.json')
  url = "https://github.com/mridang/dprint-ruby/releases/download/v#{DprintRuby::VERSION}/ruby.wasm"
  File.write('build/latest.json', JSON.generate(schemaVersion: 1, url: url, version: DprintRuby::VERSION,
                                                checksum: Digest::SHA256.file('build/ruby.wasm').hexdigest))
end

desc 'Tell the tests where dprint is'
task find_dprint: 'unpack:dprint' do
  ENV['DPRINT'] = "#{tool('dprint')}/dprint"
end

task test: %i[wasm find_dprint]

task default: :test
