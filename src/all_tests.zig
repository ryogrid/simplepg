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
    _ = @import("backend/access/heap/heapam.zig");
    _ = @import("backend/access/nbtree/nbtree.zig");
    _ = @import("backend/access/transam/clog.zig");
    _ = @import("backend/access/transam/redo.zig");
    _ = @import("backend/nodes/parsenodes.zig");
    _ = @import("backend/access/transam/control.zig");
    _ = @import("backend/access/transam/xact_record.zig");
    _ = @import("backend/access/transam/xid.zig");
    _ = @import("backend/access/transam/xlog.zig");
    _ = @import("backend/catalog/bootstrap.zig");
    _ = @import("backend/catalog/catalog.zig");
    _ = @import("backend/postmaster/checkpointer.zig");
    _ = @import("backend/storage/buffer/bufmgr.zig");
    _ = @import("backend/storage/lmgr/lwlock.zig");
    _ = @import("backend/storage/page/bufpage.zig");
    _ = @import("backend/storage/smgr/smgr.zig");
    _ = @import("backend/utils/cache/relcache.zig");
    _ = @import("backend/utils/adt/datum.zig");
    _ = @import("backend/utils/adt/types.zig");
    _ = @import("backend/utils/error/elog.zig");
    _ = @import("backend/utils/misc/guc.zig");
    _ = @import("backend/utils/mmgr/memory_context.zig");
    _ = @import("backend/parser/analyze.zig");
    _ = @import("backend/nodes/primnodes.zig");
    _ = @import("backend/optimizer/planner.zig");
    _ = @import("backend/nodes/plannodes.zig");
    _ = @import("backend/executor/executor.zig");
    _ = @import("backend/access/transam/xact.zig");
    _ = @import("backend/catalog/catalog_access.zig");
    _ = @import("backend/commands/ddl.zig");
    _ = @import("backend/tcop/query.zig");
    _ = @import("backend/access/heap/vacuum.zig");
    _ = @import("backend/access/heap/visibilitymap.zig");
    _ = @import("backend/postmaster/autovacuum.zig");
}
