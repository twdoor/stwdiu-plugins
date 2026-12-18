-- Each surface has its own saved collection and a temporary, unsaved form.
local ui = stwdiu.ui
local wb = { key = "canvases", list = "canvases", prefix = "wb_", title = "Canvases", noun = "canvas" }
local mm = { key = "mindmaps", list = "maps", prefix = "mm_", title = "Mind maps", noun = "map" }

local function trim(text)
    return (text:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function row(children)
    return ui.row(children, { wrap = true, gap = 8 })
end

local function button(label, action, icon, payload)
    return ui.button(label, action, { icon = icon, payload = payload, subtle = true })
end

local function decode(payload)
    local ok, value = pcall(stwdiu.json.decode, payload)
    if ok and type(value) == "table" then return value end
end

local function next_id(store, prefix)
    store.next_id = (store.next_id or 1) + 1
    return prefix .. store.next_id
end

-- The native layout puts half the branches on each side. Account for
-- asymmetric trees so a vault group on the left doesn't start off-screen.
local function home(root, compact)
    local function size(node)
        local levels, leaves = 0, 0
        for _, child in ipairs(node.children or {}) do
            local depth, count = size(child)
            levels, leaves = math.max(levels, depth), leaves + count
        end
        return levels + 1, math.max(1, leaves)
    end
    local left, right, west, east = 0, 0, 0, 0
    for i, child in ipairs(root.children) do
        local levels, leaves = size(child)
        if i <= math.ceil(#root.children / 2) then
            right, east = math.max(right, levels), east + leaves
        else
            left, west = math.max(left, levels), west + leaves
        end
    end
    -- Topic width 160, column spacing 56, row pitch 48. Lua gets no pane bounds.
    local width = 160 + (left + right) * 216
    local height = math.max(1, west, east) * 48
    local span = compact and 480 or 780
    local zoom = math.max(0.2, math.min(1, span / width, 380 / height))
    local center = math.max(255, math.min(width * zoom, span) / 2 + 15)
    return { x = (right - left) * 108 - center / zoom, y = -205 / zoom, zoom = zoom }
end

local function new_item(kind, id, name)
    if kind == wb then
        return { id = id, name = name, board = { shapes = {}, links = {} } }
    end
    local root = { key = "root", text = name, children = {} }
    return { id = id, name = name, selected = "root", viewport = home(root), root = root }
end

local function load(kind)
    local store = stwdiu.state.get(kind.key)
    if not store or not store[kind.list] or #store[kind.list] == 0 then
        local name = stwdiu.vault.name() or "Story"
        local item = new_item(kind, kind.noun .. "-1", name)
        store = { active = item.id, next_id = 1, [kind.list] = { item } }
    end
    local items = store[kind.list]
    for i, item in ipairs(items) do
        if item.id == store.active then return store, item, i end
    end
    store.active = items[1].id
    return store, items[1], 1
end

local function find_topic(node, key, depth)
    depth = depth or 0
    if node.key == key then return node, depth end
    for _, child in ipairs(node.children or {}) do
        local hit, level = find_topic(child, key, depth + 1)
        if hit then return hit, level end
    end
end

local function remove_topic(node, key)
    for i, child in ipairs(node.children or {}) do
        if child.key == key then
            table.remove(node.children, i)
            return node.key
        end
        local parent = remove_topic(child, key)
        if parent then return parent end
    end
end

local function add_topic(store, current, key, text)
    local parent, depth = find_topic(current.root, key)
    if not parent then return end
    -- Stwdiu rejects the whole view if even one branch exceeds 16 levels.
    if depth >= 16 then return stwdiu.app.notify("This branch has reached the 16-level limit.") end
    current.selected = next_id(store, "t")
    parent.children = parent.children or {}
    parent.children[#parent.children + 1] = { key = current.selected, text = text, children = {} }
    return true
end

-- Place notes below existing shapes in the shortest of four lanes. Leave
-- room for the native tool palette and never move the user's drawings.
local function note_placer(board)
    local heights = { 76, 76, 76, 76 }
    for _, shape in ipairs(board.shapes) do
        for i, height in ipairs(heights) do
            local x = 32 + (i - 1) * 224
            if shape.x < x + 200 and shape.x + shape.w > x then
                heights[i] = math.max(height, shape.y + shape.h + 24)
            end
        end
    end
    return function(key, name, text, hue)
        local lane = 1
        for i, height in ipairs(heights) do
            if height < heights[lane] then lane = i end
        end
        board.shapes[#board.shapes + 1] = {
            key = key, name = name, kind = "note", text = text, hue = hue,
            x = 32 + (lane - 1) * 224, y = heights[lane], w = 200, h = 132,
        }
        heights[lane] = heights[lane] + 156
    end
end

local groups = { manuscript = "Manuscripts", outline = "Outlines", text = "Texts", wiki = "Wiki" }
local hues = { manuscript = 0, outline = 1, text = 3, wiki = 2 }
local BATCH = 24

local function available(kind, current)
    local seen, legacy = {}, {}
    if kind == wb then
        for _, shape in ipairs(current.board.shapes) do seen[shape.key] = true end
    else
        local function visit(node)
            seen[node.key] = true
            for _, child in ipairs(node.children or {}) do
                if child.key:match("^v%-%d+$") then legacy[node.key .. "/" .. child.text] = true end
                visit(child)
            end
        end
        visit(current.root)
    end
    local docs = {}
    local query = trim(kind.form.text):lower()
    for _, doc in ipairs(stwdiu.vault.list()) do
        -- Old boards used lossy slugs. New keys keep paths like A B and A-B distinct.
        local old_key = "doc-" .. doc.path:gsub("[^a-zA-Z0-9_-]", "-")
        if not seen["vault/" .. doc.path] and not seen[old_key]
            and not legacy["grp-" .. doc.kind .. "/" .. doc.title]
            and (query == "" or (doc.title .. " " .. doc.path):lower():find(query, 1, true)) then
            docs[#docs + 1] = doc
        end
    end
    return docs
end

local function import_docs(kind, current, path)
    local docs = available(kind, current)
    local place = kind == wb and note_placer(current.board)
    local added = 0
    for _, doc in ipairs(docs) do
        if not path or path == doc.path then
            local key = "vault/" .. doc.path
            if kind == wb then
                local detail = doc.kind == "text" and (doc.words .. " words") or groups[doc.kind]
                place(key, doc.title, doc.title .. "\n" .. detail, hues[doc.kind])
            else
                local root = current.root
                local group_key = "grp-" .. doc.kind
                local group = find_topic(root, group_key)
                if not group then
                    group = { key = group_key, text = groups[doc.kind], children = {} }
                    root.children[#root.children + 1] = group
                end
                group.children[#group.children + 1] = { key = key, text = doc.title, children = {} }
            end
            added = added + 1
            if added == BATCH then break end
        end
    end
    if added == 0 then return end
    if kind == mm then current.viewport = home(current.root) end
    stwdiu.app.notify("Added " .. added .. (added == 1 and " document." or " documents.") ..
        (kind == wb and " Use Fit to see all notes." or ""))
    if not path or #docs == 1 then kind.form = nil end
    return true
end

local function import_page(kind, current)
    local docs = available(kind, current)
    local p = kind.prefix
    local actions = {}
    if #docs > 0 then
        local label = #docs > BATCH and ("Add first " .. BATCH .. " of " .. #docs) or ("Add all (" .. #docs .. ")")
        actions[1] = ui.button(label, p .. "import", { icon = "file-plus" })
    end
    actions[#actions + 1] = button("Done", p .. "close")
    local children = {
        ui.card({
            title = "Import into " .. current.name, icon = "file-plus", tone = "accent",
            subtitle = kind == wb and "Add new documents as notes in free space." or
                "Add new documents by type. Your existing branches stay in place.",
        }, {
            ui.input(kind.form.field, kind.form.text, p .. "text", { placeholder = "Filter by title or path" }),
            row(actions),
        }),
    }
    if #docs == 0 then children[#children + 1] = ui.muted("No new documents match.") end
    for i = 1, math.min(#docs, BATCH) do
        local doc = docs[i]
        children[#children + 1] = row({
            button("Add", p .. "import", "plus", doc.path),
            ui.text(doc.title, { bold = true }), ui.muted(doc.path),
        })
    end
    return ui.column(children)
end

local function form_page(kind, store, current)
    local p, form = kind.prefix, kind.form
    local items = store[kind.list]
    if form.mode == "import" then return import_page(kind, current) end
    if form.mode == "manage" then
        local actions = {
            ui.button("New " .. kind.noun, p .. "new", { icon = "plus" }),
            button("Rename", p .. "rename_item", "edit"),
        }
        if #items > 1 then actions[#actions + 1] = button("Delete", p .. "delete", "trash") end
        local options = {}
        for i, item in ipairs(items) do options[i] = { id = item.id, label = item.name } end
        return ui.card({ title = kind.title, icon = "layers", subtitle = "Choose one to open it." }, {
            ui.tabs(current.id, options, p .. "switch"),
            row(actions),
            row({ button("Back to " .. kind.noun, p .. "close") }),
        })
    end
    if form.mode == "delete" or form.mode == "remove" then
        local branch = form.mode == "remove"
        return ui.card({ title = "Delete “" .. form.text .. "”?", tone = "danger", icon = "warning" }, {
            ui.text(branch and "This will remove the topic and every branch under it." or
                "Everything on this " .. kind.noun .. " will be removed. Vault files will stay in place."),
            row({
                ui.button("Delete", p .. "confirm", { icon = "trash", tone = "danger" }),
                button("Cancel", p .. "close"),
            }),
        })
    end
    local fields = {
        new = { "New " .. kind.noun, "Name", "Create" },
        rename_item = { "Rename " .. kind.noun, "Name", "Rename" },
        note = { "New note", "Note text", "Add note" },
        branch = { "New branch", "Topic", "Add branch" },
        topic = { "Edit topic", "Topic", "Save changes" },
    }
    local labels = fields[form.mode]
    local actions = {
        ui.button(labels[3], p .. "save_form", { icon = "check" }),
        button("Cancel", p .. "close"),
    }
    if form.mode == "topic" and form.target ~= current.root.key then
        actions[#actions + 1] = button("Delete branch", "mm_remove", "trash", form.target)
    end
    local subtitle = current.name
    if form.mode == "branch" then subtitle = "Under “" .. find_topic(current.root, form.target).text .. "”" end
    return ui.card({ title = labels[1], subtitle = subtitle, icon = "edit", tone = "accent" }, {
        ui.input(form.field, form.text, p .. "text", { label = labels[2], placeholder = labels[2] }),
        row(actions),
    })
end

function open_canvas()
    stwdiu.app.open_view("whiteboard")
end

function open_mindmap()
    stwdiu.app.open_view("mindmap")
end

function render_whiteboard()
    local store, current = load(wb)
    if wb.form then return form_page(wb, store, current) end
    return ui.column({
        row({
            ui.text(current.name, { bold = true }),
            ui.button("New note", "wb_note", { icon = "note" }),
            button("Import", "wb_show_import", "file-plus"),
            button("Canvases", "wb_manage", "layers"),
            button("Mind map", "open_mindmap", "compass"),
        }),
        ui.whiteboard(current.board, { id = current.id, on_change = "wb_save" }),
    })
end

function render_mindmap()
    local store, current = load(mm)
    if mm.form then return form_page(mm, store, current) end
    return ui.column({
        row({
            ui.text(current.name, { bold = true }),
            ui.button("Add branch", "mm_branch", { icon = "plus" }),
            button("Edit topic", "mm_topic", "edit"),
            button("Overview", "mm_home", "target"),
            button("Import", "mm_show_import", "file-plus"),
            button("Maps", "mm_manage", "layers"),
            button("Whiteboard", "open_canvas", "columns"),
        }),
        ui.mindmap(current.root, {
            id = current.id, selected = current.selected, viewport = current.viewport,
            on_select = "mm_select", on_add = "mm_add", on_remove = "mm_remove",
            on_rename = "mm_rename", on_viewport = "mm_viewport",
        }),
    })
end

local function save_form(kind, store, current)
    local form = kind.form
    local text = trim(form.text)
    if text == "" then return stwdiu.app.notify("Enter some text first.") end
    if form.mode == "new" then
        local items = store[kind.list]
        store.active = next_id(store, kind.noun .. "-")
        items[#items + 1] = new_item(kind, store.active, text)
    elseif form.mode == "rename_item" then
        if kind == mm and current.root.text == current.name then current.root.text = text end
        current.name = text
    elseif form.mode == "note" then
        note_placer(current.board)(next_id(store, "note-"), "Note", text, 2)
    elseif form.mode == "branch" then
        if not add_topic(store, current, form.target, text) then return end
    elseif form.mode == "topic" then
        find_topic(current.root, form.target).text = text
    else
        return
    end
    kind.form = nil
    return true
end

local function map_action(store, current, action, payload)
    local root = current.root
    if action == "home" then
        current.viewport, current.selected = home(root, true), root.key
    elseif action == "select" then
        current.selected = payload ~= "" and payload or nil
    elseif action == "add" then
        return add_topic(store, current, payload, "New idea")
    elseif action == "remove" then
        local node = find_topic(root, payload)
        if node and node ~= root then
            mm.form = { mode = "remove", target = node.key, text = node.text }
        end
        return
    elseif action == "rename" then
        local info = decode(payload)
        local node = info and find_topic(root, info.key)
        if not node or type(info.text) ~= "string" or trim(info.text) == "" then return end
        node.text = trim(info.text)
    elseif action == "viewport" then
        local vp = decode(payload)
        if not vp or not vp.x or not vp.y or not vp.zoom then return end
        current.viewport = { x = vp.x, y = vp.y, zoom = math.max(0.1, math.min(8, vp.zoom)) }
    else
        return
    end
    return true
end

-- Rotate between two native fields so the last focused value can't leak
-- into a new form. Each mode keeps its own placeholder and action.
local fields = {}
local function edit(kind, mode, text, target)
    local id = kind.prefix .. mode
    local field = fields[id] == id and id .. "-alt" or id
    fields[id] = field
    kind.form = { mode = mode, text = text or "", target = target, field = field }
end

function on_action(action, payload)
    if action == "open_canvas" then return open_canvas() end
    if action == "open_mindmap" then return open_mindmap() end
    local kind = action:sub(1, 3) == "wb_" and wb or mm
    action = action:sub(4)
    if action == "close" then
        kind.form = nil
        return
    elseif action == "text" then
        if kind.form then kind.form.text = payload end
        return
    end

    local store, current, index = load(kind)
    local items = store[kind.list]
    if action == "manage" or action == "new" or action == "note" then
        edit(kind, action)
        return
    elseif action == "delete" or action == "rename_item" then
        edit(kind, action, current.name)
        return
    elseif action == "branch" or action == "topic" then
        local node = find_topic(current.root, current.selected) or current.root
        edit(kind, action, action == "topic" and node.text or "", node.key)
        return
    elseif action == "show_import" then
        edit(kind, "import")
        return
    elseif action == "switch" then
        for _, item in ipairs(items) do
            if item.id == payload then store.active = item.id end
        end
        kind.form = nil
    elseif action == "confirm" and kind.form then
        if kind.form.mode == "delete" and #items > 1 then
            table.remove(items, index)
            store.active = items[math.min(index, #items)].id
        elseif kind.form.mode == "remove" then
            current.selected = remove_topic(current.root, kind.form.target) or current.root.key
        end
        kind.form = nil
    elseif action == "save_form" and kind.form then
        if not save_form(kind, store, current) then return end
    elseif action == "import" and kind.form then
        if not import_docs(kind, current, payload) then return end
    elseif kind == wb and action == "save" then
        local board = decode(payload)
        if not board or type(board.shapes) ~= "table" or type(board.links) ~= "table" then return end
        current.board = board
    elseif kind ~= mm or not map_action(store, current, action, payload) then
        return
    end
    stwdiu.state.set(kind.key, store)
end
