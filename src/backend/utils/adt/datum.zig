//! Datum: the in-memory value carrier (design/06 §8, decision D3 = Option B,
//! tagged union).
//!
//! Unlike PostgreSQL's untagged 8-byte Datum word, simplepg carries values
//! as a tagged union. The tag is a *carrier kind*, coarser than the SQL
//! type: text/varchar/bpchar/name/"char" share `bytes`; int2/int4/oid/xid/
//! cid share `int` (range-checked against the SQL type at formation/input
//! time); timestamp and timestamptz share `timestamp` (microseconds since
//! 2000-01-01 00:00:00, UTC for timestamptz). The SQL type and typmod always
//! travel alongside in TupleDesc / expression metadata, as in PostgreSQL;
//! type-specific semantics (bpchar padding, int2 range, timestamptz zone
//! rendering) are applied based on that metadata, not on the carrier kind.
//!
//! NULL is a value (`null` kind); there are no parallel isnull arrays.
//!
//! Slice lifetime rule (design/06 §8): a `bytes` slice points into its
//! source tuple/slot/page buffer whenever possible (deforming copies
//! nothing) and is valid only while that source is pinned/alive. Code that
//! retains values across executor steps (sort, hash table, materialize,
//! index build) MUST copy the bytes into its own arena — see `dupe`.
//! Conversion to/from on-disk form happens only in tuple formation /
//! deforming and index tuple formation, where alignment, varlena headers
//! and bpchar padding are applied so bytes match PostgreSQL.

const std = @import("std");

pub const Datum = union(enum) {
    null,
    bool: bool,
    /// int2 / int4 / int8 / oid / xid / cid carrier (sign-extended).
    int: i64,
    /// float4 (widened exactly) / float8 carrier.
    float: f64,
    /// text / varchar / bpchar / name / "char" payload, varlena header
    /// stripped. For bpchar the stored padding is retained in the slice;
    /// comparison/output trim trailing spaces per SQL-type semantics.
    bytes: []const u8,
    /// timestamp / timestamptz: microseconds since 2000-01-01 00:00:00
    /// (PostgreSQL epoch). Infinity = maxInt(i64), -infinity = minInt(i64),
    /// matching PostgreSQL's DT_NOBEGIN/DT_NOEND encoding.
    timestamp: i64,

    pub const Kind = std.meta.Tag(Datum);

    /// The NULL value. (Bare `Datum.null` resolves to the tag enum, so
    /// use this constant or a type-ascribed `.null` literal.)
    pub const null_datum: Datum = .null;

    // Constructors ------------------------------------------------------
    pub fn fromBool(v: bool) Datum {
        return .{ .bool = v };
    }
    pub fn fromInt(v: i64) Datum {
        return .{ .int = v };
    }
    pub fn fromFloat(v: f64) Datum {
        return .{ .float = v };
    }
    pub fn fromBytes(v: []const u8) Datum {
        return .{ .bytes = v };
    }
    pub fn fromTimestamp(v: i64) Datum {
        return .{ .timestamp = v };
    }

    // Accessors ---------------------------------------------------------
    pub fn isNull(self: Datum) bool {
        return self == .null;
    }
    /// Accessors panic on kind mismatch: a mismatch is an internal bug
    /// (the SQL type metadata promised this carrier), mirroring how
    /// PostgreSQL would silently misread the Datum word.
    pub fn asBool(self: Datum) bool {
        return self.bool;
    }
    pub fn asInt(self: Datum) i64 {
        return self.int;
    }
    pub fn asFloat(self: Datum) f64 {
        return self.float;
    }
    pub fn asBytes(self: Datum) []const u8 {
        return self.bytes;
    }
    pub fn asTimestamp(self: Datum) i64 {
        return self.timestamp;
    }

    /// Copy retained bytes into `alloc` (see lifetime rule above).
    /// Scalar kinds are returned as-is.
    pub fn dupe(self: Datum, alloc: std.mem.Allocator) !Datum {
        return switch (self) {
            .bytes => |b| .{ .bytes = try alloc.dupe(u8, b) },
            else => self,
        };
    }
};

comptime {
    // Tag + slice payload; copied by value through the executor.
    std.debug.assert(@sizeOf(Datum) <= 24);
}

test "datum basics" {
    const testing = std.testing;
    try testing.expect(Datum.null_datum.isNull());
    try testing.expectEqual(@as(i64, -5), Datum.fromInt(-5).asInt());
    try testing.expect(Datum.fromBool(true).asBool());
    try testing.expectEqual(@as(f64, 1.5), Datum.fromFloat(1.5).asFloat());
    try testing.expectEqualStrings("abc", Datum.fromBytes("abc").asBytes());
    try testing.expectEqual(@as(i64, 42), Datum.fromTimestamp(42).asTimestamp());

    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const src = "hello";
    const d = try Datum.fromBytes(src).dupe(arena.allocator());
    try testing.expectEqualStrings("hello", d.asBytes());
    try testing.expect(d.asBytes().ptr != src.ptr);
}
