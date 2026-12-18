//! Type registry and input/output functions for the v1 type set
//! (design/06 §3–§4). OIDs, typlen, typbyval and typalign match
//! PostgreSQL 19 pg_type seed data so tuple bytes and wire type OIDs are
//! compatible. Input/output behavior ports the corresponding PostgreSQL
//! C files (bool.c, int.c/int8.c, float.c, varchar.c, timestamp.c)
//! for the supported subset; error messages follow PostgreSQL wording.
//!
//! Deferred types (numeric, bytea, date, time, interval, ...) are absent
//! from the registry and produce a clean "type does not exist" upstream.

const std = @import("std");
const Datum = @import("datum.zig").Datum;

pub const Oid = u32;

pub const TypeInfo = struct {
    oid: Oid,
    name: []const u8,
    typlen: i16, // -1 = varlena
    typbyval: bool,
    typalign: u8, // 'c' 's' 'i' 'd'
};

pub const BOOLOID: Oid = 16;
pub const CHAROID: Oid = 18; // "char", single byte
pub const NAMEOID: Oid = 19;
pub const INT2VECTOROID: Oid = 22;
pub const INT8OID: Oid = 20;
pub const INT2OID: Oid = 21;
pub const INT4OID: Oid = 23;
pub const TEXTOID: Oid = 25;
pub const OIDOID: Oid = 26;
pub const FLOAT4OID: Oid = 700;
pub const FLOAT8OID: Oid = 701;
pub const BPCHAROID: Oid = 1042;
pub const VARCHAROID: Oid = 1043;
pub const TIMESTAMPOID: Oid = 1114;
pub const TIMESTAMPTZOID: Oid = 1184;
pub const REGPROCOID: Oid = 24;
pub const REGCLASSOID: Oid = 2205;
pub const REGTYPEOID: Oid = 2206;
pub const REGNAMESPACEOID: Oid = 4089;

pub const registry = [_]TypeInfo{
    .{ .oid = BOOLOID, .name = "bool", .typlen = 1, .typbyval = true, .typalign = 'c' },
    .{ .oid = CHAROID, .name = "char", .typlen = 1, .typbyval = true, .typalign = 'c' },
    .{ .oid = NAMEOID, .name = "name", .typlen = 64, .typbyval = false, .typalign = 'c' },
    .{ .oid = INT8OID, .name = "int8", .typlen = 8, .typbyval = true, .typalign = 'd' },
    .{ .oid = INT2OID, .name = "int2", .typlen = 2, .typbyval = true, .typalign = 's' },
    .{ .oid = INT4OID, .name = "int4", .typlen = 4, .typbyval = true, .typalign = 'i' },
    .{ .oid = TEXTOID, .name = "text", .typlen = -1, .typbyval = false, .typalign = 'i' },
    .{ .oid = OIDOID, .name = "oid", .typlen = 4, .typbyval = true, .typalign = 'i' },
    .{ .oid = FLOAT4OID, .name = "float4", .typlen = 4, .typbyval = true, .typalign = 'i' },
    .{ .oid = FLOAT8OID, .name = "float8", .typlen = 8, .typbyval = true, .typalign = 'd' },
    .{ .oid = BPCHAROID, .name = "bpchar", .typlen = -1, .typbyval = false, .typalign = 'i' },
    .{ .oid = VARCHAROID, .name = "varchar", .typlen = -1, .typbyval = false, .typalign = 'i' },
    .{ .oid = TIMESTAMPOID, .name = "timestamp", .typlen = 8, .typbyval = true, .typalign = 'd' },
    .{ .oid = TIMESTAMPTZOID, .name = "timestamptz", .typlen = 8, .typbyval = true, .typalign = 'd' },
    // OID-alias types: stored as a plain OID; name resolution on input
    // and name rendering on output need catalog access and live in the
    // analyzer / executor / wire layers (regclassin/regclassout port).
    .{ .oid = REGPROCOID, .name = "regproc", .typlen = 4, .typbyval = true, .typalign = 'i' },
    .{ .oid = REGCLASSOID, .name = "regclass", .typlen = 4, .typbyval = true, .typalign = 'i' },
    .{ .oid = REGTYPEOID, .name = "regtype", .typlen = 4, .typbyval = true, .typalign = 'i' },
    .{ .oid = REGNAMESPACEOID, .name = "regnamespace", .typlen = 4, .typbyval = true, .typalign = 'i' },
};

pub fn isRegOidType(oid: Oid) bool {
    return oid == REGCLASSOID or oid == REGPROCOID or oid == REGTYPEOID or oid == REGNAMESPACEOID;
}

/// format_type(oid, typmod) for the compiled-in type set (format_type.c
/// port, reduced): PostgreSQL display spelling plus typmod decoration.
/// Returns null for OIDs outside the registry (caller renders NULL;
/// user rowtypes are a documented gap). typmod -1 = undecorated.
pub fn formatTypeName(buf: []u8, oid: Oid, typmod: i32) ?[]const u8 {
    if (lookup(oid) == null) return null;
    const base = pgDisplayName(oid);
    if (typmod >= 0) {
        switch (oid) {
            VARCHAROID, BPCHAROID => return std.fmt.bufPrint(buf, "{s}({d})", .{ base, typmod - 4 }) catch null,
            TIMESTAMPOID, TIMESTAMPTZOID => {
                // format_type prints timestamp(p) without/with time zone.
                const stem = if (oid == TIMESTAMPOID) "timestamp" else "timestamp";
                const zone = if (oid == TIMESTAMPOID) "without time zone" else "with time zone";
                return std.fmt.bufPrint(buf, "{s}({d}) {s}", .{ stem, typmod, zone }) catch null;
            },
            else => {},
        }
    }
    if (base.len > buf.len) return null;
    @memcpy(buf[0..base.len], base);
    return buf[0..base.len];
}

