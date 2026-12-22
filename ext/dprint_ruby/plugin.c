// dprint Wasm plugin schema v4 shim: every export enters Ruby through rb_wasm_rt_start (Asyncify).
#include <ruby.h>
#include <ruby/encoding.h>
#include <ruby/vm.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#define EXPORT(n) __attribute__((export_name(#n)))
int rb_wasm_rt_start(int (*main)(int, char **), int argc, char **argv);
void ruby_init_ext(const char *, void (*)(void));

#define EXTS(X) X(stringio,"stringio.so") X(strscan,"strscan.so") X(parser,"json/ext/parser.so") \
  X(generator,"json/ext/generator.so") X(psych,"psych.so") X(monitor,"monitor.so") X(date_core,"date_core.so") X(cparse,"racc/cparse.so")
#define ENCS(X) X(utf_16be,"enc/utf_16be.so") X(utf_16le,"enc/utf_16le.so") X(utf_32be,"enc/utf_32be.so") \
  X(utf_32le,"enc/utf_32le.so") X(iso_8859_1,"enc/iso_8859_1.so") X(windows_1252,"enc/windows_1252.so") \
  X(shift_jis,"enc/shift_jis.so") X(euc_jp,"enc/euc_jp.so") X(windows_31j,"enc/windows_31j.so")
#define TRANS(X) X(trans_utf_16_32,"enc/trans/utf_16_32.so") X(trans_single_byte,"enc/trans/single_byte.so")
#define DECL(n,p) void Init_##n(void);
#define REG(n,p) ruby_init_ext(p, Init_##n);
EXTS(DECL) ENCS(DECL) TRANS(DECL) void Init_encdb(void); void Init_transdb(void);
void Init_ext(void) { EXTS(REG) }
void Init_enc(void) { Init_encdb(); rb_provide("enc/encdb.so"); ENCS(REG) Init_transdb(); rb_provide("enc/trans/transdb.so"); TRANS(REG) }

static uint8_t *shared; static size_t shared_len, shared_cap;
static void reserve(size_t n){ if(n>shared_cap){ shared=realloc(shared,n); shared_cap=n; } shared_len=n; }
static const char *op; static uint32_t op_arg, op_result; static VALUE plugin;

static VALUE call(VALUE unused) {
  VALUE r = rb_funcall(plugin, rb_intern(op), 2, UINT2NUM(op_arg), rb_str_new((char*)shared, shared_len));
  if (FIXNUM_P(r)) { op_result = FIX2UINT(r); return Qnil; }
  StringValue(r); reserve(RSTRING_LEN(r)); memcpy(shared, RSTRING_PTR(r), RSTRING_LEN(r)); op_result = shared_len;
  return Qnil;
}
static void report(void){ VALUE e = rb_errinfo(); rb_set_errinfo(Qnil);
  VALUE m = rb_funcall(e, rb_intern("full_message"), 0); fprintf(stderr, "%.*s\n", (int)RSTRING_LEN(m), RSTRING_PTR(m)); }
static int run(int c, char **v){ int st=0; rb_protect(call, Qnil, &st); if(st){ report(); op_result=0; } return st; }
static uint32_t enter(const char *o, uint32_t a){ op=o; op_arg=a; if(rb_wasm_rt_start(run,0,NULL)) abort(); return op_result; }

static VALUE load(VALUE u){ rb_require("/plugin/dprint_ruby/boot.rb"); plugin = rb_path2class("DprintRuby::Plugin"); rb_gc_register_address(&plugin); return Qnil; }
static int boot(int c, char **v){
  static char *args[] = {"ruby","--disable=did_you_mean,error_highlight,syntax_suggest","-EUTF-8:UTF-8","-I/plugin/dprint_ruby/stubs","-e",""};
  int argc=6; char **argv=args; int st=0;
  ruby_sysinit(&argc,&argv); { RUBY_INIT_STACK; ruby_init(); ruby_options(argc, argv); }
  rb_protect(load, Qnil, &st); if(st) report(); return st;
}
__attribute__((export_name("wizer-initialize"))) void wizer_init(void){ if(rb_wasm_rt_start(boot,0,NULL)) abort(); }

EXPORT(dprint_plugin_version_4) uint32_t v4(void){ return 4; }
EXPORT(get_shared_bytes_ptr) uint8_t *gsb(void){ return shared; }
EXPORT(clear_shared_bytes) uint8_t *csb(uint32_t n){ reserve(n); return shared; }
EXPORT(get_plugin_info) uint32_t gpi(void){ return enter("plugin_info",0); }
EXPORT(get_license_text) uint32_t glt(void){ return enter("license_text",0); }
EXPORT(register_config) void rc(uint32_t i){ enter("register_config",i); }
EXPORT(release_config) void rlc(uint32_t i){ enter("release_config",i); }
EXPORT(get_config_diagnostics) uint32_t gcd(uint32_t i){ return enter("config_diagnostics",i); }
EXPORT(get_resolved_config) uint32_t grc(uint32_t i){ return enter("resolved_config",i); }
EXPORT(get_config_file_matching) uint32_t gcf(uint32_t i){ return enter("file_matching",i); }
EXPORT(set_override_config) void soc(void){ enter("override_config",0); }
EXPORT(set_file_path) void sfp(void){ enter("file_path",0); }
EXPORT(format) uint32_t fmt(uint32_t i){ return enter("format",i); }
EXPORT(get_formatted_text) uint32_t gft(void){ return enter("formatted_text",0); }
EXPORT(get_error_text) uint32_t get(void){ return enter("error_text",0); }
