-- Official Stwdiu Infinite Canvas & Mind Map plugin (powered by ely-canvas)

local function trim(s)
    if type(s) ~= "string" then
        return ""
    end
    return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

-- ===== Infinite Whiteboard Store =====

local function default_canvases()
    local vault_name = stwdiu.vault.name() or "Story"
    return {
        next_id = 2,
        active = "canvas-1",
        canvases = {
            {
                id = "canvas-1",
                name = vault_name .. " Board",
                board = {
                    shapes = {
                        {
                            key = "n1",
                            name = "Core Idea",
                            kind = "note",
                            text = "Double-click or pick tools at top-left to add notes, shapes, arrows, and connectors.",
                            x = 60,
                            y = 60,
                            w = 210,
                            h = 140,
                            hue = 0,
                        },
                        {
                            key = "n2",
                            name = "Arc / Thread",
                            kind = "rect",
                            x = 340,
                            y = 80,
                            w = 180,
                            h = 100,
                            hue = 2,
                            label = "Main Arc",
                        },
                    },
                    links = {
                        {
                            key = "l1",
                            from = "n1",
                            to = "n2",
                            label = "drives",
                            elbow = false,
                        },
                    },
                },
            },
        },
    }
end

local function load_canvases()
    local data = stwdiu.state.get("canvases")
    if type(data) ~= "table" or type(data.canvases) ~= "table" or #data.canvases == 0 then
        return default_canvases()
    end
    return data
end

local function save_canvases(store)
    stwdiu.state.set("canvases", store)
end

local function active_canvas(store)
    for _, c in ipairs(store.canvases) do
        if c.id == store.active then
            return c
        end
    end
    store.active = store.canvases[1].id
    return store.canvases[1]
end

-- ===== Mind Map Store =====

local function default_mindmaps()
    local vault_name = stwdiu.vault.name() or "Story Map"
    return {
        next_id = 5,
        active = "map-1",
        maps = {
            {
                id = "map-1",
                name = vault_name .. " Web",
                selected = "root",
                viewport = { x = -280, y = -200, zoom = 1.0 },
                root = {
                    key = "root",
                    text = vault_name,
                    children = {
                        { key = "t1", text = "Characters", children = {} },
                        { key = "t2", text = "Locations", children = {} },
                        { key = "t3", text = "Plot Threads", children = {} },
                    },
                },
            },
        },
    }
end

local function load_mindmaps()
    local data = stwdiu.state.get("mindmaps")
    if type(data) ~= "table" or type(data.maps) ~= "table" or #data.maps == 0 then
        return default_mindmaps()
    end
    return data
end

local function save_mindmaps(store)
    stwdiu.state.set("mindmaps", store)
end

local function active_mindmap(store)
    for _, m in ipairs(store.maps) do
        if m.id == store.active then
            return m
        end
    end
    store.active = store.maps[1].id
    return store.maps[1]
end

local function find_topic(node, key)
    if node.key == key then
        return node
    end
    for _, child in ipairs(node.children or {}) do
        local hit = find_topic(child, key)
        if hit then
            return hit
        end
    end
    return nil
end

local function remove_topic_rec(node, key)
    local kids = node.children or {}
    for i, child in ipairs(kids) do
        if child.key == key then
            table.remove(kids, i)
            return true
        end
        if remove_topic_rec(child, key) then
            return true
        end
    end
    return false
end

-- ===== Commands =====

function open_canvas()
    stwdiu.app.open_view("whiteboard")
end

function open_mindmap()
    stwdiu.app.open_view("mindmap")
end

-- ===== Views =====

function render_whiteboard()
    local ui = stwdiu.ui
    local store = load_canvases()
    local current = active_canvas(store)
    local draft_name = stwdiu.state.get("draft_canvas_name") or ""

    local tabs = {}
    for _, c in ipairs(store.canvases) do
        tabs[#tabs + 1] = { id = c.id, label = c.name }
    end

    local toolbar = {
        ui.tabs(current.id, tabs, "wb_switch"),
        ui.input("wb-new-name", draft_name, "wb_draft_name", {
            placeholder = "New canvas name...",
        }),
        ui.button("New", "wb_new", { icon = "plus", subtle = true }),
        ui.button("Map vault docs", "wb_import_vault", { icon = "sparkles", subtle = true }),
        ui.button("Mind Map", "open_mindmap_view", { icon = "compass", subtle = true }),
    }
    if #store.canvases > 1 then
        toolbar[#toolbar + 1] = ui.button("Delete", "wb_delete", {
            icon = "trash",
            tone = "danger",
            subtle = true,
        })
    end

    return ui.column({
        ui.row(toolbar, { wrap = true, gap = 8 }),
        ui.whiteboard(current.board, {
            id = current.id,
            on_change = "wb_save",
        }),
    }, { gap = 10 })
