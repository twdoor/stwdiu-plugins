local ui = stwdiu.ui
local sessions = {}

-- Only the drawing lives in the document. Selection, viewport and filter are local to the view.
local function load()
    local doc = stwdiu.document
    local before, json, after = doc.text:match("^(.-```stwdiu%-canvas\r?\n)(.-)(\r?\n```.*)$")
    assert(json, "The canvas data block is missing.")
    local data = stwdiu.json.decode(json)
    local map = doc.template_id == "official.canvas.mindmap"
    if map then data.text = data.text or doc.title end
    local view = sessions[doc.path] or { selected = "root" }
    sessions[doc.path] = view
    local function save()
        stwdiu.editor.set_text(before .. stwdiu.json.encode(data) .. after)
    end
    return data, view, map, save
end

local function button(label, action, icon, payload)
    return ui.button(label, action, { icon = icon, payload = payload, subtle = true })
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
    local children = root.children or {}
    local left, right, west, east = 0, 0, 0, 0
    for i, child in ipairs(children) do
        local levels, leaves = size(child)
        if i <= math.ceil(#children / 2) then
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

-- Place notes below the header in the shortest of four lanes without moving drawings.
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

local function available(data, map, query)
    local seen = {}
    if map then
        local function visit(node)
            seen[node.key] = true
            for _, child in ipairs(node.children or {}) do visit(child) end
        end
        visit(data)
    else
        for _, shape in ipairs(data.shapes) do seen[shape.key] = true end
    end
    local docs = {}
    for _, doc in ipairs(stwdiu.vault.list()) do
        if doc.path ~= stwdiu.document.path and not seen["vault/" .. doc.path]
            and (doc.title .. " " .. doc.path):lower():find(query:lower(), 1, true) then
            docs[#docs + 1] = doc
        end
    end
    return docs
end

local function toolbar(data, view, map)
    local items = {}
    if view.remove then
        items = {
            ui.text("Delete this branch and its children?"),
            ui.button("Delete", "delete", { tone = "danger" }),
            button("Cancel", "close"),
        }
    elseif view.query then
        local docs = available(data, map, view.query)
        items[1] = ui.input("filter", view.query, "filter", { placeholder = "Find a vault document" })
        for i = 1, math.min(2, #docs) do
            items[#items + 1] = button(docs[i].title, "import", "plus", docs[i].path)
        end
        if #docs == 0 then items[#items + 1] = ui.muted("No matches") end
        if #docs > 1 then
            items[#items + 1] = button("Add " .. math.min(BATCH, #docs), "import", "file-plus")
        end
        items[#items + 1] = button("Close", "close")
    else
        if map then
            items[1] = button("Add branch", "add", "plus", view.selected or "root")
            if view.selected and view.selected ~= data.key and find_topic(data, view.selected) then
                items[#items + 1] = button("Delete", "remove", "trash", view.selected)
            end
            items[#items + 1] = button("Fit", "fit", "target")
        end
        items[#items + 1] = button("Import", "show_import", "file-plus")
    end
    return ui.row(items, { wrap = true, gap = 6 })
end

function render_whiteboard()
    local data, view = load()
    return ui.column({
        toolbar(data, view, false),
        ui.whiteboard(data, { id = stwdiu.document.path, on_change = "draw" }),
    })
end

function render_mindmap()
    local data, view = load()
    return ui.column({
        toolbar(data, view, true),
        ui.mindmap(data, {
            id = stwdiu.document.path, selected = view.selected, viewport = view.viewport or home(data),
            on_select = "select", on_add = "add", on_remove = "remove",
            on_rename = "rename", on_viewport = "viewport",
        }),
    })
end

local function import(data, view, map, path)
    local place = not map and note_placer(data)
    local count = 0
    for _, doc in ipairs(available(data, map, view.query)) do
        if not path or doc.path == path then
            local key = "vault/" .. doc.path
            if map then
                local group = find_topic(data, "group-" .. doc.kind)
                if not group then
                    group = { key = "group-" .. doc.kind, text = groups[doc.kind] or doc.kind, children = {} }
                    data.children[#data.children + 1] = group
                end
                group.children[#group.children + 1] = { key = key, text = doc.title, children = {} }
            else
                place(key, doc.title, doc.title, hues[doc.kind])
            end
            count = count + 1
            if count == BATCH then break end
        end
    end
    if map then view.viewport = home(data) end
    view.query = nil
    return count > 0
end

function on_action(action, payload)
    local doc = stwdiu.document
    if not doc or (doc.template_id ~= "official.canvas.mindmap" and
        doc.template_id ~= "official.canvas.whiteboard") then return end
    local data, view, map, save = load()
    if action == "show_import" then
        view.query = ""
    elseif action == "filter" and view.query then
        view.query = payload
    elseif action == "close" then
        view.query, view.remove = nil, nil
    elseif action == "import" and view.query then
        if import(data, view, map, payload) then save() end
    elseif not map and action == "draw" then
        local next_board = stwdiu.json.decode(payload)
        data.shapes, data.links = next_board.shapes, next_board.links
        save()
    elseif map then
        if action == "select" then
            view.selected = payload ~= "" and payload or nil
        elseif action == "viewport" then
            view.viewport = stwdiu.json.decode(payload)
        elseif action == "fit" then
            view.viewport = home(data, true)
        elseif action == "add" then
            local parent, depth = find_topic(data, payload)
            if not parent then return end
            if depth >= 16 then return stwdiu.app.notify("This branch has reached the 16-level limit.") end
            data.next_id = (data.next_id or 0) + 1
            view.selected = "topic-" .. data.next_id
            parent.children[#parent.children + 1] = { key = view.selected, text = "New idea", children = {} }
            save()
        elseif action == "rename" then
            local edit = stwdiu.json.decode(payload)
            local node = find_topic(data, edit.key)
            if node and edit.text:find("%S") then
                node.text = edit.text
                save()
            end
        elseif action == "remove" and payload ~= data.key then
            view.remove = payload
        elseif action == "delete" and view.remove then
            view.selected = remove_topic(data, view.remove) or "root"
            view.remove = nil
            save()
        end
    end
end
