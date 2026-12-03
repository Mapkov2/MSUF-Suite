local _, content = ...
local options = assert(MSUFSuite.Menu.EditorNamespace)
setmetatable(content, { __index = options, __newindex = options })
options.BeginEditorContent()