/// A possibly schema-qualified object name as written in regclass /
/// regtype / regproc input (PostgreSQL stringToQualifiedNameList).
pub const QualifiedName = struct {
    schema: ?[]const u8,
    name: []const u8,
};

/// Parse reg* input syntax: `name`, `schema.name`, either part optionally
/// double-quoted ("" escapes a quote, case preserved); unquoted parts
/// fold to lower case. Surrounding whitespace is ignored. Parts are
/// written into `buf` (must hold the input). More than two parts, empty
/// parts, or stray quotes are InvalidInputSyntax, as in PostgreSQL
/// (which reports them as syntax errors in the name; the caller maps
/// the SQLSTATE).
pub fn parseQualifiedName(buf: []u8, s0: []const u8) TypeError!QualifiedName {
    const s = std.mem.trim(u8, s0, " \t\n\r");
    if (s.len == 0 or s.len > buf.len) return error.InvalidInputSyntax;
    var parts: [2][]const u8 = undefined;
    var nparts: usize = 0;
    var out: usize = 0;
    var i: usize = 0;
    while (true) {
        if (nparts >= 2) return error.InvalidInputSyntax;
        while (i < s.len and s[i] == ' ') i += 1;
        const start = out;
        if (i < s.len and s[i] == '"') {
            i += 1;
            var closed = false;
            while (i < s.len) {
                if (s[i] == '"') {
                    if (i + 1 < s.len and s[i + 1] == '"') {
                        buf[out] = '"';
                        out += 1;
                        i += 2;
                    } else {
                        closed = true;
                        i += 1;
                        break;
                    }
                } else {
                    buf[out] = s[i];
                    out += 1;
                    i += 1;
                }
            }
            if (!closed) return error.InvalidInputSyntax;
        } else {
            while (i < s.len and s[i] != '.') {
                const c = s[i];
                if (c == '"' or c == ' ' or c == '\t') break;
                buf[out] = std.ascii.toLower(c);
                out += 1;
                i += 1;
            }
        }
        if (out == start) return error.InvalidInputSyntax;
        parts[nparts] = buf[start..out];
        nparts += 1;
        while (i < s.len and s[i] == ' ') i += 1;
        if (i >= s.len) break;
        if (s[i] != '.') return error.InvalidInputSyntax;
        i += 1;
        if (i >= s.len) return error.InvalidInputSyntax;
    }
    if (nparts == 1) return .{ .schema = null, .name = parts[0] };
    return .{ .schema = parts[0], .name = parts[1] };
}

/// True when reg* input is a plain unsigned OID literal (PostgreSQL
/// accepts a numeric string as the OID itself).
pub fn regOidLiteral(s0: []const u8) ?Oid {
    const s = std.mem.trim(u8, s0, " \t\n\r");
    if (s.len == 0) return null;
    for (s) |c| if (!std.ascii.isDigit(c)) return null;
    return oidIn(s) catch null;
}

pub fn lookup(oid: Oid) ?TypeInfo {
    for (registry) |t| if (t.oid == oid) return t;
    return null;
}

pub const TypeError = error{
    InvalidInputSyntax, // SQLSTATE 22P02
    NumericOutOfRange, // SQLSTATE 22003
    StringTooLong, // SQLSTATE 22001
    DatetimeOutOfRange, // SQLSTATE 22008
    UnsupportedType,
};

/// PostgreSQL-style primary error message for an input failure, written
/// into `buf`. Mirrors e.g. `invalid input syntax for type integer: "x"`.
pub fn inputErrorMessage(buf: []u8, err: TypeError, oid: Oid, input_str: []const u8, typmod: i32) []const u8 {
    const tname = if (lookup(oid)) |t| pgDisplayName(t.oid) else "unknown";
    return switch (err) {
        error.InvalidInputSyntax => std.fmt.bufPrint(buf, "invalid input syntax for type {s}: \"{s}\"", .{ tname, input_str }) catch buf[0..0],
        error.NumericOutOfRange => std.fmt.bufPrint(buf, "value \"{s}\" is out of range for type {s}", .{ input_str, tname }) catch buf[0..0],
        error.StringTooLong => if (typmod >= 0 and (oid == VARCHAROID or oid == BPCHAROID))
            std.fmt.bufPrint(buf, "value too long for type {s}({d})", .{ tname, typmod - 4 }) catch buf[0..0]
        else
            std.fmt.bufPrint(buf, "value too long for type {s}", .{tname}) catch buf[0..0],
        error.DatetimeOutOfRange => std.fmt.bufPrint(buf, "date/time field value out of range: \"{s}\"", .{input_str}) catch buf[0..0],
        error.UnsupportedType => std.fmt.bufPrint(buf, "type with OID {d} does not exist", .{oid}) catch buf[0..0],
    };
}

fn pgDisplayName(oid: Oid) []const u8 {
    return switch (oid) {
        INT2OID => "smallint",
        INT4OID => "integer",
        INT8OID => "bigint",
        FLOAT4OID => "real",
        FLOAT8OID => "double precision",
        VARCHAROID => "character varying",
        BPCHAROID => "character",
        TIMESTAMPOID => "timestamp without time zone",
        TIMESTAMPTZOID => "timestamp with time zone",
        else => if (lookup(oid)) |t| t.name else "unknown",
    };
}

// ---------------------------------------------------------------- bool

