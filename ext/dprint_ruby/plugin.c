// The dprint plugin interface (schema version 4) on top of Ruby. Each export calls a method of
// DprintRuby::Plugin. Ruby must start through rb_wasm_rt_start, because only that function can
// save and restore the stack for exceptions, fibers and garbage collection.
#include <ruby.h>
#include <ruby/vm.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define EXPORT(name) __attribute__((export_name(#name)))

int rb_wasm_rt_start(int (*main)(int, char **), int argc, char **argv);
void ruby_init_ext(const char *name, void (*init)(void));

// The extensions that are linked into the module, with the names that Ruby requires.
#define EXTENSIONS(X)                                                                              \
    X(stringio, "stringio.so")                                                                     \
    X(strscan, "strscan.so")                                                                       \
    X(parser, "json/ext/parser.so")                                                                \
    X(generator, "json/ext/generator.so")                                                          \
    X(psych, "psych.so")                                                                           \
    X(monitor, "monitor.so")                                                                       \
    X(date_core, "date_core.so")                                                                   \
    X(cparse, "racc/cparse.so")                                                                   \
    X(digest, "digest.so")                                                                        \
    X(sha1, "digest/sha1.so")                                                                   \
    X(zlib, "zlib.so")

#define ENCODINGS(X)                                                                               \
    X(utf_16be, "enc/utf_16be.so")                                                                 \
    X(utf_16le, "enc/utf_16le.so")                                                                 \
    X(utf_32be, "enc/utf_32be.so")                                                                 \
    X(utf_32le, "enc/utf_32le.so")                                                                 \
    X(iso_8859_1, "enc/iso_8859_1.so")                                                             \
    X(windows_1252, "enc/windows_1252.so")                                                         \
    X(shift_jis, "enc/shift_jis.so")                                                               \
    X(euc_jp, "enc/euc_jp.so")                                                                     \
    X(windows_31j, "enc/windows_31j.so")

#define TRANSCODERS(X)                                                                             \
    X(trans_utf_16_32, "enc/trans/utf_16_32.so")                                                   \
    X(trans_single_byte, "enc/trans/single_byte.so")

#define DECLARE(name, path) void Init_##name(void);
#define REGISTER(name, path) ruby_init_ext(path, Init_##name);

EXTENSIONS(DECLARE)
ENCODINGS(DECLARE)
TRANSCODERS(DECLARE)
void Init_encdb(void);
void Init_transdb(void);

// Ruby calls these two functions when it starts.
void Init_ext(void) { EXTENSIONS(REGISTER) }

void Init_enc(void) {
    Init_encdb();
    rb_provide("enc/encdb.so");
    ENCODINGS(REGISTER)
    Init_transdb();
    rb_provide("enc/trans/transdb.so");
    TRANSCODERS(REGISTER)
}

static VALUE plugin;

// The buffer that dprint and the plugin use to exchange text.
static uint8_t *shared;
static size_t shared_size, shared_capacity;

static void resize_shared(size_t size) {
    if (size > shared_capacity) {
        shared = realloc(shared, size);
        if (!shared) abort();
        shared_capacity = size;
    }
    shared_size = size;
}

enum { NOTHING = 0, CONFIG = 1, TEXT = 2 };

// The call that is in progress. rb_wasm_rt_start cannot pass arguments of its own.
static const char *method;
static int argument_kinds;
static uint32_t config_id, result;

// Calls the method. A number is the result itself. Text goes to the shared buffer.
static VALUE call_method(VALUE unused) {
    VALUE arguments[2];
    int count = 0;
    if (argument_kinds & CONFIG) arguments[count++] = UINT2NUM(config_id);
    if (argument_kinds & TEXT) arguments[count++] = rb_str_new((char *)shared, shared_size);
    VALUE value = rb_funcallv(plugin, rb_intern(method), count, arguments);
    if (FIXNUM_P(value)) {
        result = FIX2UINT(value);
    } else {
        StringValue(value);
        resize_shared(RSTRING_LEN(value));
        memcpy(shared, RSTRING_PTR(value), RSTRING_LEN(value));
        result = shared_size;
    }
    return Qnil;
}

