-- Run from the repository root with Lua 5.4 or LuaJIT. These tests exercise
-- the plugin actions and rendered controls without a graphical Stwdiu host.
local docs = {
    { title = "Arrival", kind = "text", path = "Act 1.md", words = 100 },
    { title = "Return", kind = "text", path = "Act-1.md", words = 25 },
    { title = "Places", kind = "wiki", path = "Places.md", words = 0 },
}
local now = 1000
local function copy(t)
    if type(t) ~= "table" then return t end
    local out = {}
    for k, v in pairs(t) do out[k] = copy(v) end
    return out
end

local function load_plugin(name)
    local data = {}
    stwdiu = {
        state = {
            get = function(key) return copy(data[key]) end,
            set = function(key, value) data[key] = copy(value) end,
        },
        vault = {
            name = function() return "Story" end,
            list = function() return copy(docs) end,
            stats = function() return { total_words = 125 } end,
            read = function(path)
                for _, doc in ipairs(docs) do if doc.path == path then return doc end end
            end,
        },
        settings = { get = function() return nil end },
        time = {
            timestamp = function() return now end,
            time = function() return "12:00" end,
            date = function() return "2026-01-03" end,
            datetime = function() return "2026-01-03 12:00" end,
        },
        app = { notify = function() end },
        -- Native callbacks below supply already decoded widget events.
        json = { decode = function(value) return value end },
        ui = setmetatable({}, { __index = function(_, kind)
            return function(...) return { kind = kind, ... } end
        end }),
    }
    dofile("plugins/" .. name .. "/main.lua")
    return data
end

local function node(tree, kind, label)
    if type(tree) ~= "table" then return end
    if tree.kind == kind and (not label or tree[1] == label) then return tree end
    for _, child in ipairs(tree) do
        local match = node(child, kind, label)
        if match then return match end
    end
end

local function click(render, label)
    local button = assert(node(render(), "button", label), "Missing button " .. label)
    on_action(button[2], button[3] and button[3].payload)
end