/// boolin: accepts t/f/true/false/yes/no/on/off/1/0 with PostgreSQL
/// prefix rules (parse_bool_with_len): any unambiguous prefix of
/// true/false/yes/no/on/off, case-insensitive, surrounding space ignored.
pub fn boolIn(s0: []const u8) TypeError!bool {
    const s = std.mem.trim(u8, s0, " \t\n\r");
    if (s.len == 0) return error.InvalidInputSyntax;
    if (std.mem.eql(u8, s, "1")) return true;
    if (std.mem.eql(u8, s, "0")) return false;
    const words = [_]struct { w: []const u8, v: bool }{
        .{ .w = "true", .v = true },
        .{ .w = "false", .v = false },
        .{ .w = "yes", .v = true },
        .{ .w = "no", .v = false },
        .{ .w = "on", .v = true },
        .{ .w = "off", .v = false },
    };
    // PostgreSQL: 't'/'f'/'y'/'n' single letters; 'o' alone is ambiguous
    // (on/off) and rejected; prefixes of length >= 2 must match a word.
    var matched: ?bool = null;
    for (words) |e| {
        if (s.len <= e.w.len and std.ascii.eqlIgnoreCase(s, e.w[0..s.len])) {
            if (matched != null and matched.? != e.v) return error.InvalidInputSyntax;
            matched = e.v;
        }
    }
    return matched orelse error.InvalidInputSyntax;
}

pub fn boolOut(v: bool) []const u8 {
    return if (v) "t" else "f";
}

// ---------------------------------------------------------------- ints

/// pg_strtoint64-style input: optional surrounding whitespace, sign,
/// decimal or 0x/0o/0b radix prefix (PG 16+), single underscores between
/// digits. Range-checked by caller wrappers.
pub fn intIn(s0: []const u8) TypeError!i64 {
    var s = std.mem.trim(u8, s0, " \t\n\r");
    if (s.len == 0) return error.InvalidInputSyntax;
    var neg = false;
    if (s[0] == '+' or s[0] == '-') {
        neg = s[0] == '-';
        s = s[1..];
        if (s.len == 0) return error.InvalidInputSyntax;
    }
    var base: u8 = 10;
    if (s.len > 2 and s[0] == '0' and (s[1] == 'x' or s[1] == 'X')) {
        base = 16;
        s = s[2..];
    } else if (s.len > 2 and s[0] == '0' and (s[1] == 'o' or s[1] == 'O')) {
        base = 8;
        s = s[2..];
    } else if (s.len > 2 and s[0] == '0' and (s[1] == 'b' or s[1] == 'B')) {
        base = 2;
        s = s[2..];
    }
    if (s.len == 0) return error.InvalidInputSyntax;
    var val: u64 = 0;
    var any = false;
    var prev_digit = false;
    for (s) |c| {
        if (c == '_') {
            if (!prev_digit) return error.InvalidInputSyntax;
            prev_digit = false;
            continue;
        }
        const d = std.fmt.charToDigit(c, base) catch return error.InvalidInputSyntax;
        const mul = @mulWithOverflow(val, base);
        const add = @addWithOverflow(mul[0], d);
        if (mul[1] != 0 or add[1] != 0) return error.NumericOutOfRange;
        val = add[0];
        any = true;
        prev_digit = true;
    }
    if (!any or !prev_digit) return error.InvalidInputSyntax;
    if (neg) {
        if (val > 9223372036854775808) return error.NumericOutOfRange;
        if (val == 9223372036854775808) return std.math.minInt(i64);
        return -@as(i64, @intCast(val));
    }
    if (val > std.math.maxInt(i64)) return error.NumericOutOfRange;
    return @intCast(val);
}

pub fn int2In(s: []const u8) TypeError!i16 {
    const v = try intIn(s);
    if (v < std.math.minInt(i16) or v > std.math.maxInt(i16)) return error.NumericOutOfRange;
    return @intCast(v);
}
pub fn int4In(s: []const u8) TypeError!i32 {
    const v = try intIn(s);
    if (v < std.math.minInt(i32) or v > std.math.maxInt(i32)) return error.NumericOutOfRange;
    return @intCast(v);
}
pub fn int8In(s: []const u8) TypeError!i64 {
    return intIn(s);
}
pub fn oidIn(s: []const u8) TypeError!Oid {
    const v = try intIn(s);
    if (v < 0 or v > std.math.maxInt(u32)) return error.NumericOutOfRange;
    return @intCast(v);
}

pub fn intOut(buf: []u8, v: i64) []const u8 {
    return std.fmt.bufPrint(buf, "{d}", .{v}) catch unreachable;
}

// ---------------------------------------------------------------- floats

/// float8in: PostgreSQL accepts decimal/scientific plus Infinity,
/// -Infinity, NaN (case-insensitive, also 'inf'). Underscores between
/// digits accepted (PG 16+). Overflow to infinity from a finite literal
/// is an error in PostgreSQL ("... is out of range for type double
/// precision"); underflow to zero likewise errors only if the literal
/// is nonzero and rounds to zero... (PG checks errno ERANGE both ways
/// with a special case; simplified here, flagged in report.)
pub fn float8In(s0: []const u8) TypeError!f64 {
    const s = std.mem.trim(u8, s0, " \t\n\r");
    if (s.len == 0) return error.InvalidInputSyntax;
    if (std.ascii.eqlIgnoreCase(s, "infinity") or std.ascii.eqlIgnoreCase(s, "+infinity") or
        std.ascii.eqlIgnoreCase(s, "inf") or std.ascii.eqlIgnoreCase(s, "+inf"))
        return std.math.inf(f64);
    if (std.ascii.eqlIgnoreCase(s, "-infinity") or std.ascii.eqlIgnoreCase(s, "-inf"))
        return -std.math.inf(f64);
    if (std.ascii.eqlIgnoreCase(s, "nan")) return std.math.nan(f64);
    // Validate shape loosely, then let parseFloat do exact conversion.
    var cleaned: [512]u8 = undefined;
    if (s.len > cleaned.len) return error.InvalidInputSyntax;
    var n: usize = 0;
    var prev_digit = false;
    for (s) |c| {
        if (c == '_') {
            if (!prev_digit) return error.InvalidInputSyntax;
            prev_digit = false;
            continue;
        }
        cleaned[n] = c;
        n += 1;
        prev_digit = std.ascii.isDigit(c);
    }
    const v = std.fmt.parseFloat(f64, cleaned[0..n]) catch return error.InvalidInputSyntax;
    if (std.math.isInf(v)) return error.NumericOutOfRange; // finite literal overflowed
    return v;
}

