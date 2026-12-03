local root = assert(arg[1])
local fixture = assert(io.open(root .. "/tools/tests/suite_bh3_state_navigation_fixture.lua", "rb"))
local checks = fixture:read("*a")
fixture:close()
dofile(root .. "/tools/tests/suite_bh3_state_support.lua").Run("suite_nameplates_preview_truth_contract.lua", checks,
    "-- 1. Off is not drawn")
