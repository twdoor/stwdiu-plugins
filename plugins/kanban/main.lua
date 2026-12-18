-- Only the board and view preference belong in the vault. Keep unfinished
-- edits local so typing doesn't rewrite the board or change a card on cancel.
local ui = stwdiu.ui
local view = { query = "", page = 1 }
local form
local PAGE_SIZE = 20

-- Stwdiu caches focused inputs by ID and won't replace their text. Reuse
-- two sets of fields instead of retaining a new native input for every card.
local slots = {}
local function field_suffix(kind)
    local suffix = slots[kind] or ""
    slots[kind] = suffix == "" and "-alt" or ""
    return suffix
end

local function trim(s)
    return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function row(children)
    return ui.row(children, { wrap = true, gap = 8 })
end

local function button(label, action, icon, payload)
    return ui.button(label, action, { icon = icon, payload = payload, subtle = true })
end

local function find(items, id)
    for i, item in ipairs(items) do
        if item.id == id then return item, i end
    end
end

local function find_card(board, id)
    for _, col in ipairs(board.columns) do
        local card, index = find(col.cards, id)
        if card then return card, col, index end
    end
end

local function next_id(store, prefix)
    store.next_id = (tonumber(store.next_id) or 1) + 1
    return prefix .. "-" .. store.next_id
end