pub fn float4In(s: []const u8) TypeError!f32 {
    const v = try float8In(s);
    if (std.math.isNan(v)) return std.math.nan(f32);
    if (std.math.isInf(v)) return if (v > 0) std.math.inf(f32) else -std.math.inf(f32);
    const r: f32 = @floatCast(v);
    if (std.math.isInf(r)) return error.NumericOutOfRange;
    return r;
}

/// Shortest-roundtrip float output, PostgreSQL style (extra_float_digits
/// default): plain decimal for exponents in [-4, 15] roughly as PG's
/// Ryu d2s + format_float produces, else scientific `d.ddde±XX` with at
/// least two exponent digits. Special values: Infinity/-Infinity/NaN.
/// NOTE: exact PG formatting thresholds/corpus equivalence still needs
/// verification against the oracle (design/06 open question 10).
pub fn float8Out(buf: []u8, v: f64) []const u8 {
    if (std.math.isNan(v)) return "NaN";
    if (std.math.isInf(v)) return if (v > 0) "Infinity" else "-Infinity";
    if (v == 0) return if (std.math.signbit(v)) "-0" else "0";
    // Find shortest scientific representation that round-trips.
    var tmp: [64]u8 = undefined;
    var digits_buf: [24]u8 = undefined;
    var ndigits: usize = 0;
    var exp10: i32 = 0; // value = d.ddd * 10^exp10
    var prec: usize = 0;
    while (prec <= 17) : (prec += 1) {
        const s = std.fmt.bufPrint(&tmp, "{e:.[1]}", .{ v, prec }) catch unreachable;
        const back = std.fmt.parseFloat(f64, s) catch unreachable;
        if (back == v) {
            // s like "-1.2345e6" or "5e-3"
            const epos = std.mem.indexOfScalar(u8, s, 'e').?;
            exp10 = std.fmt.parseInt(i32, s[epos + 1 ..], 10) catch unreachable;
            for (s[0..epos]) |c| {
                if (std.ascii.isDigit(c)) {
                    digits_buf[ndigits] = c;
                    ndigits += 1;
                }
            }
            break;
        }
    }
    const neg = v < 0;
    const digits = digits_buf[0..ndigits];
    var out = std.Io.Writer.fixed(buf);
    const w = &out;
    if (neg) w.writeByte('-') catch unreachable;
    if (exp10 >= -4 and exp10 < 16) {
        // Decimal notation.
        if (exp10 >= 0) {
            const int_digits: usize = @intCast(exp10 + 1);
            if (ndigits <= int_digits) {
                w.writeAll(digits) catch unreachable;
                w.splatByteAll('0', int_digits - ndigits) catch unreachable;
            } else {
                w.writeAll(digits[0..int_digits]) catch unreachable;
                w.writeByte('.') catch unreachable;
                w.writeAll(digits[int_digits..]) catch unreachable;
            }
        } else {
            w.writeAll("0.") catch unreachable;
            w.splatByteAll('0', @intCast(-exp10 - 1)) catch unreachable;
            w.writeAll(digits) catch unreachable;
        }
    } else {
        // Scientific: d[.ddd]e±XX (PG keeps at least one fractional digit
        // only when needed; e.g. 1e+20, 1.5e+20).
        w.writeByte(digits[0]) catch unreachable;
        if (ndigits > 1) {
            w.writeByte('.') catch unreachable;
            w.writeAll(digits[1..]) catch unreachable;
        }
        w.print("e{c}{d:0>2}", .{ @as(u8, if (exp10 < 0) '-' else '+'), @abs(exp10) }) catch unreachable;
    }
    return out.buffered();
}

pub fn float4Out(buf: []u8, v: f32) []const u8 {
    if (std.math.isNan(v)) return "NaN";
    if (std.math.isInf(v)) return if (v > 0) "Infinity" else "-Infinity";
    // Shortest f32 round-trip via the f64 path on the exact widened value
    // can produce excess digits; search precision against f32 instead.
    var tmp: [64]u8 = undefined;
    var prec: usize = 0;
    while (prec <= 9) : (prec += 1) {
        const s = std.fmt.bufPrint(&tmp, "{e:.[1]}", .{ @as(f64, v), prec }) catch unreachable;
        const back = std.fmt.parseFloat(f32, s) catch unreachable;
        if (back == v) break;
    }
    // Reuse float8Out formatting on the shortest decimal found: parse the
    // scientific string back to f64 (exact for <=9 digits) and format.
    const s = std.fmt.bufPrint(&tmp, "{e:.[1]}", .{ @as(f64, v), prec }) catch unreachable;
    const as64 = std.fmt.parseFloat(f64, s) catch unreachable;
    if (as64 == 0) return if (std.math.signbit(v)) "-0" else "0";
    return float8Out(buf, as64);
}

// ---------------------------------------------------------------- strings

