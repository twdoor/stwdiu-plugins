-- Official Stwdiu Kanban Board plugin (powered by ely-project KanbanBoard)

local function trim(s)
    if type(s) ~= "string" then
        return ""
    end
    return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function slugify(text)
    local slug = trim(text):lower():gsub("[^a-z0-9]+", "-"):gsub("^-+", ""):gsub("-+$", "")
    if slug == "" then
        slug = "item"
    end
    return slug
end

local function parse_default_columns()
    local raw = stwdiu.settings.get("default_columns") or "Backlog, Drafting, Revising, Done"
    local cols = {}
    local idx = 0
    for part in tostring(raw):gmatch("[^,]+") do
        local title = trim(part)
        if title ~= "" then
            idx = idx + 1
            cols[#cols + 1] = {
                id = slugify(title) .. "-" .. tostring(idx),
                title = title,
                cards = {},
            }
        end
    end
    if #cols == 0 then
        cols = {
            { id = "backlog", title = "Backlog", cards = {} },
            { id = "drafting", title = "Drafting", cards = {} },
            { id = "revising", title = "Revising", cards = {} },
            { id = "done", title = "Done", cards = {} },
        }
    end
    return cols
end

local function default_store()
    local cols = parse_default_columns()
    cols[1].cards = {
        {
            id = "card-welcome",
            title = "Drag cards between columns",
            detail = "Use the toolbar above to add cards or import chapters from your vault.",
            badge = "Tip",
            tone = "accent",
        },
    }
    return {
        next_id = 2,
        active = "board-1",
        boards = {
            {
                id = "board-1",
                name = "Story Pipeline",
                columns = cols,
            },
        },
    }
end

local function load_store()
    local data = stwdiu.state.get("store")
    if type(data) ~= "table" or type(data.boards) ~= "table" or #data.boards == 0 then
        return default_store()
    end
    return data
end

local function save_store(store)
    stwdiu.state.set("store", store)
end

local function active_board(store)
    for _, b in ipairs(store.boards) do
        if b.id == store.active then
            return b
        end
    end
    store.active = store.boards[1].id
    return store.boards[1]
end

local function next_id(store, prefix)
    store.next_id = (tonumber(store.next_id) or 1) + 1
    return prefix .. "-" .. tostring(store.next_id)
end

local function find_card(board, card_id)
    for ci, col in ipairs(board.columns) do
        for ki, card in ipairs(col.cards) do
            if card.id == card_id then
                return ci, ki, col, card
            end
        end
    end
    return nil
end

local TAG_CYCLE = {
    { badge = nil, tone = "neutral" },
    { badge = "Draft", tone = "accent" },
    { badge = "Revise", tone = "warning" },
    { badge = "Urgent", tone = "danger" },
    { badge = "Done", tone = "success" },
}

