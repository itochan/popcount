#include <ruby.h>
#ifdef HAVE_RB_IO_BUFFER_GET_BYTES_FOR_READING
#include <ruby/io/buffer.h>
#endif
#include <string.h>

/*
 * The POPCNT variant is built from the builtin routine. extconf.rb only sets
 * HAVE_POPCNT_DISPATCH when Ruby's configure found the builtin, but stay safe.
 */
#if defined(HAVE_POPCNT_DISPATCH) && !defined(HAVE_BUILTIN___BUILTIN_POPCOUNTLL)
#undef HAVE_POPCNT_DISPATCH
#endif

/* Number of set bits for every byte value, built up 2 bits at a time. */
#define B2(n) n, n + 1, n + 1, n + 2
#define B4(n) B2(n), B2(n + 1), B2(n + 1), B2(n + 2)
#define B6(n) B4(n), B4(n + 1), B4(n + 1), B4(n + 2)
static const unsigned char popcount_table[256] = {B6(0), B6(1), B6(1), B6(2)};
#undef B6
#undef B4
#undef B2

typedef size_t (*popcount_bytes_func)(const unsigned char *, size_t);

/* Byte-wise lookup in popcount_table. */
static size_t popcount_bytes_table(const unsigned char *p, size_t len) {
  size_t count = 0;
  size_t i;

  for (i = 0; i < len; i++) {
    count += popcount_table[p[i]];
  }
  return count;
}

#ifdef HAVE_BUILTIN___BUILTIN_POPCOUNTLL /* set by Ruby's configure */
/*
 * 8 bytes at a time with __builtin_popcountll; the remaining len % 8 bytes go
 * through the lookup table. Words are loaded with memcpy, so the buffer needs
 * no particular alignment and is never read past its end.
 *
 * Always inlined, so that each variant below compiles the builtin for its own
 * target: plain x86_64 gets shifts and masks, the popcnt variant gets POPCNT.
 */
static inline __attribute__((always_inline)) size_t
popcount_bytes_words(const unsigned char *p, size_t len) {
  size_t count = 0;
  size_t i = 0;
  unsigned long long word;

  for (; len - i >= sizeof(word); i += sizeof(word)) {
    memcpy(&word, p + i, sizeof(word));
    count += (size_t)__builtin_popcountll(word);
  }
  return count + popcount_bytes_table(p + i, len - i);
}

static size_t popcount_bytes_builtin(const unsigned char *p, size_t len) {
  return popcount_bytes_words(p, len);
}

#ifdef HAVE_POPCNT_DISPATCH /* x86 only; see extconf.rb */
__attribute__((target("popcnt"))) static size_t
popcount_bytes_popcnt(const unsigned char *p, size_t len) {
  return popcount_bytes_words(p, len);
}
#endif
#endif

/*
 * popcount_bytes_cpu is the routine behind popcount / popcount_cpu. Only x86
 * builds with POPCNT dispatch choose it at load time; elsewhere it is a direct
 * call.
 */
#ifdef HAVE_POPCNT_DISPATCH
static popcount_bytes_func popcount_bytes_cpu;
#elif defined(HAVE_BUILTIN___BUILTIN_POPCOUNTLL)
#define popcount_bytes_cpu popcount_bytes_builtin
#else
#define popcount_bytes_cpu popcount_bytes_table
#endif

/*
 * Sets popcount_bytes_cpu where it is chosen at load time and returns its
 * name. On x86 the POPCNT variant is used when the CPU has POPCNT, unless
 * POPCOUNT_DISABLE_POPCNT is set (so CI can run the specs on both paths).
 */
static const char *select_popcount_bytes_cpu(void) {
#ifdef HAVE_POPCNT_DISPATCH
  const char *disable = getenv("POPCOUNT_DISABLE_POPCNT");

  __builtin_cpu_init();
  if (!(disable && *disable) && __builtin_cpu_supports("popcnt")) {
    popcount_bytes_cpu = popcount_bytes_popcnt;
    return "popcnt";
  }
  popcount_bytes_cpu = popcount_bytes_builtin;
  return "builtin";
#elif defined(HAVE_BUILTIN___BUILTIN_POPCOUNTLL)
  return "builtin";
#else
  return "table";
#endif
}