/// bpchar/varchar typmod application on assignment cast (varchar.c
/// bpchar()/varchar()): typmod is length+4 (VARHDRSZ) as in PostgreSQL,
/// -1 = no limit. Over-length: truncate if excess is all spaces, else
/// error 22001. bpchar pads with spaces to the declared length.
/// Result written into `buf`; returns the stored payload (headerless).
pub fn bpcharApplyTypmod(buf: []u8, s: []const u8, typmod: i32, pad: bool) TypeError![]const u8 {
    if (typmod < 0) {
        if (s.len > buf.len) return error.StringTooLong;
        @memcpy(buf[0..s.len], s);
        return buf[0..s.len];
    }
    const maxlen: usize = @intCast(typmod - 4);
    var len = s.len;
    if (len > maxlen) {
        // Excess must be all spaces (character count == byte count here;
        // multibyte-aware counting is a later refinement).
        for (s[maxlen..]) |c| if (c != ' ') return error.StringTooLong;
        len = maxlen;
    }
    const outlen = if (pad) maxlen else len;
    if (outlen > buf.len) return error.StringTooLong;
    @memcpy(buf[0..len], s[0..len]);
    if (pad and maxlen > len) @memset(buf[len..maxlen], ' ');
    return buf[0..outlen];
}

/// bpcharout: trailing spaces are trimmed on output.
pub fn bpcharOut(s: []const u8) []const u8 {
    return std.mem.trimEnd(u8, s, " ");
}

/// bpchar comparison semantics: trailing spaces insignificant.
pub fn bpcharCmp(a: []const u8, b: []const u8) std.math.Order {
    return std.mem.order(u8, bpcharOut(a), bpcharOut(b));
}

// ---------------------------------------------------------------- timestamp

pub const TIMESTAMP_EPOCH_DAYS: i64 = 10957; // 2000-01-01 since 1970-01-01
pub const DT_NOBEGIN: i64 = std.math.minInt(i64); // -infinity
pub const DT_NOEND: i64 = std.math.maxInt(i64); // infinity

const Civil = struct { year: i64, month: u32, day: u32 };

/// Howard Hinnant's civil-from-days algorithm; days since 1970-01-01.
fn civilFromDays(z0: i64) Civil {
    const z = z0 + 719468;
    const era = @divFloor(z, 146097);
    const doe: u64 = @intCast(z - era * 146097);
    const yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365;
    const y = @as(i64, @intCast(yoe)) + era * 400;
    const doy = doe - (365 * yoe + yoe / 4 - yoe / 100);
    const mp = (5 * doy + 2) / 153;
    const d = doy - (153 * mp + 2) / 5 + 1;
    const m = if (mp < 10) mp + 3 else mp - 9;
    return .{ .year = y + @intFromBool(m <= 2), .month = @intCast(m), .day = @intCast(d) };
}

fn daysFromCivil(y0: i64, m: u32, d: u32) i64 {
    const y = y0 - @intFromBool(m <= 2);
    const era = @divFloor(y, 400);
    const yoe: u64 = @intCast(y - era * 400);
    const mp: u64 = if (m > 2) m - 3 else m + 9;
    const doy = (153 * mp + 2) / 5 + d - 1;
    const doe = yoe * 365 + yoe / 4 - yoe / 100 + doy;
    return era * 146097 + @as(i64, @intCast(doe)) - 719468;
}

fn isLeap(y: i64) bool {
    return (@mod(y, 4) == 0 and @mod(y, 100) != 0) or @mod(y, 400) == 0;
}

/// timestamp input, ISO subset (design/06 §4): YYYY-MM-DD[ HH:MM:SS[.f]],
/// 'epoch', 'infinity', '-infinity'. For timestamptz an optional zone
/// offset (+HH[:MM[:SS]] / Z) is accepted and converted to UTC; without
/// offset the value is taken as UTC (session TimeZone handling is
/// minimal/UTC in v1, design/06 open question 9).
pub fn timestampIn(s0: []const u8, with_tz: bool) TypeError!i64 {
    const s = std.mem.trim(u8, s0, " \t\n\r");
    if (std.ascii.eqlIgnoreCase(s, "infinity")) return DT_NOEND;
    if (std.ascii.eqlIgnoreCase(s, "-infinity")) return DT_NOBEGIN;
    if (std.ascii.eqlIgnoreCase(s, "epoch")) return -TIMESTAMP_EPOCH_DAYS * 86400 * 1_000_000;

    var rest = s;
    const year = try parseNDigits(&rest, 4, 6);
    if (rest.len == 0 or rest[0] != '-') return error.InvalidInputSyntax;
    rest = rest[1..];
    const month = try parseNDigits(&rest, 1, 2);
    if (rest.len == 0 or rest[0] != '-') return error.InvalidInputSyntax;
    rest = rest[1..];
    const day = try parseNDigits(&rest, 1, 2);

    var hour: i64 = 0;
    var min: i64 = 0;
    var sec: i64 = 0;
    var usec: i64 = 0;
    if (rest.len > 0 and (rest[0] == ' ' or rest[0] == 'T')) {
        rest = std.mem.trimStart(u8, rest, " T");
        hour = try parseNDigits(&rest, 1, 2);
        if (rest.len == 0 or rest[0] != ':') return error.InvalidInputSyntax;
        rest = rest[1..];
        min = try parseNDigits(&rest, 1, 2);
        if (rest.len > 0 and rest[0] == ':') {
            rest = rest[1..];
            sec = try parseNDigits(&rest, 1, 2);
            if (rest.len > 0 and rest[0] == '.') {
                rest = rest[1..];
                var scale: i64 = 100000;
                var any = false;
                while (rest.len > 0 and std.ascii.isDigit(rest[0])) {
                    if (scale > 0) {
                        usec += (rest[0] - '0') * scale;
                        scale = @divTrunc(scale, 10);
                    }
                    rest = rest[1..];
                    any = true;
                }
                if (!any) return error.InvalidInputSyntax;
            }
        }
    }

    var tz_offset_sec: i64 = 0;
    rest = std.mem.trimStart(u8, rest, " ");
    if (rest.len > 0) {
        if (!with_tz) return error.InvalidInputSyntax;
        if (rest[0] == 'Z' or rest[0] == 'z') {
            rest = rest[1..];
        } else if (rest[0] == '+' or rest[0] == '-') {
            const sign: i64 = if (rest[0] == '-') -1 else 1;
            rest = rest[1..];
            const th = try parseNDigits(&rest, 1, 2);
            var tm: i64 = 0;
            var ts: i64 = 0;
            if (rest.len > 0 and rest[0] == ':') {
                rest = rest[1..];
                tm = try parseNDigits(&rest, 1, 2);
                if (rest.len > 0 and rest[0] == ':') {
                    rest = rest[1..];
                    ts = try parseNDigits(&rest, 1, 2);
                }
            } else if (rest.len >= 2 and std.ascii.isDigit(rest[0])) {
                tm = try parseNDigits(&rest, 2, 2);
            }
            if (th > 15 or tm > 59 or ts > 59) return error.DatetimeOutOfRange;
            tz_offset_sec = sign * (th * 3600 + tm * 60 + ts);
        } else return error.InvalidInputSyntax;
        rest = std.mem.trimStart(u8, rest, " ");
        if (rest.len > 0) return error.InvalidInputSyntax;
    }

    if (month < 1 or month > 12) return error.DatetimeOutOfRange;
    const mdays = [_]u32{ 31, if (isLeap(year)) 29 else 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 };
    if (day < 1 or day > mdays[@intCast(month - 1)]) return error.DatetimeOutOfRange;
    if (hour > 24 or min > 59 or sec > 60) return error.DatetimeOutOfRange;
    if (hour == 24 and (min != 0 or sec != 0 or usec != 0)) return error.DatetimeOutOfRange;

    const days = daysFromCivil(year, @intCast(month), @intCast(day)) - TIMESTAMP_EPOCH_DAYS;
    var total_us = ((days * 24 + hour) * 3600 + min * 60 + sec) * 1_000_000 + usec;
    total_us -= tz_offset_sec * 1_000_000;
    // PostgreSQL timestamp range: 4713 BC .. 294276 AD; i64 µs is the cap.
    return total_us;
}