static void print_exception(void) {
    VALUE exception = rb_errinfo();
    rb_set_errinfo(Qnil);
    VALUE message = rb_funcall(exception, rb_intern("full_message"), 0);
    fprintf(stderr, "%.*s\n", (int)RSTRING_LEN(message), RSTRING_PTR(message));
}

static int run_method(int argc, char **argv) {
    int state = 0;
    rb_protect(call_method, Qnil, &state);
    if (state) print_exception();
    return state;
}

// Traps on an exception, because dprint cannot use a plugin that failed outside of a format call.
static uint32_t call_plugin(const char *name, int arguments, uint32_t id) {
    method = name;
    argument_kinds = arguments;
    config_id = id;
    if (rb_wasm_rt_start(run_method, 0, NULL)) abort();
    return result;
}

static VALUE load_plugin(VALUE unused) {
    rb_require("/plugin/dprint_ruby/boot.rb");
    plugin = rb_path2class("DprintRuby::Plugin");
    rb_gc_register_address(&plugin);
    return Qnil;
}

static int boot(int unused_count, char **unused) {
    static char *options[] = {
        "ruby", "--disable=did_you_mean,error_highlight,syntax_suggest",
        "-EUTF-8:UTF-8", "-e", "",
    };
    int argc = sizeof(options) / sizeof(*options);
    char **argv = options;
    int state = 0;
    ruby_sysinit(&argc, &argv);
    {
        RUBY_INIT_STACK;
        ruby_init();
        ruby_options(argc, argv);
    }
    rb_protect(load_plugin, Qnil, &state);
    if (state) print_exception();
    return state;
}

// The build calls this once and saves the memory. dprint never calls it.
__attribute__((export_name("wizer-initialize"))) void initialize(void) {
    if (rb_wasm_rt_start(boot, 0, NULL)) abort();
}

EXPORT(dprint_plugin_version_4) uint32_t schema_version(void) { return 4; }

EXPORT(get_shared_bytes_ptr) uint8_t *shared_bytes(void) { return shared; }

EXPORT(clear_shared_bytes) uint8_t *clear_shared_bytes(uint32_t size) {
    resize_shared(size);
    return shared;
}

EXPORT(get_plugin_info) uint32_t plugin_info(void) { return call_plugin("plugin_info", NOTHING, 0); }

EXPORT(get_license_text) uint32_t license_text(void) { return call_plugin("license_text", NOTHING, 0); }

EXPORT(register_config) void register_config(uint32_t id) { call_plugin("register_config", CONFIG | TEXT, id); }

EXPORT(release_config) void release_config(uint32_t id) { call_plugin("release_config", CONFIG, id); }

EXPORT(get_config_diagnostics) uint32_t diagnostics(uint32_t id) { return call_plugin("config_diagnostics", CONFIG, id); }

EXPORT(get_resolved_config) uint32_t resolved(uint32_t id) { return call_plugin("resolved_config", CONFIG, id); }

EXPORT(get_config_file_matching) uint32_t matching(uint32_t id) { return call_plugin("file_matching", NOTHING, 0); }

EXPORT(set_override_config) void set_override(void) { call_plugin("override_config", TEXT, 0); }

EXPORT(set_file_path) void set_path(void) { call_plugin("file_path", TEXT, 0); }

EXPORT(format) uint32_t format_text(uint32_t id) { return call_plugin("format", CONFIG | TEXT, id); }

EXPORT(get_formatted_text) uint32_t formatted_text(void) { return call_plugin("formatted_text", NOTHING, 0); }

EXPORT(get_error_text) uint32_t error_text(void) { return call_plugin("error_text", NOTHING, 0); }
