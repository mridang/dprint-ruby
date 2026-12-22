# dprint-ruby

dprint-ruby is a [dprint](https://dprint.dev) plugin that formats Ruby code with [RuboCop](https://rubocop.org). The plugin is a WebAssembly file that contains Ruby and RuboCop's own source, so it gives the same text as the `rubocop` command and needs no Ruby on the machine that runs it.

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

The plugin contains RuboCop with all its rules. The [`Gemfile`](Gemfile) names the version.

## Configuration

The `ruby` section takes the same sections as a `.rubocop.yml` file. RuboCop itself loads and validates them, so the defaults and the error messages are the same.

```json
{
  "ruby": {
    "autocorrect": "layout",
    "AllCops": { "TargetRubyVersion": "3.4", "NewCops": "enable" },
    "Layout/LineLength": { "Max": 100 },
    "Style/StringLiterals": { "EnforcedStyle": "double_quotes" }
  }
}
```

The `autocorrect` setting selects the rules that change the code.

| Value | Same as | Rules |
| --- | --- | --- |
| `layout` (default) | `rubocop -x` | The layout rules |
| `safe` | `rubocop -a` | All rules with a safe correction |
| `all` | `rubocop -A` | All rules with a correction |

The plugin also reads the `lineWidth`, `indentWidth` and `useTabs` settings of dprint. The `ruby` section wins over them.

A dprint plugin cannot read files, and JSON has fewer types than YAML. These are the differences from a `.rubocop.yml` file:

- The plugin does not read `.rubocop.yml`. Copy its sections into the `ruby` section.
- `inherit_from`, `inherit_gem`, `require` and `plugins` give an error, because they load other files or gems. Rules from gems such as `rubocop-rails` are not available.
- Write `TargetRubyVersion` as text. Without it, RuboCop uses 2.7, because the plugin cannot read the version from a gemspec or a `.ruby-version` file.
- JSON has no regular expressions. Patterns such as `AllowedPatterns` accept text, but `Exclude` accepts only file patterns.
- A relative path in `Include` or `Exclude` matches in every folder, because the plugin does not know the project folder.
- RuboCop skips `node_modules`, `tmp`, `vendor` and `.git` in the project by default. Here, use the `excludes` setting of dprint for them.

## Limits

The prebuilt Ruby can save only 24 KB of its call stack. dprint reports a critical error for a file with an expression that is nested too deeply, for example a chain of more than 25 method calls or 50 nested arrays. Exclude such a file in dprint.

## Building

The build needs Ruby 3.3, which `devbox shell` installs. `rake wasm` writes `build/ruby.wasm`.

```bash
bundle install
bundle exec rake wasm
bundle exec rake test
```

The build does not compile Ruby. It downloads the prebuilt library from [ruby.wasm](https://github.com/ruby/ruby.wasm) and does these steps:

1. Clang links the library with the Ruby extensions that RuboCop needs and with `ext/dprint_ruby/plugin.c`, which has the functions that dprint calls.
2. Binaryen rewrites the module so that Ruby can save its call stack, and optimizes it.
3. Wasmtime loads RuboCop once and saves the memory, so dprint starts the plugin with RuboCop already loaded.

## Contributing

Contributions are welcome! If you find a bug or have suggestions for improvement, please open an issue or submit a pull request.

## License

Apache License 2.0 © 2026 Mridang Agarwalla