fn parseNDigits(rest: *[]const u8, min_digits: usize, max_digits: usize) TypeError!i64 {
    var v: i64 = 0;
    var n: usize = 0;
    while (n < max_digits and rest.len > 0 and std.ascii.isDigit(rest.*[0])) {
        v = v * 10 + (rest.*[0] - '0');
        rest.* = rest.*[1..];
        n += 1;
    }
    if (n < min_digits) return error.InvalidInputSyntax;
    return v;
}

/// timestamp output, ISO DateStyle: YYYY-MM-DD HH:MM:SS[.ffffff]
/// (fraction trailing zeros trimmed, as PostgreSQL). timestamptz appends
/// the UTC offset "+00" (v1 renders in UTC; see timestampIn note).
pub fn timestampOut(buf: []u8, v: i64, with_tz: bool) []const u8 {
    if (v == DT_NOEND) return "infinity";
    if (v == DT_NOBEGIN) return "-infinity";
    const total_sec = @divFloor(v, 1_000_000);
    const usec: u32 = @intCast(v - total_sec * 1_000_000);
    const days = @divFloor(total_sec, 86400);
    const tod = total_sec - days * 86400;
    const c = civilFromDays(days + TIMESTAMP_EPOCH_DAYS);
    const hh: u32 = @intCast(@divFloor(tod, 3600));
    const mm: u32 = @intCast(@divFloor(@mod(tod, 3600), 60));
    const ss: u32 = @intCast(@mod(tod, 60));
    var frac_buf: [8]u8 = undefined;
    var frac: []const u8 = "";
    if (usec != 0) {
        const f = std.fmt.bufPrint(&frac_buf, ".{d:0>6}", .{usec}) catch unreachable;
        frac = std.mem.trimEnd(u8, f, "0");
    }
    const tz: []const u8 = if (with_tz) "+00" else "";
    if (c.year >= 0 and c.year <= 9999) {
        return std.fmt.bufPrint(buf, "{d:0>4}-{d:0>2}-{d:0>2} {d:0>2}:{d:0>2}:{d:0>2}{s}{s}", .{ @as(u32, @intCast(c.year)), c.month, c.day, hh, mm, ss, frac, tz }) catch unreachable;
    }
    // Years outside 0..9999: PostgreSQL prints e.g. 12000-01-01 / 0001-01-01 BC.
    if (c.year > 9999) {
        return std.fmt.bufPrint(buf, "{d}-{d:0>2}-{d:0>2} {d:0>2}:{d:0>2}:{d:0>2}{s}{s}", .{ c.year, c.month, c.day, hh, mm, ss, frac, tz }) catch unreachable;
    }
    return std.fmt.bufPrint(buf, "{d:0>4}-{d:0>2}-{d:0>2} {d:0>2}:{d:0>2}:{d:0>2}{s}{s} BC", .{ @as(u32, @intCast(1 - c.year)), c.month, c.day, hh, mm, ss, frac, tz }) catch unreachable;
}

// ---------------------------------------------------------------- generic IO