/*
 * Ruby 4.1 adds String#bit_count, Integer#bit_count and IO::Buffer#bit_count.
 * extconf.rb sets BUILTIN_<CLASS>_BIT_COUNT to 1 for each class whose
 * bit_count is built into the Ruby being built for, so one added by a library
 * or backport never counts. For such a class, each popcount method warns once
 * per process with category :deprecated (shown with -W:deprecated) and keeps
 * counting with this gem's routines. The flags may race across Ractors; the
 * worst case is a duplicate warning.
 */
enum receiver {
  RECEIVER_STRING,
  RECEIVER_INTEGER,
  RECEIVER_IO_BUFFER,
  RECEIVER_COUNT
};
#define POPCOUNT_METHOD_COUNT 3
/* Also listed for RDoc at the end of Init_popcount. */
static const char *const popcount_method_names[POPCOUNT_METHOD_COUNT] = {
    "popcount", "popcount_cpu", "popcount_table"};
static ID popcount_method_ids[POPCOUNT_METHOD_COUNT];
static VALUE receiver_classes[RECEIVER_COUNT];
/*
 * Bit i is set while this gem's popcount_method_names[i] has yet to warn. It
 * is 0 for a class without a built-in bit_count, and drops to 0 once every
 * method this gem defined has warned, so the usual cost is a single check.
 */
static unsigned pending_warnings[RECEIVER_COUNT];

static void warn_if_superseded(enum receiver receiver) {
  ID method;
  int i;

  if (!pending_warnings[receiver]) {
    return;
  }
  method = rb_frame_this_func(); /* the defined name, even through an alias */
  for (i = 0; i < POPCOUNT_METHOD_COUNT; i++) {
    if (method == popcount_method_ids[i]) {
      if (pending_warnings[receiver] & (1u << i)) {
        VALUE name = rb_class_name(receiver_classes[receiver]);

        pending_warnings[receiver] &= ~(1u << i);
        rb_category_warn(RB_WARN_CATEGORY_DEPRECATED,
                         "%" PRIsVALUE "#%s is deprecated; use %" PRIsVALUE
                         "#bit_count (built in since Ruby 4.1; the popcount "
                         "gem is no longer needed)",
                         name, popcount_method_names[i], name);
      }
      break;
    }
  }
}

static VALUE str_popcount_with(VALUE str, popcount_bytes_func f) {
  /*
   * Warn before reading the bytes: a Warning.warn override can run Ruby code
   * that resizes str, so its pointer and length must be fetched afterwards.
   */
  warn_if_superseded(RECEIVER_STRING);
  return SIZET2NUM(
      f((const unsigned char *)RSTRING_PTR(str), (size_t)RSTRING_LEN(str)));
}

/*
 * call-seq:
 *   popcount     -> integer
 *   popcount_cpu -> integer
 *
 * Returns the number of set bits in the bytes of +self+, counted 8 bytes at a
 * time with the routine chosen at load time (see PopCount::CPU_IMPLEMENTATION).
 *
 *   "Ruby".popcount # => 16
 *
 * Deprecated on Ruby 4.1 and later; use the built-in String#bit_count.
 */
static VALUE str_popcount(VALUE self) {
  return str_popcount_with(self, popcount_bytes_cpu);
}

/*
 * call-seq:
 *   popcount_table -> integer
 *
 * Same as #popcount, but counts byte by byte with a 256-entry lookup table.
 *
 * Deprecated on Ruby 4.1 and later; use the built-in String#bit_count.
 */
static VALUE str_popcount_table(VALUE self) {
  return str_popcount_with(self, popcount_bytes_table);
}

NORETURN(static void raise_negative_integer(void));
static void raise_negative_integer(void) {
  rb_raise(rb_eArgError, "popcount is undefined for negative integers");
}

