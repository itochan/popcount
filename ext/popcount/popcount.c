#include <ruby.h>
#include <string.h>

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

/*
 * 8 bytes at a time with __builtin_popcountll; the remaining len % 8 bytes go
 * through the lookup table. Words are loaded with memcpy, so the buffer needs
 * no particular alignment and is never read past its end.
 */
static size_t popcount_bytes_cpu(const unsigned char *p, size_t len) {
#if defined(__GNUC__) || defined(__clang__)
  size_t count = 0;
  size_t i = 0;
  unsigned long long word;

  for (; len - i >= sizeof(word); i += sizeof(word)) {
    memcpy(&word, p + i, sizeof(word));
    count += (size_t)__builtin_popcountll(word);
  }
  return count + popcount_bytes_table(p + i, len - i);
#else
  return popcount_bytes_table(p, len);
#endif
}

static VALUE str_popcount_with(VALUE str, popcount_bytes_func f) {
  const unsigned char *p = (const unsigned char *)RSTRING_PTR(str);

  return SIZET2NUM(f(p, (size_t)RSTRING_LEN(str)));
}

/*
 * call-seq:
 *   popcount     -> integer
 *   popcount_cpu -> integer
 *
 * Returns the number of set bits in the bytes of +self+, counted 8 bytes at a
 * time with the compiler's popcount builtin.
 *
 *   "Ruby".popcount # => 16
 */
static VALUE str_popcount(VALUE self) {
  return str_popcount_with(self, popcount_bytes_cpu);
}

/*
 * call-seq:
 *   popcount_table -> integer
 *
 * Same as #popcount, but counts byte by byte with a 256-entry lookup table.
 */
static VALUE str_popcount_table(VALUE self) {
  return str_popcount_with(self, popcount_bytes_table);
}

NORETURN(static void raise_negative(void));
static void raise_negative(void) {
  rb_raise(rb_eArgError, "popcount is undefined for negative integers");
}

static VALUE int_popcount_with(VALUE num, popcount_bytes_func f) {
  if (FIXNUM_P(num)) {
    long value = FIX2LONG(num);
    unsigned long long word;
    unsigned char bytes[sizeof(word)];

    if (value < 0) {
      raise_negative();
    }
    word = (unsigned long long)value;
    memcpy(bytes, &word, sizeof(word));
    return SIZET2NUM(f(bytes, sizeof(bytes)));
  } else {
    /* Pack the absolute value into bytes; the return value is the sign. */
    size_t size = rb_absint_size(num, NULL);
    VALUE tmp;
    unsigned char *bytes = ALLOCV_N(unsigned char, tmp, size);
    int sign =
        rb_integer_pack(num, bytes, size, 1, 0, INTEGER_PACK_LITTLE_ENDIAN);
    size_t count = sign < 0 ? 0 : f(bytes, size);

    ALLOCV_END(tmp);
    if (sign < 0) {
      raise_negative();
    }
    return SIZET2NUM(count);
  }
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
 */
static VALUE int_popcount(VALUE self) {
  return int_popcount_with(self, popcount_bytes_cpu);
}

/*
 * call-seq:
 *   popcount_table -> integer
 *
 * Same as #popcount, but counts byte by byte with a 256-entry lookup table.
 */
static VALUE int_popcount_table(VALUE self) {
  return int_popcount_with(self, popcount_bytes_table);
}

/* Defines klass#name unless something else already defines it. */
static void define_popcount(VALUE klass, const char *name,
                            VALUE (*func)(VALUE)) {
  if (rb_method_boundp(klass, rb_intern(name), 0)) {
    rb_warn("%" PRIsVALUE
            "#%s is already defined; popcount does not override it",
            rb_class_name(klass), name);
    return;
  }
  rb_define_method(klass, name, func, 0);
}

RUBY_FUNC_EXPORTED void Init_popcount(void) {
  rb_ext_ractor_safe(true);

  define_popcount(rb_cString, "popcount", str_popcount);
  define_popcount(rb_cString, "popcount_cpu", str_popcount);
  define_popcount(rb_cString, "popcount_table", str_popcount_table);

  define_popcount(rb_cInteger, "popcount", int_popcount);
  define_popcount(rb_cInteger, "popcount_cpu", int_popcount);
  define_popcount(rb_cInteger, "popcount_table", int_popcount_table);
}