/// typinput dispatch. `buf` backs bytes results (text/varchar/bpchar/name)
/// and must be at least max(s.len, typmod-4) when typmod > 4: bpchar
/// input pads short values to the declared length, and an undersized
/// buf surfaces as a spurious StringTooLong.
pub fn input(oid: Oid, s: []const u8, typmod: i32, buf: []u8) TypeError!Datum {
    return switch (oid) {
        BOOLOID => Datum.fromBool(try boolIn(s)),
        CHAROID => blk: {
            if (s.len > buf.len or s.len > 1) break :blk Datum.fromBytes(s[0..@min(s.len, 1)]);
            break :blk Datum.fromBytes(s);
        },
        NAMEOID => blk: {
            const n = @min(s.len, 63); // NAMEDATALEN-1
            if (n > buf.len) return error.StringTooLong;
            @memcpy(buf[0..n], s[0..n]);
            break :blk Datum.fromBytes(buf[0..n]);
        },
        INT2OID => Datum.fromInt(try int2In(s)),
        INT4OID => Datum.fromInt(try int4In(s)),
        INT8OID => Datum.fromInt(try int8In(s)),
        OIDOID, REGPROCOID, REGCLASSOID, REGTYPEOID, REGNAMESPACEOID => Datum.fromInt(try oidIn(s)),
        FLOAT4OID => Datum.fromFloat(try float4In(s)),
        FLOAT8OID => Datum.fromFloat(try float8In(s)),
        TEXTOID => blk: {
            if (s.len > buf.len) return error.StringTooLong;
            @memcpy(buf[0..s.len], s);
            break :blk Datum.fromBytes(buf[0..s.len]);
        },
        VARCHAROID => Datum.fromBytes(try bpcharApplyTypmod(buf, s, typmod, false)),
        BPCHAROID => Datum.fromBytes(try bpcharApplyTypmod(buf, s, typmod, true)),
        TIMESTAMPOID => Datum.fromTimestamp(try timestampIn(s, false)),
        TIMESTAMPTZOID => Datum.fromTimestamp(try timestampIn(s, true)),
        else => error.UnsupportedType,
    };
}

/// typoutput dispatch into `buf`.
pub fn output(oid: Oid, d: Datum, buf: []u8) TypeError![]const u8 {
    if (d.isNull()) return "";
    return switch (oid) {
        BOOLOID => boolOut(d.asBool()),
        CHAROID => std.mem.sliceTo(d.asBytes(), 0),
        NAMEOID, TEXTOID, VARCHAROID => d.asBytes(),
        BPCHAROID => bpcharOut(d.asBytes()),
        INT2OID, INT4OID, INT8OID, OIDOID, REGPROCOID, REGCLASSOID, REGTYPEOID, REGNAMESPACEOID => intOut(buf, d.asInt()),
        FLOAT4OID => float4Out(buf, @floatCast(d.asFloat())),
        FLOAT8OID => float8Out(buf, d.asFloat()),
        TIMESTAMPOID => timestampOut(buf, d.asTimestamp(), false),
        TIMESTAMPTZOID => timestampOut(buf, d.asTimestamp(), true),
        else => error.UnsupportedType,
    };
}

// ---------------------------------------------------------------- tests

test "registry" {
    const t = std.testing;
    try t.expectEqual(@as(i16, -1), lookup(TEXTOID).?.typlen);
    try t.expectEqual(@as(u8, 'd'), lookup(INT8OID).?.typalign);
    try t.expect(lookup(1700) == null); // numeric deferred
}

test "bool io" {
    const t = std.testing;
    try t.expect(try boolIn("t"));
    try t.expect(try boolIn(" TRUE "));
    try t.expect(try boolIn("yes"));
    try t.expect(try boolIn("on"));
    try t.expect(try boolIn("1"));
    try t.expect(!try boolIn("f"));
    try t.expect(!try boolIn("off"));
    try t.expect(!try boolIn("n"));
    try t.expectError(error.InvalidInputSyntax, boolIn("o")); // ambiguous
    try t.expectError(error.InvalidInputSyntax, boolIn("maybe"));
    try t.expectEqualStrings("t", boolOut(true));
}

test "int io" {
    const t = std.testing;
    try t.expectEqual(@as(i32, -42), try int4In(" -42 "));
    try t.expectEqual(@as(i32, 255), try int4In("0xff"));
    try t.expectEqual(@as(i32, 8), try int4In("0o10"));
    try t.expectEqual(@as(i32, 5), try int4In("0b101"));
    try t.expectEqual(@as(i32, 1000000), try int4In("1_000_000"));
    try t.expectEqual(std.math.minInt(i64), try int8In("-9223372036854775808"));
    try t.expectError(error.NumericOutOfRange, int4In("2147483648"));
    try t.expectError(error.NumericOutOfRange, int2In("32768"));
    try t.expectError(error.InvalidInputSyntax, int4In("12x"));
    try t.expectError(error.InvalidInputSyntax, int4In(""));
    try t.expectError(error.InvalidInputSyntax, int4In("1__2"));
    var buf: [32]u8 = undefined;
    try t.expectEqualStrings("-9223372036854775808", intOut(&buf, std.math.minInt(i64)));
}

test "float io roundtrip" {
    const t = std.testing;
    var buf: [64]u8 = undefined;
    const cases = [_]f64{ 0, 1, -1, 1.5, 0.1, 3.141592653589793, 1e20, 1e-5, 123456.789, 1e15, 1e16, 2.5e-10, 100, 0.0001 };
    for (cases) |v| {
        const s = float8Out(&buf, v);
        try t.expectEqual(v, try float8In(s));
    }
    try t.expectEqualStrings("1.5", float8Out(&buf, 1.5));
    try t.expectEqualStrings("0.1", float8Out(&buf, 0.1));
    try t.expectEqualStrings("Infinity", float8Out(&buf, std.math.inf(f64)));
    try t.expectEqualStrings("NaN", float8Out(&buf, std.math.nan(f64)));
    try t.expect(std.math.isInf(try float8In("Infinity")));
    try t.expect(std.math.isNan(try float8In("nan")));
    try t.expectError(error.NumericOutOfRange, float8In("1e400"));
    try t.expectError(error.InvalidInputSyntax, float8In("abc"));
    // float4 shortest
    try t.expectEqualStrings("0.1", float4Out(&buf, 0.1));
    try t.expectEqual(@as(f32, 1.5), try float4In("1.5"));
}