static VALUE int_popcount_with(VALUE num, popcount_bytes_func f) {
  size_t size;
  VALUE tmp;
  unsigned char *bytes;
  size_t count;

  warn_if_superseded(RECEIVER_INTEGER);
  if (FIXNUM_P(num)) {
    long value = FIX2LONG(num);
    unsigned long long word;

    if (value < 0) {
      raise_negative_integer();
    }
    word = (unsigned long long)value;
    return SIZET2NUM(f((const unsigned char *)&word, sizeof(word)));
  }

  if (RBIGNUM_NEGATIVE_P(num)) {
    raise_negative_integer();
  }
  /* Pack the Bignum into bytes with the public API. */
  size = rb_absint_size(num, NULL);
  bytes = ALLOCV_N(unsigned char, tmp, size);
  rb_integer_pack(num, bytes, size, 1, 0, INTEGER_PACK_LITTLE_ENDIAN);
  count = f(bytes, size);
  ALLOCV_END(tmp);
  return SIZET2NUM(count);
}

/*
 * call-seq:
 *   popcount     -> integer
 *   popcount_cpu -> integer
 *
 * Returns the number of set bits in the binary representation of +self+.
 * Raises ArgumentError for negative integers, whose two's complement has
 * infinitely many set bits.
 *
 *   255.popcount     # => 8
 *   (2**100).popcount # => 1
 *
 * Deprecated on Ruby 4.1 and later; use the built-in Integer#bit_count.
 */
static VALUE int_popcount(VALUE self) {
  return int_popcount_with(self, popcount_bytes_cpu);
}

/*
 * call-seq:
 *   popcount_table -> integer
 *
 * Same as #popcount, but counts byte by byte with a 256-entry lookup table.
 *
 * Deprecated on Ruby 4.1 and later; use the built-in Integer#bit_count.
 */
static VALUE int_popcount_table(VALUE self) {
  return int_popcount_with(self, popcount_bytes_table);
}

#ifdef HAVE_RB_IO_BUFFER_GET_BYTES_FOR_READING
/*
 * IO::Buffer's C interface is marked experimental by Ruby, so it is only used
 * when extconf.rb finds it. The count neither releases the GVL nor calls back
 * into Ruby, so the buffer cannot change underneath it.
 */
static VALUE io_buffer_popcount_with(VALUE buffer, popcount_bytes_func f) {
  const void *base;
  size_t size;

  warn_if_superseded(RECEIVER_IO_BUFFER);
  rb_io_buffer_get_bytes_for_reading(buffer, &base, &size);
  /*
   * An empty buffer (IO::Buffer.new(0), a freed buffer) has no memory, so
   * base is NULL, and NULL + 0 in the routines is undefined before C2y.
   */
  if (size == 0) {
    return INT2FIX(0);
  }
  return SIZET2NUM(f(base, size));
}

/*
 * call-seq:
 *   popcount     -> integer
 *   popcount_cpu -> integer
 *
 * Returns the number of set bits in the bytes of +self+, without copying them
 * into a String.
 *
 *   IO::Buffer.for("Ruby").popcount # => 16
 *
 * Deprecated on Ruby 4.1 and later; use the built-in IO::Buffer#bit_count.
 */
static VALUE io_buffer_popcount(VALUE self) {
  return io_buffer_popcount_with(self, popcount_bytes_cpu);
}

/*
 * call-seq:
 *   popcount_table -> integer
 *
 * Same as #popcount, but counts byte by byte with a 256-entry lookup table.
 *
 * Deprecated on Ruby 4.1 and later; use the built-in IO::Buffer#bit_count.
 */
static VALUE io_buffer_popcount_table(VALUE self) {
  return io_buffer_popcount_with(self, popcount_bytes_table);
}
#endif

/*
 * Defines klass#name unless something else already defines it. Returns
 * whether it defined the method.
 */