local function next_tag(current_badge)
    for i, entry in ipairs(TAG_CYCLE) do
        if entry.badge == current_badge then
            return TAG_CYCLE[(i % #TAG_CYCLE) + 1]
        end
    end
    return TAG_CYCLE[2]
end

function open_board()
    stwdiu.app.open_view("board")
end

function render_board()
    local ui = stwdiu.ui
    local store = load_store()
    local board = active_board(store)

    local target_col = stwdiu.state.get("target_col")
    local target_valid = false
    for _, col in ipairs(board.columns) do
        if col.id == target_col then
            target_valid = true
            break
        end
    end
    if not target_valid and board.columns[1] then
        target_col = board.columns[1].id
    end

    local selected_card_id = stwdiu.state.get("selected_card")
    local draft_title = stwdiu.state.get("draft_card_title") or ""
    local draft_col = stwdiu.state.get("draft_col_title") or ""
    local draft_board = stwdiu.state.get("draft_board_name") or ""
    local show_manage = stwdiu.state.get("show_manage") == true

    local children = {}

    -- Top board switcher + quick actions
    local tab_items = {}
    for _, b in ipairs(store.boards) do
        tab_items[#tab_items + 1] = { id = b.id, label = b.name }
    end

    local header_row = {
        ui.tabs(board.id, tab_items, "switch_board"),
        ui.button("Import vault", "import_vault", { icon = "file-plus", subtle = true }),
        ui.button(
            show_manage and "Done managing" or "Boards & columns",
            "toggle_manage",
            { icon = "settings", subtle = true }
        ),
    }
    children[#children + 1] = ui.row(header_row, { wrap = true, gap = 8 })

    -- Quick add card bar
    local col_tabs = {}
    for _, col in ipairs(board.columns) do
        col_tabs[#col_tabs + 1] = { id = col.id, label = col.title }
    end
    children[#children + 1] = ui.row({
        ui.input("draft-card", draft_title, "draft_card_changed", {
            placeholder = "New card title...",
        }),
        ui.button("Add card", "add_card", { icon = "plus", tone = "accent" }),
        ui.tabs(target_col or "", col_tabs, "select_target_col"),
    }, { wrap = true, gap = 8 })

    -- Optional board & column manager bar
    if show_manage then
        local manage_rows = {
            ui.row({
                ui.input("draft-col", draft_col, "draft_col_changed", {
                    placeholder = "New column name...",
                }),
                ui.button("Add column", "add_column", { icon = "plus", subtle = true }),
                ui.input("draft-board", draft_board, "draft_board_changed", {
                    placeholder = "New board name...",
                }),
                ui.button("New board", "add_board", { icon = "plus", subtle = true }),
            }, { wrap = true, gap = 8 }),
        }
        if #board.columns > 1 then
            local remove_btns = {}
            for _, col in ipairs(board.columns) do
                remove_btns[#remove_btns + 1] = ui.button(
                    "Remove " .. col.title,
                    "delete_column",
                    { payload = col.id, icon = "trash", tone = "danger", subtle = true }
                )
            end
            manage_rows[#manage_rows + 1] = ui.row(remove_btns, { wrap = true, gap = 6 })
        end
        if #store.boards > 1 then
            manage_rows[#manage_rows + 1] = ui.row({
                ui.button("Delete board \"" .. board.name .. "\"", "delete_board", {
                    icon = "trash",
                    tone = "danger",
                    subtle = true,
                }),
            })
        end
        children[#children + 1] = ui.card({ title = "Manage boards & columns" }, manage_rows)
    end

    -- Selected card action bar
    if type(selected_card_id) == "string" and selected_card_id ~= "" then
        local _, _, col, card = find_card(board, selected_card_id)
        if card then
            local card_actions = {
                ui.text(card.title, { bold = true }),
                ui.muted("in " .. col.title),
            }
            if card.path and card.path ~= "" then
                card_actions[#card_actions + 1] = ui.button("Open document", "open_linked", {
                    payload = card.path,
                    icon = "file",
                    tone = "accent",
                })
            end
            card_actions[#card_actions + 1] = ui.button(
                card.badge and ("Tag: " .. card.badge) or "Cycle tag",
                "cycle_tag",
                { payload = card.id, icon = "tag", subtle = true }
            )
            card_actions[#card_actions + 1] = ui.button("Delete card", "delete_card", {
                payload = card.id,
                icon = "trash",
                tone = "danger",
                subtle = true,
            })
            card_actions[#card_actions + 1] = ui.button("Close", "clear_selection", {
                subtle = true,
            })
            children[#children + 1] = ui.row(card_actions, { wrap = true, gap = 8 })
        end
    end

    -- Native GPUI drag-and-drop KanbanBoard
    children[#children + 1] = ui.kanban(board.columns, {
        id = board.id,
        on_move = "move_card",
        on_open = "select_card",
    })

    return ui.column(children, { gap = 10 })
end

function on_action(action, payload)
    local store = load_store()
    local board = active_board(store)

    if action == "switch_board" and type(payload) == "string" and payload ~= "" then
        store.active = payload
        save_store(store)
        stwdiu.state.set("selected_card", nil)
        return
    end

    if action == "toggle_manage" then
        stwdiu.state.set("show_manage", not (stwdiu.state.get("show_manage") == true))
        return
    end

    if action == "select_target_col" and type(payload) == "string" then
        stwdiu.state.set("target_col", payload)
        return
    end

    if action == "draft_card_changed" then
        stwdiu.state.set("draft_card_title", payload or "")
        return
    end

    if action == "draft_col_changed" then
        stwdiu.state.set("draft_col_title", payload or "")
        return
    end

    if action == "draft_board_changed" then
        stwdiu.state.set("draft_board_name", payload or "")
        return
    end

    if action == "add_card" then
        local title = trim(stwdiu.state.get("draft_card_title") or "")
        if title == "" then
            stwdiu.app.notify("Enter a card title first")
            return
        end
        local col_id = stwdiu.state.get("target_col")
        local dest = board.columns[1]
        for _, col in ipairs(board.columns) do
            if col.id == col_id then
                dest = col
                break
            end
        end
        if dest then
            dest.cards[#dest.cards + 1] = {
                id = next_id(store, "card"),
                title = title,
                tone = "neutral",
            }
            save_store(store)
            stwdiu.state.set("draft_card_title", "")
        end
        return
    end

    if action == "move_card" and type(payload) == "string" then
        local ok, info = pcall(stwdiu.json.decode, payload)
        if not ok or type(info) ~= "table" then
            return
        end
        local _, src_idx, src_col, card = find_card(board, info.card)
        if not card then
            return
        end
        table.remove(src_col.cards, src_idx)
        local dest_col = nil
        for _, col in ipairs(board.columns) do
            if col.id == info.column then
                dest_col = col
                break
            end
        end
        if not dest_col then
            dest_col = src_col
        end
        local pos = (tonumber(info.index) or 0) + 1
        if pos < 1 then
            pos = 1
        elseif pos > #dest_col.cards + 1 then
            pos = #dest_col.cards + 1
        end
        table.insert(dest_col.cards, pos, card)
        save_store(store)
        return
    end

    if action == "select_card" and type(payload) == "string" then
        local current = stwdiu.state.get("selected_card")
        if current == payload then
            local _, _, _, card = find_card(board, payload)
            if card and card.path and card.path ~= "" then
                stwdiu.app.open(card.path, false)
            end
        else
            stwdiu.state.set("selected_card", payload)
        end
        return
    end

    if action == "clear_selection" then
        stwdiu.state.set("selected_card", nil)
        return
    end

    if action == "open_linked" and type(payload) == "string" and payload ~= "" then
        stwdiu.app.open(payload, false)
        return
    end

    if action == "cycle_tag" and type(payload) == "string" then
        local _, _, _, card = find_card(board, payload)
        if card then
            local tag = next_tag(card.badge)
            card.badge = tag.badge
            card.tone = tag.tone
            save_store(store)
        end
        return
    end

    if action == "delete_card" and type(payload) == "string" then
        local _, idx, col = find_card(board, payload)
        if col and idx then
            table.remove(col.cards, idx)
            save_store(store)
            stwdiu.state.set("selected_card", nil)
        end
        return
    end

    if action == "add_column" then
        local title = trim(stwdiu.state.get("draft_col_title") or "")
        if title == "" then
            stwdiu.app.notify("Enter a column name first")
            return
        end
        board.columns[#board.columns + 1] = {
            id = next_id(store, slugify(title)),
            title = title,
            cards = {},
        }
        save_store(store)
        stwdiu.state.set("draft_col_title", "")
        return
    end

    if action == "delete_column" and type(payload) == "string" then
        if #board.columns <= 1 then
            return
        end
        for i, col in ipairs(board.columns) do
            if col.id == payload then
                table.remove(board.columns, i)
                save_store(store)
                break
            end
        end
        return
    end

    if action == "add_board" then
        local name = trim(stwdiu.state.get("draft_board_name") or "")
        if name == "" then
            name = "Board " .. tostring(#store.boards + 1)
        end
        local id = next_id(store, "board")
        store.boards[#store.boards + 1] = {
            id = id,
            name = name,
            columns = parse_default_columns(),
        }
        store.active = id
        save_store(store)
        stwdiu.state.set("draft_board_name", "")
        stwdiu.state.set("selected_card", nil)
        return
    end

    if action == "delete_board" then
        if #store.boards <= 1 then
            return
        end
        for i, b in ipairs(store.boards) do
            if b.id == board.id then
                table.remove(store.boards, i)
                store.active = store.boards[1].id
                save_store(store)
                stwdiu.state.set("selected_card", nil)
                break
            end
        end
        return
    end

    if action == "import_vault" then
        local docs = stwdiu.vault.list()
        local existing = {}
        for _, col in ipairs(board.columns) do
            for _, card in ipairs(col.cards) do
                if card.path then
                    existing[card.path] = true
                end
            end
        end
        local added = 0
        local dest = board.columns[1]
        if dest then
            for _, doc in ipairs(docs) do
                if (doc.kind == "text" or doc.kind == "manuscript") and not existing[doc.path] then
                    dest.cards[#dest.cards + 1] = {
                        id = next_id(store, "card"),
                        title = doc.title,
                        detail = tostring(doc.words or 0) .. " words",
                        badge = doc.kind == "manuscript" and "Manuscript" or "Draft",
                        tone = doc.kind == "manuscript" and "accent" or "neutral",
                        path = doc.path,
                    }
                    existing[doc.path] = true
                    added = added + 1
                end
            end
        end
        if added > 0 then
            save_store(store)
            stwdiu.app.notify("Imported " .. tostring(added) .. " documents to " .. dest.title)
        else
            stwdiu.app.notify("All vault drafts are already on this board")
        end
        return
    end
end