end

function render_mindmap()
    local ui = stwdiu.ui
    local store = load_mindmaps()
    local current = active_mindmap(store)
    local draft_name = stwdiu.state.get("draft_map_name") or ""

    local tabs = {}
    for _, m in ipairs(store.maps) do
        tabs[#tabs + 1] = { id = m.id, label = m.name }
    end

    local toolbar = {
        ui.tabs(current.id, tabs, "mm_switch"),
        ui.input("mm-new-name", draft_name, "mm_draft_name", {
            placeholder = "New mind map name...",
        }),
        ui.button("New", "mm_new", { icon = "plus", subtle = true }),
        ui.button("Sync from vault", "mm_from_vault", { icon = "sparkles", subtle = true }),
        ui.button("Whiteboard", "open_wb_view", { icon = "layers", subtle = true }),
    }
    if #store.maps > 1 then
        toolbar[#toolbar + 1] = ui.button("Delete", "mm_delete", {
            icon = "trash",
            tone = "danger",
            subtle = true,
        })
    end

    return ui.column({
        ui.row(toolbar, { wrap = true, gap = 8 }),
        ui.mindmap(current.root, {
            id = current.id,
            selected = current.selected,
            viewport = current.viewport,
            on_select = "mm_select",
            on_add = "mm_add",
            on_remove = "mm_remove",
            on_rename = "mm_rename",
            on_viewport = "mm_viewport",
        }),
    }, { gap = 10 })
end

-- ===== Actions =====