static int define_popcount(VALUE klass, const char *name,
                           VALUE (*func)(VALUE)) {
  /* 1 (BOUND_PRIVATE) ignores private methods, e.g. a top-level def. */
  if (rb_method_boundp(klass, rb_intern(name), 1)) {
    rb_warn("%" PRIsVALUE
            "#%s is already defined; popcount does not override it",
            rb_class_name(klass), name);
    return 0;
  }
  rb_define_method(klass, name, func, 0);
  return 1;
}

/*
 * popcount and popcount_cpu share popcount_bytes_cpu (chosen at load time);
 * popcount_table always uses the lookup table. builtin_bit_count (from
 * extconf.rb) makes these methods warn (see warn_if_superseded).
 */
static void define_popcounts(VALUE klass, enum receiver receiver,
                             int builtin_bit_count, VALUE (*cpu)(VALUE),
                             VALUE (*table)(VALUE)) {
  VALUE (*const funcs[POPCOUNT_METHOD_COUNT])(VALUE) = {cpu, cpu, table};
  int i;

  receiver_classes[receiver] = klass;
  if (builtin_bit_count) {
    pending_warnings[receiver] = (1u << POPCOUNT_METHOD_COUNT) - 1;
  }
  for (i = 0; i < POPCOUNT_METHOD_COUNT; i++) {
    if (!define_popcount(klass, popcount_method_names[i], funcs[i])) {
      /* The existing method is not this gem's, so it never warns. */
      pending_warnings[receiver] &= ~(1u << i);
    }
  }
}

/* Exported explicitly: extconf.rb builds with -fvisibility=hidden. */
RUBY_FUNC_EXPORTED void Init_popcount(void) {
  VALUE popcount_module;
  int i;

  rb_ext_ractor_safe(true);

  popcount_module = rb_define_module("PopCount"); /* a variable for RDoc */
  /* A diagnostic name for the routine behind popcount, e.g. "popcnt". */
  rb_define_const(popcount_module, "CPU_IMPLEMENTATION",
                  rb_interned_str_cstr(select_popcount_bytes_cpu()));

  for (i = 0; i < POPCOUNT_METHOD_COUNT; i++) {
    popcount_method_ids[i] = rb_intern(popcount_method_names[i]);
  }
  define_popcounts(rb_cString, RECEIVER_STRING, BUILTIN_STRING_BIT_COUNT,
                   str_popcount, str_popcount_table);
  define_popcounts(rb_cInteger, RECEIVER_INTEGER, BUILTIN_INTEGER_BIT_COUNT,
                   int_popcount, int_popcount_table);
#ifdef HAVE_RB_IO_BUFFER_GET_BYTES_FOR_READING
  define_popcounts(rb_cIOBuffer, RECEIVER_IO_BUFFER,
                   BUILTIN_IO_BUFFER_BIT_COUNT, io_buffer_popcount,
                   io_buffer_popcount_table);
#endif

  /*
   * Never compiled. RDoc's C parser only finds methods defined with a string
   * literal, so it cannot see the names define_popcounts takes from
   * popcount_method_names; these lines tell it what is defined above, and
   * give it IO::Buffer, which this file does not define. Keep them in sync
   * (spec/pop_count_spec.rb checks). RDoc takes a comment right before a
   * class or module definition as its documentation, so none goes there
   * (nor before rb_define_module above).
   */
#if 0
  rb_cIOBuffer = rb_define_class_under(rb_cIO, "Buffer", rb_cObject);
  rb_define_method(rb_cString, "popcount", str_popcount, 0);
  rb_define_alias(rb_cString, "popcount_cpu", "popcount");
  rb_define_method(rb_cString, "popcount_table", str_popcount_table, 0);
  rb_define_method(rb_cInteger, "popcount", int_popcount, 0);
  rb_define_alias(rb_cInteger, "popcount_cpu", "popcount");
  rb_define_method(rb_cInteger, "popcount_table", int_popcount_table, 0);
  rb_define_method(rb_cIOBuffer, "popcount", io_buffer_popcount, 0);
  rb_define_alias(rb_cIOBuffer, "popcount_cpu", "popcount");
  rb_define_method(rb_cIOBuffer, "popcount_table", io_buffer_popcount_table,
                   0);
#endif
}