local kb = load_plugin("kanban")
click(render_board, "New card")
on_action("title", "   ")
click(render_board, "Add card")
assert(not kb.store)
on_action("title", "Opening")
on_action("tag", "Urgent")
click(render_board, "Add another")
assert(node(render_board(), "input")[2] == "")
on_action("title", "Ending")
click(render_board, "Add card")
local function columns() return kb.store.boards[1].columns end
local first = columns()[1].cards[1]
assert(first.badge == "Urgent" and #columns()[1].cards == 2)
click(render_board, "Edit")
on_action("title", "Unsaved change")
click(render_board, "Cancel")
assert(columns()[1].cards[1].title == "Opening")
on_action("layout", "drag")
local board = node(render_board(), "kanban")
on_action(board[2].on_move, { card = first.id, column = columns()[2].id, index = 0 })
assert(columns()[2].cards[1].id == first.id)
on_action(board[2].on_open, first.id)
on_action("note", "Start in the forest")
on_action("tag", "Done")
click(render_board, "Save changes")
assert(columns()[2].cards[1].tone == "success")
on_action("layout", "list")
on_action("search", "forest")
assert(node(render_board(), "text", "Opening") and not node(render_board(), "text", "Ending"))
click(render_board, "Import")
on_action("column", columns()[2].id)
click(render_board, "Import all (2)")
assert(#columns()[2].cards == 3)
click(render_board, "Import")
assert(not node(render_board(), "button", "Add"))
click(render_board, "Back to cards")
click(render_board, "Boards & columns")
on_action("column", columns()[2].id)
click(render_board, "Delete column")
click(render_board, "Cancel")
assert(#columns() == 4)
click(render_board, "Delete column")
click(render_board, "Delete")
assert(#columns() == 3 and #columns()[1].cards == 4)
assert(columns()[1].cards[3].path == docs[1].path)
click(render_board, "Back to cards")
on_action("layout", "board")
for i = 5, 23 do
    local cards = columns()[1].cards
    cards[i] = { id = "test-" .. i, title = "Scene " .. i }
end
click(render_board, "View all 23")
click(render_board, "Next")
assert(node(render_board(), "text", "Scene 23"))
click(render_board, "Edit")
click(render_board, "Delete card")
click(render_board, "Cancel")
assert(#columns()[1].cards == 23)
print("Kanban passed")

local canvas = load_plugin("canvas")
click(render_whiteboard, "New note")
on_action("wb_text", "A note")
click(render_whiteboard, "Add note")
local wb = node(render_whiteboard(), "whiteboard")
local initial = wb[1]
initial.shapes[1].w = 900
initial.links[1] = { key = "test-link" }
on_action(wb[2].on_change, initial)
click(render_whiteboard, "Import")
click(render_whiteboard, "Add all (3)")
local imported = node(render_whiteboard(), "whiteboard")[1]
assert(#imported.shapes == 4 and imported.links[1].key == "test-link")
assert(imported.shapes[2].y >= initial.shapes[1].y + initial.shapes[1].h)
assert(imported.shapes[2].key ~= imported.shapes[3].key)
click(render_whiteboard, "Import")
assert(not node(render_whiteboard(), "button", "Add"))
click(render_whiteboard, "Done")
click(render_whiteboard, "Canvases")
click(render_whiteboard, "New canvas")
on_action("wb_text", "Next")
click(render_whiteboard, "Create")
assert(#canvas.canvases.canvases == 2)
click(render_whiteboard, "Canvases")
click(render_whiteboard, "Delete")
click(render_whiteboard, "Delete")
assert(#node(render_whiteboard(), "whiteboard")[1].shapes == 4)

click(render_mindmap, "Add branch")
on_action("mm_text", "Plot")
click(render_mindmap, "Add branch")
local branch = node(render_mindmap(), "mindmap")[1].children[1].key
on_action("mm_add", branch)
on_action("mm_rename", { key = node(render_mindmap(), "mindmap")[2].selected, text = "Act two" })
click(render_mindmap, "Import")
click(render_mindmap, "Add all (3)")
local function topics() return node(render_mindmap(), "mindmap")[1].children end
assert(#topics() == 3 and topics()[1].children[1].text == "Act two")
click(render_mindmap, "Import")
assert(not node(render_mindmap(), "button", "Add"))
click(render_mindmap, "Done")
on_action("mm_remove", branch)
click(render_mindmap, "Cancel")
assert(#topics() == 3)
on_action("mm_remove", branch)
click(render_mindmap, "Delete")
assert(#topics() == 2 and node(render_mindmap(), "mindmap")[2].selected == "root")
print("Canvas and mind map passed")

local sprints = load_plugin("writing-sprints")
on_action("select_preset", "50")
assert(node(render_panel(), "pomodoro")[1].focus == 50)
click(render_panel, "Track words")
stwdiu.document = { kind = "text", path = docs[1].path, words = 150 }
now = now + 120
assert(node(render_page(), "stat", "Net words")[2] == "+50")
click(render_panel, "Discard")
click(render_panel, "Cancel")
click(render_panel, "Finish & log")
assert(sprints.sprints[1].words == 50 and sprints.sprints[1].wpm == 25)
assert(not sprints.active_sprint)
on_action("phase_changed", "short-break")
assert(#sprints.sprints == 1)
click(render_panel, "Track words")
stwdiu.document.words = 140
click(render_panel, "Finish & log")
assert(sprints.sprints[2].words == -10)
for i = 3, 10 do sprints.sprints[i] = copy(sprints.sprints[1]) end
click(render_page, "Older")
assert(#node(render_page(), "table")[2] == 2)
click(render_page, "Clear history")
click(render_page, "Cancel")
assert(#sprints.sprints == 10)
click(render_page, "Clear history")
click(render_page, "Clear history")
assert(not node(render_page(), "table"))
print("Writing sprints passed")