function on_action(action, payload)
    if action == "open_mindmap_view" then
        stwdiu.app.open_view("mindmap")
        return
    end
    if action == "open_wb_view" then
        stwdiu.app.open_view("whiteboard")
        return
    end

    -- Whiteboard actions
    if action:sub(1, 3) == "wb_" then
        local store = load_canvases()
        local current = active_canvas(store)

        if action == "wb_switch" and type(payload) == "string" and payload ~= "" then
            store.active = payload
            save_canvases(store)
            return
        elseif action == "wb_draft_name" then
            stwdiu.state.set("draft_canvas_name", payload or "")
            return
        elseif action == "wb_save" and type(payload) == "string" then
            local ok, decoded = pcall(stwdiu.json.decode, payload)
            if ok and type(decoded) == "table" then
                current.board = decoded
                save_canvases(store)
            end
            return
        elseif action == "wb_new" then
            local name = trim(stwdiu.state.get("draft_canvas_name") or "")
            if name == "" then
                name = "Canvas " .. tostring(#store.canvases + 1)
            end
            store.next_id = (tonumber(store.next_id) or 1) + 1
            local id = "canvas-" .. tostring(store.next_id)
            store.canvases[#store.canvases + 1] = {
                id = id,
                name = name,
                board = { shapes = {}, links = {} },
            }
            store.active = id
            save_canvases(store)
            stwdiu.state.set("draft_canvas_name", "")
            return
        elseif action == "wb_delete" then
            if #store.canvases <= 1 then
                return
            end
            for i, c in ipairs(store.canvases) do
                if c.id == current.id then
                    table.remove(store.canvases, i)
                    store.active = store.canvases[1].id
                    save_canvases(store)
                    break
                end
            end
            return
        elseif action == "wb_import_vault" then
            local docs = stwdiu.vault.list()
            local shapes = current.board.shapes or {}
            local links = current.board.links or {}
            local existing = {}
            for _, s in ipairs(shapes) do
                existing[s.key] = true
            end
            local col = 0
            local row = 0
            local added = 0
            local hue_by_kind = { manuscript = 0, outline = 1, wiki = 2, text = 3 }
            for _, doc in ipairs(docs) do
                local key = "doc-" .. doc.path:gsub("[^a-zA-Z0-9_-]", "-")
                if not existing[key] then
                    shapes[#shapes + 1] = {
                        key = key,
                        name = doc.title,
                        kind = doc.kind == "wiki" and "ellipse" or "note",
                        text = doc.title .. "\n(" .. tostring(doc.words or 0) .. " words)",
                        label = doc.kind == "wiki" and doc.title or nil,
                        x = 40 + col * 220,
                        y = 40 + row * 160,
                        w = 190,
                        h = 120,
                        hue = hue_by_kind[doc.kind] or 0,
                    }
                    existing[key] = true
                    col = col + 1
                    if col >= 4 then
                        col = 0
                        row = row + 1
                    end
                    added = added + 1
                    if added >= 24 then
                        break
                    end
                end
            end
            current.board = { shapes = shapes, links = links }
            save_canvases(store)
            stwdiu.app.notify(
                added > 0
                    and ("Placed " .. tostring(added) .. " vault documents on canvas")
                    or "Vault documents are already on this canvas"
            )
            return
        end
    end

    -- Mind Map actions
    if action:sub(1, 3) == "mm_" then
        local store = load_mindmaps()
        local current = active_mindmap(store)

        if action == "mm_switch" and type(payload) == "string" and payload ~= "" then
            store.active = payload
            save_mindmaps(store)
            return
        elseif action == "mm_draft_name" then
            stwdiu.state.set("draft_map_name", payload or "")
            return
        elseif action == "mm_select" then
            current.selected = (payload and payload ~= "") and payload or nil
            save_mindmaps(store)
            return
        elseif action == "mm_add" and type(payload) == "string" then
            local parent = find_topic(current.root, payload)
            if parent then
                store.next_id = (tonumber(store.next_id) or 1) + 1
                local key = "t" .. tostring(store.next_id)
                parent.children = parent.children or {}
                parent.children[#parent.children + 1] = {
                    key = key,
                    text = "New idea",
                    children = {},
                }
                current.selected = key
                save_mindmaps(store)
            end
            return
        elseif action == "mm_remove" and type(payload) == "string" then
            if payload ~= current.root.key and remove_topic_rec(current.root, payload) then
                current.selected = current.root.key
                save_mindmaps(store)
            end
            return
        elseif action == "mm_rename" and type(payload) == "string" then
            local ok, info = pcall(stwdiu.json.decode, payload)
            if ok and type(info) == "table" then
                local node = find_topic(current.root, info.key)
                if node then
                    node.text = tostring(info.text or "")
                    save_mindmaps(store)
                end
            end
            return
        elseif action == "mm_viewport" and type(payload) == "string" then
            local ok, vp = pcall(stwdiu.json.decode, payload)
            if ok and type(vp) == "table" then
                current.viewport = {
                    x = tonumber(vp.x) or -280,
                    y = tonumber(vp.y) or -200,
                    zoom = tonumber(vp.zoom) or 1.0,
                }
                save_mindmaps(store)
            end
            return
        elseif action == "mm_new" then
            local name = trim(stwdiu.state.get("draft_map_name") or "")
            if name == "" then
                name = "Mind Map " .. tostring(#store.maps + 1)
            end
            store.next_id = (tonumber(store.next_id) or 1) + 1
            local id = "map-" .. tostring(store.next_id)
            store.maps[#store.maps + 1] = {
                id = id,
                name = name,
                selected = "root",
                viewport = { x = -280, y = -200, zoom = 1.0 },
                root = { key = "root", text = name, children = {} },
            }
            store.active = id
            save_mindmaps(store)
            stwdiu.state.set("draft_map_name", "")
            return
        elseif action == "mm_delete" then
            if #store.maps <= 1 then
                return
            end
            for i, m in ipairs(store.maps) do
                if m.id == current.id then
                    table.remove(store.maps, i)
                    store.active = store.maps[1].id
                    save_mindmaps(store)
                    break
                end
            end
            return
        elseif action == "mm_from_vault" then
            local vault_name = stwdiu.vault.name() or "Vault"
            local docs = stwdiu.vault.list()
            local groups = {
                manuscript = { key = "grp-manuscript", text = "Manuscripts", children = {} },
                outline = { key = "grp-outline", text = "Outlines", children = {} },
                wiki = { key = "grp-wiki", text = "Wiki", children = {} },
                text = { key = "grp-text", text = "Texts", children = {} },
            }
            local n = 0
            for _, doc in ipairs(docs) do
                local grp = groups[doc.kind]
                if grp and #grp.children < 12 then
                    n = n + 1
                    grp.children[#grp.children + 1] = {
                        key = "v-" .. tostring(n),
                        text = doc.title,
                        children = {},
                    }
                end
            end
            local root_children = {}
            for _, k in ipairs({ "manuscript", "outline", "wiki", "text" }) do
                if #groups[k].children > 0 then
                    root_children[#root_children + 1] = groups[k]
                end
            end
            current.root = {
                key = "root",
                text = vault_name,
                children = root_children,
            }
            current.selected = "root"
            save_mindmaps(store)
            stwdiu.app.notify("Synced mind map from vault")
            return
        end
    end
end
