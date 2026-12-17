// Test root: imports every module so `zig build test` compiles and
// runs all unit tests in the tree (build.zig points the test step
// here). Add new modules to this list when they land.

test {
    _ = @import("main.zig");
    _ = @import("backend/parser/parser.zig");
    _ = @import("backend/postmaster/postmaster.zig");
    _ = @import("backend/tcop/backend.zig");
    _ = @import("backend/tcop/dispatch.zig");
    _ = @import("backend/tcop/stub_executor.zig");
    _ = @import("backend/libpq/pqcomm.zig");
    _ = @import("backend/libpq/protocol.zig");
    _ = @import("backend/storage/lmgr/lwlock.zig");
    _ = @import("backend/storage/page/bufpage.zig");
    _ = @import("backend/utils/adt/datum.zig");
    _ = @import("backend/utils/adt/types.zig");
    _ = @import("backend/utils/error/elog.zig");
    _ = @import("backend/utils/misc/guc.zig");
    _ = @import("backend/utils/mmgr/memory_context.zig");
}
