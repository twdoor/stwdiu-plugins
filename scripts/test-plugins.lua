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
    local data, encoded = {}, {}
    stwdiu = {
        state = {
            get = function(key) return copy(data[key]) end,
            set = function(key, value) data[key] = copy(value) end,
        },
        vault = {
            name = function() return "Story" end,
            list = function() return copy(docs) end,
            wikilink = function(path) return "[[" .. path .. "]]" end,
            stats = function() return { plain_words = 125 } end,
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
        editor = { set_text = function(text) stwdiu.document.text = text end },
        -- Native callbacks supply decoded events. Round-trip canvas snapshots by value.
        json = {
            encode = function(value)
                encoded[#encoded + 1] = copy(value)
                return tostring(#encoded)
            end,
            decode = function(value)
                if type(value) == "table" then return copy(value) end
                return copy(assert(encoded[tonumber(value)]))
            end,
        },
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
local starter = assert(io.open("plugins/kanban/board.md"))
stwdiu.document = {
    template_id = "official.kanban.board", path = "Boards/Story.md",
    text = "# Story\n\n" .. starter:read("*a") .. "\nA short note.\n\n```md\n## Example\n- [ ] Example\n```\n",
}
starter:close()
local function lists()
    local board = render_board()
    assert(board.kind == "kanban" and board[2].id == stwdiu.document.path)
    return board[1]
end

local function change(event)
    on_action(render_board()[2].on_change, event)
end

assert(#lists() == 3 and lists()[1].title == "To do")
change({kind = "add_card", column = "1", title = " "})
assert(#lists()[1].cards == 0)
change({kind = "add_card", column = "1", title = "Opening #Draft"})
change({kind = "add_card", column = "1", title = "Finale"})
local first = lists()[1].cards[1]
assert(first.title == "Opening" and first.badge == "Draft" and first.edit_text == "Opening #Draft")
change({kind = "edit_card", card = first.id, title = "Read [[Arrival]] and [[Act-1.md|Return]]", detail = "At dawn"})
assert(lists()[1].cards[1].title == "Read [[Arrival]] and [[Act-1.md|Return]]")
change({kind = "toggle_card", card = first.id})
change({kind = "move_card", card = first.id, column = "1", index = 1})
assert(lists()[1].cards[2].checked and lists()[1].cards[2].detail == "At dawn")
change({kind = "move_card", card = lists()[1].cards[2].id, column = "3", index = 0})
assert(lists()[3].cards[1].title == "Read [[Arrival]] and [[Act-1.md|Return]]" and #lists()[1].cards == 1)
change({kind = "move_card", card = lists()[3].cards[1].id, column = "1", index = 0})
assert(lists()[1].cards[1].detail == "At dawn" and #lists()[3].cards == 0)
local before_col = stwdiu.document.text
change({kind = "add_column", title = "More"})
change({kind = "edit_column", column = "4", title = "Later"})
assert(lists()[4].title == "Later")
change({kind = "delete_column", column = "1"})
assert(#lists() == 4)
change({kind = "delete_column", column = "4"})
assert(stwdiu.document.text == before_col)
change({kind = "delete_card", card = lists()[1].cards[1].id})
assert(#lists() == 3 and lists()[1].cards[1].title == "Finale")
assert(stwdiu.document.text:find("A short note.\n\n```md\n## Example\n- [ ] Example\n```", 1, true))
assert(not stwdiu.document.text:find("At dawn") and not next(kb))
local source = stwdiu.document.text
stwdiu.document.template_id = nil
on_action("change", {kind = "add_column", title = "Unrelated"})
assert(stwdiu.document.text == source)

load_plugin("canvas")
local function drawing(kind, data)
    stwdiu.document = {
        template_id = "official.canvas." .. kind, title = "Ideas", path = kind .. ".md",
        text = "# Ideas\n\n```stwdiu-canvas\n" .. stwdiu.json.encode(data) .. "\n```\nKeep this.\n",
    }
end

drawing("whiteboard", { shapes = {}, links = {} })
local function shapes() return node(render_whiteboard(), "whiteboard")[1].shapes end
on_action("draw", {shapes = {{key = "p", x = 20, y = 80, w = 200, h = 132}}, links = {}})
click(render_whiteboard, "Import")
assert(node(render_whiteboard(), "input") and #shapes() == 1)
on_action("filter", "return")
click(render_whiteboard, "Return")
assert(#shapes() == 2 and shapes()[2].key == "vault/Act-1.md")
assert(shapes()[2].text == "[[Act-1.md]]")
click(render_whiteboard, "Import")
click(render_whiteboard, "Add 2")
assert(#shapes() == 4 and shapes()[1].key == "p")
assert(stwdiu.document.text:find("Keep this.", 1, true))

drawing("mindmap", {key = "root", children = {}})
local function root() return node(render_mindmap(), "mindmap")[1] end
assert(root().text == "Ideas" and not node(render_mindmap(), "button", "Delete"))
click(render_mindmap, "Add branch")
local key = root().children[1].key
assert(node(render_mindmap(), "button", "Delete"))
on_action("rename", {key = key, text = "Act one"})
assert(root().children[1].text == "Act one")
local saved = stwdiu.document.text
on_action("select", key)
on_action("viewport", {x = 0, y = 0, zoom = 1})
assert(node(render_mindmap(), "mindmap")[2].viewport.x == 0)
click(render_mindmap, "Fit")
assert(node(render_mindmap(), "mindmap")[2].viewport == nil)
assert(stwdiu.document.text == saved)
click(render_mindmap, "Delete")
assert(root().children[1].text == "Act one")
click(render_mindmap, "Cancel")
click(render_mindmap, "Import")
click(render_mindmap, "Add 3")
assert(#root().children == 3)
assert(root().children[2].children[1].text == "[[Act 1.md]]")
on_action("remove", key)
click(render_mindmap, "Delete")
assert(#root().children == 2 and not node(render_mindmap(), "button", "Delete"))

local state = load_plugin("writing-sprints")
stwdiu.document = copy(docs[1])
click(render_panel, "Start sprint")
now = now + 60
stwdiu.document.words = 120
assert(node(render_panel(), "countdown")[1].seconds == 1440)
click(render_panel, "Pause")
now = now + 90
stwdiu.document.words = 130
assert(node(render_panel(), "countdown")[1].seconds == 1440)
click(render_panel, "Resume")
now = now + 60
stwdiu.document.words = 135
click(render_panel, "Finish")
assert(not state.session and state.sprints[1].words == 25 and state.sprints[1].minutes == 2)
assert(node(render_panel(), "countdown")[1].label == "Break")
click(render_panel, "History (1)")
assert(node(render_panel(), "text", "+25 words"))
click(render_panel, "Start sprint")
stwdiu.document.words = 129
now = now + 1550
assert(node(render_panel(), "countdown")[1].label == "Overtime")
click(render_panel, "Finish")
assert(state.sprints[2].words == -6)
click(render_panel, "Start sprint")
click(render_panel, "Discard")
click(render_panel, "Cancel")
assert(state.session)
click(render_panel, "Discard")
click(render_panel, "Discard")
assert(not state.session and #state.sprints == 2)
print("Interactive plugin tests passed")