local function new_board(id, name)
    local columns = {}
    local names = stwdiu.settings.get("default_columns") or "Backlog, Drafting, Revising, Done"
    for part in names:gmatch("[^,]+") do
        local title = trim(part)
        if title ~= "" then
            columns[#columns + 1] = { id = "col-" .. (#columns + 1), title = title, cards = {} }
        end
    end
    if #columns == 0 then columns[1] = { id = "col-1", title = "Backlog", cards = {} } end
    return { id = id, name = name, columns = columns }
end

local function load_board()
    local store = stwdiu.state.get("store")
    if not store or not store.boards or #store.boards == 0 then
        store = { active = "board-1", next_id = 1, boards = { new_board("board-1", "Story Pipeline") } }
    end
    local board = find(store.boards, store.active) or store.boards[1]
    store.active = board.id
    return store, board
end

local function save(store)
    stwdiu.state.set("store", store)
end

local function move(card, src, index, dest, position)
    table.remove(src.cards, index)
    local last = #dest.cards + 1
    table.insert(dest.cards, math.min(last, math.max(1, position or last)), card)
end

local function card_count(board)
    local count = 0
    for _, col in ipairs(board.columns) do count = count + #col.cards end
    return count
end

local function new_card(column, tag)
    return { mode = "card", title = "", note = "", column = column, tag = tag or "none",
        suffix = field_suffix("card") }
end

local function tabs(items, active, action)
    local options = {}
    for i, item in ipairs(items) do
        options[i] = { id = item.id, label = item.title or item.name }
    end
    return ui.tabs(active, options, action)
end

local function choices(label, items, selected, action)
    return ui.column({ ui.heading(3, label), tabs(items, selected, action) }, { gap = 4 })
end

local tags = {
    { id = "none", title = "No tag", tone = "neutral" },
    { id = "Draft", title = "Draft", tone = "accent" },
    { id = "Revise", title = "Revise", tone = "warning" },
    { id = "Urgent", title = "Urgent", tone = "danger" },
    { id = "Done", title = "Done", tone = "success" },
}

local function confirm_delete(title, detail)
    return ui.card({ title = title, icon = "warning", tone = "danger" }, {
        ui.text(detail),
        row({
            ui.button("Delete", "confirm_delete", { icon = "trash", tone = "danger" }),
            button("Cancel", "keep"),
        }),
    })
end

local function card_editor(board)
    local card = form.id and find_card(board, form.id)
    if form.confirm then
        return confirm_delete("Delete card?", "“" .. card.title .. "” will be removed. Linked files stay in the vault.")
    end
    local actions = {
        ui.button(card and "Save changes" or "Add card", "save_card", { icon = card and "check" or "plus" }),
    }
    if not card then actions[#actions + 1] = button("Add another", "save_card", "plus", "again") end
    actions[#actions + 1] = button("Cancel", "close")
    if card then
        actions[#actions + 1] = button("Delete card", "ask_delete", "trash", "card")
    end
    local options = tags
    if card and card.badge and not find(tags, card.badge) then
        options = { table.unpack(tags) }
        options[#options + 1] = { id = card.badge, title = card.badge }
    end
    local fields = {
        ui.input("card-title" .. form.suffix, form.title, "title", { label = "Title", placeholder = "What needs doing?" }),
        ui.input("card-note" .. form.suffix, form.note, "note", { label = "Notes", placeholder = "Optional details" }),
        choices("Column", board.columns, form.column, "column"),
        choices("Tag", options, form.tag, "tag"),
    }
    if card and card.path then
        fields[#fields + 1] = ui.link("Open " .. card.path, card.path)
    end
    fields[#fields + 1] = row(actions)
    return ui.card({
        title = card and "Edit card" or "New card", icon = "pen", subtitle = board.name, tone = "accent",
    }, fields)
end

local function manager(store, board)
    local col = find(board.columns, form.column)
    if form.confirm == "column" then
        local dest = board.columns[1] == col and board.columns[2] or board.columns[1]
        return confirm_delete("Delete “" .. col.title .. "”?",
            #col.cards == 0 and "This column is empty." or
            "All cards in this column will move to “" .. dest.title .. "”.")
    elseif form.confirm == "board" then
        return confirm_delete("Delete “" .. board.name .. "”?",
            "This removes all " .. card_count(board) .. " cards and their columns. Vault files will stay in place.")
    end
    local boards = {
        button("New board", "name_form", "plus", "board"),
        button("Rename", "name_form", "edit", "rename_board"),
    }
    if #store.boards > 1 then
        boards[#boards + 1] = button("Delete board", "ask_delete", "trash", "board")
    end
    local columns = {
        button("Add column", "name_form", "plus", "column"),
        button("Rename", "name_form", "edit", "rename_column"),
    }
    if #board.columns > 1 then
        columns[#columns + 1] = button("Delete column", "ask_delete", "trash", "column")
    end
    local function controls(kind, actions)
        if form.rename ~= kind and form.rename ~= "rename_" .. kind then return row(actions) end
        local label = (form.rename == kind and "New " or "Rename ") .. kind
        return ui.column({
            ui.input("name" .. form.suffix, form.name, "name", { label = label, placeholder = "Enter a name" }),
            row({ ui.button("Save", "save_name", { icon = "check" }), button("Cancel", "cancel_name") }),
        })
    end
    return ui.column({
        row({ ui.button("Back to cards", "close", { icon = "columns" }) }),
        ui.card({ title = "Boards", icon = "layers", tone = "accent", subtitle = "Choose a board to open it." }, {
            tabs(store.boards, board.id, "switch_board"), controls("board", boards),
        }),
        ui.card({ title = "Columns", icon = "columns", tone = "accent", subtitle = board.name }, {
            tabs(board.columns, col.id, "column"), controls("column", columns),
        }),
    }, { gap = 16 })
end

local function matches(query, item)
    if query == "" then return true end
    return (item.title .. " " .. (item.detail or "") .. " " .. (item.badge or "") .. " " ..
        (item.path or "")):lower():find(query, 1, true) ~= nil
end

local function available(board)
    local linked, docs = {}, {}
    for _, col in ipairs(board.columns) do
        for _, card in ipairs(col.cards) do
            if card.path then linked[card.path] = true end
        end
    end
    local query = trim(form.query):lower()
    for _, doc in ipairs(stwdiu.vault.list()) do
        if (doc.kind == "text" or doc.kind == "manuscript") and not linked[doc.path] and matches(query, doc) then
            docs[#docs + 1] = doc
        end
    end
    return docs
end

local function page_range(children, total, state)
    local pages = math.max(1, math.ceil(total / PAGE_SIZE))
    local page = math.min(state.page, pages)
    if pages > 1 then
        local actions = { ui.muted("Page " .. page .. " of " .. pages) }
        if page > 1 then actions[#actions + 1] = button("Previous", "page", nil, tostring(page - 1)) end
        if page < pages then actions[#actions + 1] = button("Next", "page", nil, tostring(page + 1)) end
        children[#children + 1] = row(actions)
    end
    return (page - 1) * PAGE_SIZE + 1, math.min(page * PAGE_SIZE, total)
end

local function import_page(board)
    local docs = available(board)
    local actions = {}
    if #docs > 0 then
        actions[1] = ui.button("Import all (" .. #docs .. ")", "import", { icon = "file-plus" })
    end
    actions[#actions + 1] = button("Back to cards", "close")
    local children = {
        ui.card({
            title = "Import from vault", icon = "file-plus", tone = "accent",
            subtitle = "Each text or manuscript becomes a linked card. Files already on this board are hidden.",
        }, {
            choices("Add to", board.columns, form.column, "column"),
            ui.input("import-search" .. form.suffix, form.query, "search", { placeholder = "Filter by title or path" }),
            row(actions),
        }),
    }
    if #docs == 0 then children[#children + 1] = ui.muted("No new documents match.") end
    local first, last = page_range(children, #docs, form)
    for i = first, last do
        local doc = docs[i]
        children[#children + 1] = row({
            button("Add", "import", "plus", doc.path), ui.text(doc.title, { bold = true }), ui.muted(doc.path),
        })
    end
    return ui.column(children)
end

local function card_list(board, header)
    local children = {
        header,
        ui.input("card-search", view.query, "search", { placeholder = "Search titles, notes, tags or paths" }),
    }
    local results = {}
    local query = trim(view.query):lower()
    local selected = find(board.columns, view.column)
    if selected then
        children[#children + 1] = row({
            ui.badge(selected.title, "accent"), button("Show all columns", "layout", "columns", "list"),
        })
    end
    for _, col in ipairs(selected and { selected } or board.columns) do
        for _, card in ipairs(col.cards) do
            if matches(query, card) then
                results[#results + 1] = { card = card, column = col }
            end
        end
    end
    if #results == 0 then
        children[#children + 1] = ui.muted(query == "" and "Add a card or import a draft to get started." or "No matching cards.")
    end
    local first, last = page_range(children, #results, view)
    local group, rows
    for i = first, last do
        local card, col = results[i].card, results[i].column
        if col ~= group then
            group = col
            rows = { row({ button("New card", "new_card", "plus", col.id) }) }
            children[#children + 1] = ui.card({ title = col.title, icon = "columns" }, rows)
        end
        local line = { ui.text(card.title, { bold = true }) }
        if card.badge then line[#line + 1] = ui.badge(card.badge, card.tone) end
        if card.detail then line[#line + 1] = ui.muted(card.detail) end
        line[#line + 1] = button("Edit", "select_card", "edit", card.id)
        if card.path then line[#line + 1] = button("Open", "open_linked", "file", card.path) end
        rows[#rows + 1] = ui.divider()
        rows[#rows + 1] = row(line)
    end
    return ui.column(children)
end

function open_board()
    stwdiu.app.open_view("board")
end

-- Native drag lanes have fixed widths and only scroll horizontally. The
-- normal view wraps whole columns and scrolls vertically, including in splits.
local function columns_view(board, header)
    local columns = {}
    local limit = math.max(1, math.min(12, math.floor(150 / #board.columns)))
    for i, col in ipairs(board.columns) do
        local rows = { row({ button("Add card", "new_card", "plus", col.id) }) }
        for n = 1, math.min(limit, #col.cards) do
            local card = col.cards[n]
            local actions = { button("Edit", "select_card", "edit", card.id) }
            if card.path then actions[#actions + 1] = button("Open", "open_linked", "file", card.path) end
            local content = { ui.text(card.title, { bold = true }) }
            if card.detail then content[#content + 1] = ui.muted(card.detail) end
            if card.badge then table.insert(actions, 1, ui.badge(card.badge, card.tone)) end
            content[#content + 1] = ui.row(actions, { wrap = true, gap = 4 })
            rows[#rows + 1] = ui.divider()
            rows[#rows + 1] = ui.column(content, { gap = 5 })
        end
        if #col.cards > limit then
            rows[#rows + 1] = ui.button("View all " .. #col.cards, "show_column", { icon = "list", payload = col.id })
        end
        columns[i] = ui.card({ title = col.title, badge = tostring(#col.cards), icon = "columns" }, rows)
    end
    local children = { header }
    if card_count(board) == 0 then
        children[#children + 1] = ui.muted("Choose a column for your first card or import drafts from this vault.")
    end
    children[#children + 1] = ui.grid(4, columns)
    return ui.column(children, { gap = 16 })
end

function render_board()
    local store, board = load_board()
    if form then
        if form.mode == "manage" then return manager(store, board) end
        if form.mode == "import" then return import_page(board) end
        return card_editor(board)
    end

    local layout = stwdiu.state.get("layout") or "board"
    local header = row({
        ui.text(board.name, { bold = true }),
        ui.button("New card", "new_card", { icon = "plus" }),
        button("Import", "show_import", "file-plus"),
        button("Boards & columns", "manage", "settings"),
        ui.tabs(layout, {
            { id = "board", label = "Columns" }, { id = "list", label = "List" }, { id = "drag", label = "Drag & drop" },
        }, "layout"),
    })
    if layout == "list" then return card_list(board, header) end
    if layout ~= "drag" then return columns_view(board, header) end
    return ui.column({
        header,
        ui.kanban(board.columns, { id = board.id, on_move = "move_card", on_open = "select_card" }),
    }, { gap = 14 })
end

local function manage_action(store, board, action, payload)
    local col, index = find(board.columns, form.column)
    if action == "name_form" then
        form.rename = payload
        form.suffix = field_suffix("name")
        form.name = payload == "rename_board" and board.name or payload == "rename_column" and col.title or ""
    elseif action == "cancel_name" then
        form.rename = nil
    elseif action == "switch_board" and find(store.boards, payload) then
        store.active = payload
        save(store)
        view, form = { query = "", page = 1 }, nil
    elseif action == "save_name" and form.rename then
        local name = trim(form.name)
        if name == "" then return stwdiu.app.notify("Enter a name first.") end
        if form.rename == "board" then
            store.active = next_id(store, "board")
            store.boards[#store.boards + 1] = new_board(store.active, name)
            view, form = { query = "", page = 1 }, nil
        elseif form.rename == "column" then
            repeat form.column = next_id(store, "column") until not find(board.columns, form.column)
            board.columns[#board.columns + 1] = { id = form.column, title = name, cards = {} }
        elseif form.rename == "rename_board" then
            board.name = name
        elseif form.rename == "rename_column" then
            col.title = name
        end
        if form then form.rename = nil end
        save(store)
    elseif action == "confirm_delete" then
        if form.confirm == "board" and #store.boards > 1 then
            local _, pos = find(store.boards, board.id)
            table.remove(store.boards, pos)
            store.active = store.boards[1].id
            view, form = { query = "", page = 1 }, nil
            save(store)
        elseif form.confirm == "column" and #board.columns > 1 then
            table.remove(board.columns, index)
            local dest = board.columns[1]
            for _, card in ipairs(col.cards) do dest.cards[#dest.cards + 1] = card end
            form.column, form.confirm = dest.id, nil
            save(store)
        end
    end
end

local function import_docs(store, board, path)
    local dest = find(board.columns, form.column)
    local added = 0
    for _, doc in ipairs(available(board)) do
        if not path or path == doc.path then
            dest.cards[#dest.cards + 1] = {
                id = next_id(store, "card"), title = doc.title, path = doc.path,
                detail = doc.kind == "text" and (doc.words .. " words") or nil,
                badge = doc.kind == "manuscript" and "Manuscript" or "Draft", tone = "accent",
            }
            added = added + 1
        end
    end
    if added > 0 then
        save(store)
        stwdiu.app.notify("Added " .. added .. (added == 1 and " card to " or " cards to ") .. dest.title)
        if not path then form = nil end
    end
end

function on_action(action, payload)
    if action == "close" then
        form = nil
    elseif action == "layout" then
        view.column = nil
        view.page = 1
        stwdiu.state.set("layout", payload)
    elseif action == "show_column" then
        view = { query = "", page = 1, column = payload }
        stwdiu.state.set("layout", "list")
    elseif action == "search" then
        local state = form or view
        state.query, state.page = payload, 1
    elseif action == "page" then
        local state = form or view
        state.page = tonumber(payload)
    elseif action == "open_linked" then
        stwdiu.app.open(payload, false)
    elseif form and (action == "title" or action == "note" or action == "tag" or action == "name") then
        form[action] = payload
    elseif form and action == "column" then
        form.column, form.rename = payload, nil
    elseif form and action == "ask_delete" then
        form.confirm = payload
    elseif form and action == "keep" then
        form.confirm = nil
    else
        local store, board = load_board()
        local first = (find(board.columns, view.column) or board.columns[1]).id
        if action == "manage" then
            form = { mode = "manage", column = first }
        elseif action == "show_import" then
            form = { mode = "import", column = first, query = "", page = 1, suffix = field_suffix("import") }
        elseif action == "new_card" then
            form = new_card(payload or first)
        elseif action == "select_card" then
            local card, col = find_card(board, payload)
            if card then
                form = new_card(col.id, card.badge)
                form.id, form.title, form.note = card.id, card.title, card.detail or ""
            end
        elseif action == "move_card" then
            local ok, info = pcall(stwdiu.json.decode, payload)
            if not ok or type(info) ~= "table" then return end
            local card, col, index = find_card(board, info.card)
            local dest = find(board.columns, info.column)
            if card and dest then
                move(card, col, index, dest, (tonumber(info.index) or 0) + 1)
                save(store)
            end
        elseif form and form.mode == "manage" then
            manage_action(store, board, action, payload)
        elseif form and form.mode == "import" and action == "import" then
            import_docs(store, board, payload)
        elseif form and form.mode == "card" then
            local card, col, index = find_card(board, form.id)
            if action == "save_card" then
                if trim(form.title) == "" then return stwdiu.app.notify("Enter a card title first.") end
                local dest = find(board.columns, form.column)
                if not card then
                    card = { id = next_id(store, "card") }
                    dest.cards[#dest.cards + 1] = card
                elseif col ~= dest then
                    move(card, col, index, dest)
                end
                card.title = trim(form.title)
                card.detail = trim(form.note) ~= "" and trim(form.note) or nil
                local tag = find(tags, form.tag)
                if tag and form.tag ~= card.badge then
                    card.badge = tag.id ~= "none" and tag.title or nil
                    card.tone = tag.tone
                end
                save(store)
                if not form.id then stwdiu.app.notify("Added card to " .. dest.title .. ".") end
                form = payload == "again" and new_card(dest.id, form.tag) or nil
            elseif action == "confirm_delete" and form.confirm == "card" and card then
                table.remove(col.cards, index)
                save(store)
                form = nil
            end
        end
    end
end
