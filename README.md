# dprint-ruby

dprint-ruby is a [dprint](https://dprint.dev) plugin that formats Ruby code with [RuboCop](https://rubocop.org). The plugin is a WebAssembly file that contains Ruby and RuboCop's own source, so it formats like `rubocop -x` and needs no Ruby on the machine that runs it.

## Usage

Add the plugin to your dprint configuration. Replace `<version>` with a release tag.

```json
{
  "$schema": "https://dprint.dev/schemas/v0.json",
  "plugins": [
    "https://github.com/mridang/dprint-ruby/releases/download/v<version>/ruby.wasm"
  ],
  "includes": ["**/*.rb"]
}
```

```bash
dprint fmt
```

The plugin runs the layout rules of RuboCop 1.93.0. It does not run the other rules.

## Configuration

The plugin reads dprint's `lineWidth`, `indentWidth` and `useTabs` settings. The `ruby` section takes the `AllCops` section and the layout rules of a `.rubocop.yml` file, and wins over the global settings. The plugin cannot read files, so it does not see a `.rubocop.yml`.

```json
{
  "ruby": {
    "AllCops": { "TargetRubyVersion": "3.4" },
    "Layout/LineLength": { "Max": 100 }
  }
}
```

dprint has no decimal numbers, so write the Ruby version as text. The default version is the default of RuboCop, which is 2.7.

## Building

The build needs Ruby 3.3, which `devbox shell` installs. `rake wasm` writes `build/ruby.wasm`.

```bash
bundle install
bundle exec rake wasm
bundle exec rake test
```

Ruby is not copied into this repository. The build downloads a pinned Ruby 4.0 for WebAssembly from [ruby.wasm](https://github.com/ruby/ruby.wasm), applies `patches/ruby.patch`, and links it with `ext/dprint_ruby/plugin.c`. The patch lets Ruby save a call stack of any size, which deeply nested code needs. Binaryen then rewrites and optimizes the module. Last, Wasmtime loads RuboCop once and saves the memory, so dprint starts the plugin with RuboCop already loaded.

## License

Apache License 2.0.