test "bpchar/varchar typmod" {
    const t = std.testing;
    var buf: [128]u8 = undefined;
    // char(5): typmod = 5+4
    try t.expectEqualStrings("ab   ", try bpcharApplyTypmod(&buf, "ab", 9, true));
    try t.expectEqualStrings("abcde", try bpcharApplyTypmod(&buf, "abcde  ", 9, true));
    try t.expectError(error.StringTooLong, bpcharApplyTypmod(&buf, "abcdef", 9, true));
    try t.expectEqualStrings("ab", try bpcharApplyTypmod(&buf, "ab", 9, false));
    try t.expectEqualStrings("ab", bpcharOut("ab   "));
    try t.expect(bpcharCmp("ab  ", "ab") == .eq);
    try t.expect(bpcharCmp("ab", "abc") == .lt);
}

test "timestamp io" {
    const t = std.testing;
    var buf: [64]u8 = undefined;
    try t.expectEqual(@as(i64, 0), try timestampIn("2000-01-01 00:00:00", false));
    try t.expectEqualStrings("2000-01-01 00:00:00", timestampOut(&buf, 0, false));
    const v = try timestampIn("2026-12-18 05:10:30.123456", false);
    try t.expectEqualStrings("2026-12-18 05:10:30.123456", timestampOut(&buf, v, false));
    const v2 = try timestampIn("2026-12-18 05:10:30.120000", false);
    try t.expectEqualStrings("2026-12-18 05:10:30.12", timestampOut(&buf, v2, false));
    // leap day + pre-epoch
    const v3 = try timestampIn("1999-12-31 23:59:59", false);
    try t.expectEqual(@as(i64, -1_000_000), v3);
    try t.expectEqualStrings("2024-02-29 12:00:00", timestampOut(&buf, try timestampIn("2024-02-29 12:00:00", false), false));
    try t.expectError(error.DatetimeOutOfRange, timestampIn("2023-02-29 00:00:00", false));
    try t.expectError(error.DatetimeOutOfRange, timestampIn("2026-13-01", false));
    // timestamptz offset conversion to UTC
    const vz = try timestampIn("2026-12-18 14:00:00+09", true);
    try t.expectEqualStrings("2026-12-18 05:00:00+00", timestampOut(&buf, vz, true));
    try t.expectEqual(DT_NOEND, try timestampIn("infinity", false));
    try t.expectEqualStrings("-infinity", timestampOut(&buf, DT_NOBEGIN, false));
    try t.expectEqualStrings("1970-01-01 00:00:00", timestampOut(&buf, try timestampIn("epoch", false), false));
}

test "generic input/output dispatch" {
    const t = std.testing;
    var buf: [256]u8 = undefined;
    var obuf: [256]u8 = undefined;
    const d = try input(INT4OID, "42", -1, &buf);
    try t.expectEqualStrings("42", try output(INT4OID, d, &obuf));
    const c = try input(BPCHAROID, "ab", 9, &buf); // char(5)
    try t.expectEqualStrings("ab   ", c.asBytes()); // stored padded
    try t.expectEqualStrings("ab", try output(BPCHAROID, c, &obuf)); // output trimmed
    try t.expectError(error.UnsupportedType, input(1700, "1.5", -1, &buf));
    var ebuf: [128]u8 = undefined;
    try t.expectEqualStrings(
        "invalid input syntax for type integer: \"x\"",
        inputErrorMessage(&ebuf, error.InvalidInputSyntax, INT4OID, "x", -1),
    );
}

test "reg name parsing and format_type" {
    const t = std.testing;
    var buf: [128]u8 = undefined;
    const q1 = try parseQualifiedName(&buf, "pgbench_branches");
    try t.expect(q1.schema == null);
    try t.expectEqualStrings("pgbench_branches", q1.name);
    const q2 = try parseQualifiedName(&buf, "Public.\"My Table\"");
    try t.expectEqualStrings("public", q2.schema.?);
    try t.expectEqualStrings("My Table", q2.name);
    const q3 = try parseQualifiedName(&buf, "\"a\"\"b\"");
    try t.expectEqualStrings("a\"b", q3.name);
    try t.expectError(error.InvalidInputSyntax, parseQualifiedName(&buf, "a.b.c"));
    try t.expectError(error.InvalidInputSyntax, parseQualifiedName(&buf, ""));
    try t.expectError(error.InvalidInputSyntax, parseQualifiedName(&buf, "\"unterminated"));
    try t.expectEqual(@as(?Oid, 16384), regOidLiteral(" 16384 "));
    try t.expect(regOidLiteral("12x") == null);
    var fbuf: [128]u8 = undefined;
    try t.expectEqualStrings("integer", formatTypeName(&fbuf, INT4OID, -1).?);
    try t.expectEqualStrings("character varying(10)", formatTypeName(&fbuf, VARCHAROID, 14).?);
    try t.expectEqualStrings("character(88)", formatTypeName(&fbuf, BPCHAROID, 92).?);
    try t.expectEqualStrings("timestamp(3) without time zone", formatTypeName(&fbuf, TIMESTAMPOID, 3).?);
    try t.expectEqualStrings("regclass", formatTypeName(&fbuf, REGCLASSOID, -1).?);
    try t.expect(formatTypeName(&fbuf, 99999, -1) == null);
    // reg* input/output at this layer is numeric only.
    const d = try input(REGCLASSOID, "1259", -1, &buf);
    try t.expectEqualStrings("1259", try output(REGCLASSOID, d, &fbuf));
}
